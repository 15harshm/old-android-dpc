package com.renew.jss.imeihelper

import android.content.Context
import android.net.Uri

/**
 * Stub for flavors without IMEI auto-fill (see `imeiOcrFlavors` in
 * app/build.gradle.kts). AVAILABLE = false hides the auto-fill buttons.
 */
object ImeiOcr {
    const val AVAILABLE = false

    fun prepare(context: Context) {}

    fun recognize(context: Context, uri: Uri, callback: (text: String?, error: String?) -> Unit) {
        callback(null, "Not available in this build")
    }
}
