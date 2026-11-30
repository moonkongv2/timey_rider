import 'dart:async';

import 'package:flutter/material.dart';

import '../../navigation/app_route_observer.dart';
import '../../theme/app_spacing.dart';
import '../storage/storage_models.dart';
import 'active_session_coordinator.dart';
import 'session_navigation.dart';
import 'session_texts.dart';

class SessionAlarmNotice extends StatelessWidget {
  const SessionAlarmNotice({super.key, required this.owner});

  final ActiveSessionCoordinator owner;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([owner, appRouteObserver.currentPage]),
    builder: (context, _) {
      final key = owner.unacknowledgedAlarmKey;
      final route = appRouteObserver.currentPage.value;
      if (key == null || route?.settings.name?.endsWith('/timer') == true) {
        return const SizedBox.shrink();
      }
      return _AlarmAction(key: ValueKey(key), owner: owner, sessionKey: key);
    },
  );
}

class _AlarmAction extends StatefulWidget {
  const _AlarmAction({
    super.key,
    required this.owner,
    required this.sessionKey,
  });

  final ActiveSessionCoordinator owner;
  final SessionKey sessionKey;

  @override
  State<_AlarmAction> createState() => _AlarmActionState();
}

class _AlarmActionState extends State<_AlarmAction> {
  bool _muting = false;

  Future<void> _mute() async {
    if (!mounted || _muting) return;
    final owner = widget.owner;
    final key = widget.sessionKey;
    if (owner.unacknowledgedAlarmKey != key) return;
    setState(() => _muting = true);
    try {
      await owner.acknowledgeAlarm(expectedKey: key);
    } on StorageConflict {
      // The coordinator reloaded the session.
    } catch (_) {
      if (mounted && owner.unacknowledgedAlarmKey == key) {
        showSessionSaveFailure(context);
      }
    } finally {
      if (mounted) setState(() => _muting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = SessionTexts(context);
    return SafeArea(
      minimum: const EdgeInsets.all(AppSpacing.sm),
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * .45,
          ),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              elevation: 4,
              borderRadius: BorderRadius.circular(16),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Text(texts.timeIsUp),
                    ),
                    TextButton(
                      key: const ValueKey('sessionAlarmMute'),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onSurface,
                      ),
                      onPressed: _muting ? null : () => unawaited(_mute()),
                      child: Text(texts.mute),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
