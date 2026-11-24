package com.wiggle.loop

import android.os.Build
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wiggle/display").setMethodCallHandler { call, result ->
            if (call.method == "highRefresh") {
                setHighRefresh(call.arguments as? Boolean ?: true)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wiggle/gameloop").setMethodCallHandler { call, result ->
            when (call.method) {
                "scenario" -> {
                    val i = intent
                    result.success(if (i?.action == TEST_LOOP) i.getIntExtra("scenario", 1) else 0)
                }
                // K-3: the emulator play-test launches with --ez wiggle_log true to
                // read the game's '[wiggle]' log lines (quiet otherwise, E-9)
                "loud" -> result.success(intent?.getBooleanExtra("wiggle_log", false) == true)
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

    // ===== E-6: HIGH REFRESH RATE =====
    // Many 90/120 Hz phones hold apps at 60 Hz unless they ask. The game asks for
    // the fastest mode at the current resolution (its logic already steps at
    // 1/120 s), and back to the default when reduce effects / the frame governor
    // want calm.
    private fun setHighRefresh(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val d = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
        d ?: return
        val now = d.mode
        val best = if (on) d.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .maxByOrNull { it.refreshRate } else null
        val attrs = window.attributes
        attrs.preferredDisplayModeId = best?.modeId ?: 0
        window.attributes = attrs
    }

    companion object {
        const val TEST_LOOP = "com.google.intent.action.TEST_LOOP"
    }
}
