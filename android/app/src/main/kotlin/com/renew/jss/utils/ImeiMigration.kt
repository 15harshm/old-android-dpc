package com.renew.jss.utils

import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.util.Log
import com.google.firebase.messaging.FirebaseMessaging
import com.renew.jss.ApiConfig
import com.renew.jss.DeviceOwnerReceiver
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Bug 6 — one-time clean-up of IMEIs stored by older builds with labels / spaces /
 * stray characters ("IMEI1:865…", " 355…", "865…I").
 *
 * Runs natively (app update broadcast, boot, app start) because enrolled phones may
 * never open the Flutter UI again. Rules:
 *  * A stored value that is ALREADY valid is never touched.
 *  * An invalid value that normalizes to a valid IMEI is rewritten in BOTH stores
 *    (native "user_prefs" and Flutter's "FlutterSharedPreferences").
 *  * An invalid value that cannot be normalized is left as-is; the Flutter UI routes the
 *    user to the re-enter-IMEI screen when the server lookup fails.
 *  * When something was rewritten, the normal FCM token registration (same endpoint, same
 *    fields) is sent once with the clean IMEI. If that single send fails (e.g. offline
 *    right after the update) it is re-attempted on a later boot/app start, at most
 *    [MAX_SYNC_ATTEMPTS] times in total — never on every start.
 */
object ImeiMigration {
    private const val TAG = "ImeiMigration"
    private const val PREFS = "imei_migration"
    private const val KEY_DONE = "v1_done"
    private const val KEY_SYNC_PENDING = "v1_sync_pending"
    private const val KEY_SYNC_ATTEMPTS = "v1_sync_attempts"
    private const val MAX_SYNC_ATTEMPTS = 3

    @JvmStatic
    @Synchronized
    fun runOnce(context: Context) {
        val app = context.applicationContext
        val state = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!state.getBoolean(KEY_DONE, false)) {
            var changed = false
            try {
                changed = migrateStores(app)
            } catch (e: Exception) {
                Log.e(TAG, "IMEI migration failed: ${e.message}")
            } finally {
                // Mark done regardless of outcome so this never repeats.
                state.edit()
                    .putBoolean(KEY_DONE, true)
                    .putBoolean(KEY_SYNC_PENDING, changed)
                    .apply()
            }
        }
        if (state.getBoolean(KEY_SYNC_PENDING, false)) trySyncToken(app, state)
    }

    /** @return true when at least one stored IMEI was rewritten. */
    private fun migrateStores(app: Context): Boolean {
        val user = app.getSharedPreferences("user_prefs", Context.MODE_PRIVATE)
        val flutter = app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        val f1 = flutter.getString("flutter.user_imei1", null)
        val u1 = user.getString("user_imei1", null)
        val f2 = flutter.getString("flutter.user_imei2", null)
        val u2 = user.getString("user_imei2", null)

        // IMEI1 may have been saved as "IMEI1:… IMEI2:…" — that text also yields IMEI2.
        val p1f = ImeiUtils.parsePair(f1)
        val p1u = ImeiUtils.parsePair(u1)
        val clean1 = p1f.first ?: ImeiUtils.normalize(f1) ?: p1u.first ?: ImeiUtils.normalize(u1)
        val clean2 = ImeiUtils.normalize(f2) ?: ImeiUtils.normalize(u2) ?: p1f.second ?: p1u.second

        var changed = false
        val fe = flutter.edit()
        val ue = user.edit()
        fun fix(edit: android.content.SharedPreferences.Editor, key: String, stored: String?, clean: String?) {
            if (stored == null || clean == null) return      // nothing stored / nothing recoverable
            if (ImeiUtils.isValid(stored)) return             // already clean — never touch
            edit.putString(key, clean)
            changed = true
            Log.i(TAG, "Normalized $key: '$stored' -> '$clean'")
        }
        fix(fe, "flutter.user_imei1", f1, clean1)
        fix(ue, "user_imei1", u1, clean1)
        fix(fe, "flutter.user_imei2", f2, clean2)
        fix(ue, "user_imei2", u2, clean2)
        if (changed) {
            fe.commit()
            ue.commit()
        } else {
            Log.d(TAG, "No stored IMEI needed normalization")
        }
        return changed
    }

    private fun trySyncToken(app: Context, state: android.content.SharedPreferences) {
        // Same guard as the normal onNewToken path: only enrolled devices register tokens.
        val dpm = app.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
        val active = try {
            dpm.isAdminActive(ComponentName(app, DeviceOwnerReceiver::class.java))
        } catch (_: Exception) { false }
        val setupDone = app.getSharedPreferences("device_admin_setup", Context.MODE_PRIVATE)
            .getBoolean("setup_completed", false)
        if (!active || !setupDone) {
            // Not enrolled yet: the regular post-setup send will carry the clean IMEI.
            state.edit().putBoolean(KEY_SYNC_PENDING, false).apply()
            return
        }

        val attempts = state.getInt(KEY_SYNC_ATTEMPTS, 0)
        if (attempts >= MAX_SYNC_ATTEMPTS) {
            state.edit().putBoolean(KEY_SYNC_PENDING, false).apply()
            return
        }
        state.edit().putInt(KEY_SYNC_ATTEMPTS, attempts + 1).apply()

        val imei = ImeiUtils.cleanOrRaw(
            app.getSharedPreferences("user_prefs", Context.MODE_PRIVATE).getString("user_imei1", null)
        ) ?: ImeiUtils.cleanOrRaw(
            app.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.user_imei1", null)
        )
        if (imei == null) {
            state.edit().putBoolean(KEY_SYNC_PENDING, false).apply()
            return
        }

        val saved = app.getSharedPreferences("fcm_prefs", Context.MODE_PRIVATE).getString("fcm_token", null)
        if (!saved.isNullOrEmpty()) {
            post(app, state, imei, saved)
            return
        }
        try {
            FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                val token = if (task.isSuccessful) task.result else null
                if (!token.isNullOrEmpty()) post(app, state, imei, token)
                else Log.w(TAG, "No FCM token available for post-migration sync")
            }
        } catch (e: Exception) {
            Log.e(TAG, "FCM token fetch failed: ${e.message}")
        }
    }

    /** The normal token registration: same endpoint and fields as MyFirebaseMessagingService. */
    private fun post(app: Context, state: android.content.SharedPreferences, imei: String, token: String) {
        val fcmPrefs = app.getSharedPreferences("fcm_prefs", Context.MODE_PRIVATE)
        val json = JSONObject().apply {
            put("imei", imei)
            put("fcmToken", token)
            put("first_time", !fcmPrefs.getBoolean("fcm_token_sent", false))
        }.toString()
        val request = Request.Builder()
            .url(ApiConfig.FCM_TOKEN_ENDPOINT)
            .post(json.toRequestBody("application/json; charset=utf-8".toMediaType()))
            .build()
        OkHttpClient.Builder()
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .build()
            .newCall(request)
            .enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    Log.e(TAG, "Post-migration token sync failed: ${e.message}")
                }

                override fun onResponse(call: Call, response: Response) {
                    response.use {
                        if (it.isSuccessful) {
                            fcmPrefs.edit().putBoolean("fcm_token_sent", true).apply()
                            state.edit().putBoolean(KEY_SYNC_PENDING, false).apply()
                            Log.i(TAG, "Post-migration token sync OK for $imei")
                        } else {
                            Log.e(TAG, "Post-migration token sync HTTP ${it.code}")
                        }
                    }
                }
            })
    }
}
