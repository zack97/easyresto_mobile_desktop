package com.easyresto.easyresto_native

import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val alertHandler = Handler(Looper.getMainLooper())
    private var alertTone: ToneGenerator? = null
    private var alertCount = 0
    private val alertTick = object : Runnable {
        override fun run() {
            val tone = alertTone ?: return
            if (alertCount >= 6) {
                tone.stopTone()
                tone.release()
                alertTone = null
                return
            }
            tone.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 650)
            alertCount++
            alertHandler.postDelayed(this, 900)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.easyresto/alerts")
            .setMethodCallHandler { call, result ->
                if (call.method == "ringIncoming") {
                    alertHandler.removeCallbacks(alertTick)
                    alertTone?.release()
                    alertTone = ToneGenerator(AudioManager.STREAM_ALARM, 100)
                    alertCount = 0
                    alertHandler.post(alertTick)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        alertHandler.removeCallbacks(alertTick)
        alertTone?.release()
        alertTone = null
        super.onDestroy()
    }
}
