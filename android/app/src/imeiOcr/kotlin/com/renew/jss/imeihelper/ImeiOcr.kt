package com.renew.jss.imeihelper

import android.content.Context
import android.net.Uri
import android.util.Log
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

/**
 * IMEI auto-fill: reads the text of a screenshot (the *#06# IMEI screen)
 * on-device with ML Kit text recognition, using the shared model from Google
 * Play services (adds <1 MB to the APK; Play services downloads the model once).
 *
 * Compiled ONLY into the flavors listed in `imeiOcrFlavors` (app/build.gradle.kts);
 * every other flavor compiles the stub in src/imeiOcrStub, so their APKs don't
 * carry ML Kit and the IMEI screen shows no auto-fill buttons.
 */
object ImeiOcr {
    const val AVAILABLE = true
    private const val TAG = "ImeiOcr"

    /**
     * Asks Play services to download the text-recognition model now (called when
     * the IMEI screen opens), so it's ready by the time a screenshot is picked.
     * Sideloaded installs don't get the install-time download, hence this.
     */
    fun prepare(context: Context) {
        try {
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            val request = ModuleInstallRequest.newBuilder().addApi(recognizer).build()
            ModuleInstall.getClient(context).installModules(request)
                .addOnSuccessListener {
                    Log.d(TAG, "OCR module ready=${it.areModulesAlreadyInstalled()}")
                }
                .addOnFailureListener { Log.w(TAG, "OCR module request failed: ${it.message}") }
                .addOnCompleteListener { recognizer.close() }
        } catch (e: Exception) {
            Log.w(TAG, "OCR prepare failed: ${e.message}")
        }
    }

    fun recognize(context: Context, uri: Uri, callback: (text: String?, error: String?) -> Unit) {
        val image = try {
            InputImage.fromFilePath(context, uri)
        } catch (e: Exception) {
            callback(null, "Could not open the image")
            return
        }
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(image)
            .addOnSuccessListener { callback(it.text, null) }
            .addOnFailureListener {
                if (it is MlKitException && it.errorCode == MlKitException.UNAVAILABLE) {
                    prepare(context)
                    callback(null, "Text reader is still downloading. Check internet and try again in a minute")
                } else {
                    callback(null, it.message ?: "Text recognition failed")
                }
            }
            .addOnCompleteListener { recognizer.close() }
    }
}
