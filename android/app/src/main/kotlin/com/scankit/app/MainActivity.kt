package com.scankit.app

import android.content.Intent
import android.media.MediaActionSound
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Small native helpers so we don't need extra plugins:
 * keep the screen awake, play the system shutter sound, open app settings.
 */
class MainActivity : FlutterActivity() {
    private var shutter: MediaActionSound? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scankit/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "keepScreenOn" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    "shutterSound" -> {
                        try {
                            val s = shutter ?: MediaActionSound().also {
                                it.load(MediaActionSound.SHUTTER_CLICK)
                                shutter = it
                            }
                            s.play(MediaActionSound.SHUTTER_CLICK)
                        } catch (_: Exception) {
                        }
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null)
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        shutter?.release()
        shutter = null
        super.onDestroy()
    }
}
