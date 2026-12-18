package com.renew.jss.imeihelper

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * IMEI auto-fill helpers for the IMEI entry screen (channel com.renew.jss/imei_helper).
 *
 * Android 10+ doesn't let this app read the IMEI, so these only help the person
 * get the IMEI the phone itself shows into our fields:
 *  - openImeiDialer: dialer with "*#06" pre-filled; the person taps the last #
 *    (dialers show the IMEI when the code is TYPED — a pre-filled "*#06#" does
 *    nothing on Samsung, and pressing Call would try to dial it).
 *  - pickScreenshotText: system photo picker (no storage permission) -> on-device
 *    OCR -> raw text back to Dart, which extracts/validates the IMEIs.
 *  - openAboutPhone: About phone, where most phones allow long-press -> Copy.
 *
 * UI-only: nothing here touches FCM, the token endpoint, or lock/admin logic.
 */
class ImeiHelperChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.renew.jss/imei_helper"
        private const val REQ_PICK_IMAGE = 7311
        private const val TAG = "ImeiHelper"
    }

    private var pendingPick: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> {
                if (ImeiOcr.AVAILABLE) ImeiOcr.prepare(activity.applicationContext)
                result.success(ImeiOcr.AVAILABLE)
            }
            "openImeiDialer" -> result.success(
                start(Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode("*#06"))))
            )
            "openAboutPhone" -> result.success(
                start(Intent(Settings.ACTION_DEVICE_INFO_SETTINGS)) ||
                    start(Intent(Settings.ACTION_SETTINGS))
            )
            "pickScreenshotText" -> pickScreenshot(result)
            else -> result.notImplemented()
        }
    }

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        Log.w(TAG, "No activity for ${intent.action}")
        false
    } catch (e: Exception) {
        Log.w(TAG, "Could not open ${intent.action}: ${e.message}")
        false
    }

    private fun pickScreenshot(result: MethodChannel.Result) {
        if (!ImeiOcr.AVAILABLE) {
            result.error("UNAVAILABLE", "Not available in this build", null)
            return
        }
        if (pendingPick != null) {
            result.error("BUSY", "Already picking an image", null)
            return
        }
        // System photo picker when present (Android 13+, or 11-12 with the
        // picker module); otherwise the document picker. Neither needs a
        // storage permission.
        val hasPhotoPicker = Build.VERSION.SDK_INT >= 33 ||
            (Build.VERSION.SDK_INT >= 30 &&
                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)
        val intent = if (hasPhotoPicker) {
            Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
        } else {
            Intent(Intent.ACTION_GET_CONTENT).setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
        }
        try {
            pendingPick = result
            activity.startActivityForResult(intent, REQ_PICK_IMAGE)
        } catch (e: Exception) {
            pendingPick = null
            result.error("NO_PICKER", "No image picker on this phone", null)
        }
    }

    /** Call from Activity.onActivityResult; returns true when handled. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_IMAGE) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null) // cancelled
            return true
        }
        ImeiOcr.recognize(activity.applicationContext, uri) { text, error ->
            activity.runOnUiThread {
                if (text != null) result.success(text)
                else result.error("OCR_FAILED", error, null)
            }
        }
        return true
    }
}
