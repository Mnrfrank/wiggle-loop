package com.wiggle.loop

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// ===== TEST LAB: GAME LOOP =====
// Firebase Test Lab starts the game with the TEST_LOOP intent and a scenario
// number; lib/debug/game_loop.dart plays it, hands back a JSON report (written
// to the results file Test Lab passes as the intent's data) and the activity
// closes, which ends the loop. A normal launch reports scenario 0.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wiggle/gameloop").setMethodCallHandler { call, result ->
            when (call.method) {
                "scenario" -> {
                    val i = intent
                    result.success(if (i?.action == TEST_LOOP) i.getIntExtra("scenario", 1) else 0)
                }
                "finish" -> {
                    val report = call.argument<String>("results") ?: "{}"
                    try {
                        intent?.data?.let { uri ->
                            contentResolver.openAssetFileDescriptor(uri, "w")?.use { fd ->
                                fd.createOutputStream().use { it.write(report.toByteArray()) }
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.w("wiggle", "game loop results: $e")
                    }
                    result.success(true)
                    finishAndRemoveTask()
                }
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        const val TEST_LOOP = "com.google.intent.action.TEST_LOOP"
    }
}
