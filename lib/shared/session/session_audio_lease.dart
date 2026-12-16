import '../../services/timer_audio_service.dart';
import '../../features/mealtime/services/timer_audio_service.dart' as meal;
import 'active_session_coordinator.dart';
import 'presentation_lease.dart';

/// Both original modes use the same Timey audio assets/volumes. Only the visible
/// presentation may command the root player group; the arrival alarm stays root-owned.
class SessionAudioLease implements TimerAudioService, meal.TimerAudioService {
  SessionAudioLease(this.owner, this.lease) {
    stopAll();
  }
  final ActiveSessionCoordinator owner;
  final PresentationLease lease;
  Future<void> _run(
    Future<void> Function(TimerAudioService) action, {
    bool play = false,
  }) => owner.presentationAudio(lease, action, requiresForeground: play);
  @override
  Future<void> startOrResumeBgm({bool Function()? canStart}) =>
      owner.presentationAudio(
        lease,
        (audio) async {
          if (canStart?.call() == false) return;
          await audio.startOrResumeBgm(canStart: canStart);
        },
        requiresForeground: true,
        propagateFailure: true,
      );
  @override
  Future<void> pauseBgm() => _run((a) => a.pauseBgm());
  @override
  Future<void> stopBgm() => _run((a) => a.stopBgm());
  @override
  Future<void> playMarkerSfx() => _run((a) => a.playMarkerSfx(), play: true);
  @override
  Future<void> playCourseLoading() =>
      _run((a) => a.playCourseLoading(), play: true);
  @override
  Future<void> stopCourseLoading() => _run((a) => a.stopCourseLoading());
  @override
  Future<void> playReadyStartBeep() =>
      _run((a) => a.playReadyStartBeep(), play: true);
  @override
  Future<void> stopReadyStartBeep() => _run((a) => a.stopReadyStartBeep());
  @override
  Future<void> playFinishDriveShortSfx() =>
      _run((a) => a.playFinishDriveShortSfx(), play: true);
  @override
  Future<void> playFinishDriveLongSfx() =>
      _run((a) => a.playFinishDriveLongSfx(), play: true);
  @override
  Future<void> stopFinishDriveSfx() => _run((a) => a.stopFinishDriveSfx());
  @override
  Future<void> playFinishArrivalSfx() =>
      _run((a) => a.playFinishArrivalSfx(), play: true);
  @override
  Future<void> startTimerEndAlarm() async {} // Root clock owns this lease.
  @override
  Future<void> stopTimerEndAlarm() async {}
  @override
  Future<void> stopEffects() => _run((a) => a.stopEffects());
  @override
  Future<void> stopAll() => owner.stopPresentationAudio(lease);
  @override
  Future<void> dispose() async {} // Borrowed group is disposed by root only.
}
