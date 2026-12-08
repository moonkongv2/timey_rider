import AVFoundation
import CallKit
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioInterruptionBridge: AudioInterruptionBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    audioInterruptionBridge = AudioInterruptionBridge(
      messenger: engineBridge.applicationRegistrar.messenger()
    )
  }
}

private final class AudioInterruptionBridge: NSObject, FlutterStreamHandler {
  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private let callObserver = CXCallObserver()
  private var eventSink: FlutterEventSink?
  private var interruptionObserver: NSObjectProtocol?
  private var latestActivationId: Int = 0

  init(messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: "com.timeyrider.app/audio_interruption",
      binaryMessenger: messenger
    )
    eventChannel = FlutterEventChannel(
      name: "com.timeyrider.app/audio_interruption_events",
      binaryMessenger: messenger
    )
    super.init()
    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    eventChannel.setStreamHandler(self)
  }

  deinit {
    removeInterruptionObserver()
  }

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    eventSink = events
    installInterruptionObserver()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    removeInterruptionObserver()
    eventSink = nil
    return nil
  }

  private func installInterruptionObserver() {
    removeInterruptionObserver()
    interruptionObserver = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main
    ) { [weak self] notification in
      self?.handleInterruptionNotification(notification)
    }
  }

  private func removeInterruptionObserver() {
    if let observer = interruptionObserver {
      NotificationCenter.default.removeObserver(observer)
      interruptionObserver = nil
    }
  }

  private func handleInterruptionNotification(_ notification: Notification) {
    guard
      let userInfo = notification.userInfo,
      let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
      let type = AVAudioSession.InterruptionType(rawValue: rawType)
    else {
      return
    }

    switch type {
    case .began:
      if let wasSuspended = userInfo[AVAudioSessionInterruptionWasSuspendedKey] as? Bool,
         wasSuspended {
        return
      }
      eventSink?(["type": "began"])
    case .ended:
      let rawOptions = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
      eventSink?([
        "type": "ended",
        "shouldResume": options.contains(.shouldResume),
      ])
    @unknown default:
      break
    }
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "queryState":
      let session = AVAudioSession.sharedInstance()
      let isCallActive = callObserver.calls.contains { !$0.hasEnded }
      result([
        "isOtherAudioPlaying": session.isOtherAudioPlaying,
        "secondaryAudioShouldBeSilencedHint": session.secondaryAudioShouldBeSilencedHint,
        "isCallActive": isCallActive,
        "supportsSessionReactivation": true,
      ])
    case "reactivateAudioSession":
      if let args = call.arguments as? [String: Any],
         let activationId = args["activationId"] as? Int,
         activationId > latestActivationId {
        latestActivationId = activationId
      }
      do {
        try AVAudioSession.sharedInstance().setActive(true)
        result(true)
      } catch {
        NSLog("AudioInterruptionBridge: setActive(true) failed: %@", error.localizedDescription)
        result(false)
      }
    case "deactivateAudioSessionIfMatching":
      guard
        let args = call.arguments as? [String: Any],
        let activationId = args["activationId"] as? Int,
        activationId == latestActivationId
      else {
        result(false)
        return
      }
      do {
        try AVAudioSession.sharedInstance().setActive(
          false,
          options: .notifyOthersOnDeactivation
        )
        result(true)
      } catch {
        NSLog(
          "AudioInterruptionBridge: deactivateAudioSessionIfMatching failed: %@",
          error.localizedDescription
        )
        result(false)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
