package com.example.piliplus

import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val context = applicationContext
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "piliplus/tv")
            .setMethodCallHandler { call, result ->
                if (call.method != "features") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uiMode = context.resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
                val manager = context.packageManager
                result.success(mapOf(
                    "television" to (uiMode == Configuration.UI_MODE_TYPE_TELEVISION),
                    "leanback" to manager.hasSystemFeature(PackageManager.FEATURE_LEANBACK),
                    "touchscreen" to manager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN),
                    "system" to "Android ${Build.VERSION.RELEASE} · API ${Build.VERSION.SDK_INT}",
                    "abis" to Build.SUPPORTED_ABIS.joinToString(", "),
                ))
            }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // In touch mode Android can consume the first D-pad press to focus FlutterView.
        if (currentFocus == null) {
            findViewById<View>(FlutterActivity.FLUTTER_VIEW_ID)?.requestFocus()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
    }
}
