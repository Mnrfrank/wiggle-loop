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
            } else if (call.method == "deviceClass") {
                // R-1: how much texture this phone can hold (picks the sprite tier)
                val am = getSystemService(android.content.Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                val mi = android.app.ActivityManager.MemoryInfo()
                am.getMemoryInfo(mi)
                // U-3: and how strong it is (cores, Android's media performance
                // class on 12+, the chip, the fastest refresh the screen offers)
                val perf = if (android.os.Build.VERSION.SDK_INT >= 31) android.os.Build.VERSION.MEDIA_PERFORMANCE_CLASS else 0
                val soc = if (android.os.Build.VERSION.SDK_INT >= 31) android.os.Build.SOC_MODEL else ""
                @Suppress("DEPRECATION")
                val hz = (if (android.os.Build.VERSION.SDK_INT >= 30) display else windowManager.defaultDisplay)
                    ?.supportedModes?.maxOfOrNull { it.refreshRate } ?: 60f
                result.success(mapOf(
                    "ramMb" to (mi.totalMem / (1024 * 1024)).toInt(),
                    "lowRam" to am.isLowRamDevice,
                    "memClassMb" to am.largeMemoryClass,
                    "sdk" to android.os.Build.VERSION.SDK_INT,
                    "cores" to Runtime.getRuntime().availableProcessors(),
                    "perfClass" to perf,
                    "soc" to soc,
                    "maxHz" to hz.toDouble()
                ))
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
                        // N-1: only a real TEST_LOOP launch gets a report, and never into
                        // this app's own files (a file:// link there would overwrite them)
                        intent?.takeIf { it.action == TEST_LOOP }?.data?.takeIf { safeReportUri(it) }?.let { uri ->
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

    private fun safeReportUri(uri: android.net.Uri): Boolean = when (uri.scheme) {
        "content" -> uri.authority?.startsWith(packageName) == false // another app's provider, never ours
        "file" -> {
            val path = uri.path?.let { java.io.File(it).canonicalPath } ?: ""
            val own = listOfNotNull(applicationInfo.dataDir, filesDir?.parent, getExternalFilesDir(null)?.parentFile?.canonicalPath)
                .map { java.io.File(it).canonicalPath }
            path.isNotEmpty() && own.none { path == it || path.startsWith("$it/") }
        }
        else -> false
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
        val same = d.supportedModes.filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
        // N-1: "off" asks for 60 Hz outright (the system default can stay at
        // 120 Hz on LTPO phones): the fastest mode at or under 60 Hz
        val best = if (on) same.maxByOrNull { it.refreshRate }
            else same.filter { it.refreshRate <= 60.5f }.maxByOrNull { it.refreshRate } ?: same.minByOrNull { it.refreshRate }
        val attrs = window.attributes
        attrs.preferredDisplayModeId = best?.modeId ?: 0
        window.attributes = attrs
    }

    companion object {
        const val TEST_LOOP = "com.google.intent.action.TEST_LOOP"
    }
}
