package com.yuejian.yuejian

import com.ryanheise.audioservice.AudioServiceActivity

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.view.WindowManager

class MainActivity : AudioServiceActivity() {
    private var preparationUsers = 0
    private var previouslyKeptAwake = false
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bookworm/audio_transition")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "beginPreparation" -> {
                        if (preparationUsers == 0) {
                            previouslyKeptAwake = (window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        preparationUsers++
                        result.success(null)
                    }
                    "endPreparation" -> {
                        preparationUsers = maxOf(0, preparationUsers - 1)
                        if (preparationUsers == 0 && !previouslyKeptAwake) {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
