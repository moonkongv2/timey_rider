package com.timeyrider.app

import android.content.Context
import android.media.AudioManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "com.timeyrider.app/audio_interruption",
    ).setMethodCallHandler { call, result ->
      when (call.method) {
        "queryState" -> {
          val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
          val mode = audioManager?.mode ?: AudioManager.MODE_NORMAL
          val isCallActive =
            mode == AudioManager.MODE_IN_CALL ||
              mode == AudioManager.MODE_IN_COMMUNICATION ||
              mode == AudioManager.MODE_RINGTONE
          val isMusicActive = audioManager?.isMusicActive ?: false
          // Playback configurations exposed to ordinary apps do not identify
          // their owner. isMusicActive includes our own tracks.
          val appAudioStopped = call.argument<Boolean>("appAudioStopped") == true
          result.success(
            mapOf(
              "isOtherAudioPlaying" to (appAudioStopped && isMusicActive),
              "isOtherAudioKnown" to (audioManager != null && (appAudioStopped || !isMusicActive)),
              "secondaryAudioShouldBeSilencedHint" to false,
              "isCallActive" to isCallActive,
              "supportsSessionReactivation" to false,
            ),
          )
        }
        else -> result.notImplemented()
      }
    }
  }
}
