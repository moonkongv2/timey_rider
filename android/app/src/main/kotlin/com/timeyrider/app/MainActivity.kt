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
          result.success(
            mapOf(
              "isOtherAudioPlaying" to isMusicActive,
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
