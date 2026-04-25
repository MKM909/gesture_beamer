package com.example.gesturebeam_android

import android.os.Build
import android.os.PerformanceHintManager
import android.os.Process
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.gesturebeam/performance"
    private var hintSession: PerformanceHintManager.Session? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "boostCpuForTransfer") {
                boostCpuForTransfer()
                result.success(null)
            } else if (call.method == "endBoost") {
                endBoost()
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun boostCpuForTransfer() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val hintManager = getSystemService(PerformanceHintManager::class.java)
            if (hintManager != null) {
                // Hint for a 1ms target duration to force CPU upscaling
                hintSession = hintManager.createHintSession(
                    intArrayOf(Process.myTid()),
                    1_000_000L
                )
            }
        }
    }

    private fun endBoost() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            hintSession?.close()
            hintSession = null
        }
    }
}
