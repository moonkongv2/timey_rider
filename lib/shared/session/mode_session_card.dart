import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_mode.dart';
import '../../theme/app_spacing.dart';
import '../../services/vehicle_pack_purchase_controller.dart';
import '../profile/shared_app_scope.dart';
import '../storage/storage_models.dart';
import 'active_session_coordinator.dart';
import 'session_navigation.dart';
import 'session_texts.dart';

class ModeSessionCard extends StatelessWidget {
  const ModeSessionCard({
    super.key,
    required this.owner,
    required this.mode,
    required this.builder,
  });

  final ActiveSessionCoordinator owner;
  final AppMode mode;
  final Widget Function(
    BuildContext context,
    SessionEnvelope session,
    UnifiedSessionHandle handle,
    VoidCallback? onOpen,
  )
  builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: owner,
    builder: (context, _) {
      final session = owner.active;
      final handle = owner.handle;
      if (session == null || session.key.mode != mode || handle == null) {
        return const SizedBox.shrink();
      }
      final key = session.key;
      final canOpen =
          SharedAppScope.of(context).purchases.state.status !=
          VehiclePackPurchaseStatus.purchaseInProgress;
      final VoidCallback? open = canOpen
          ? () => unawaited(
              reviewUnifiedSession(context, key, onlyIfActive: true),
            )
          : null;
      final pending = session.pendingResult;
      if (pending == null) return builder(context, session, handle, open);
      if (mode != AppMode.daily || pending['confirmed'] == true) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: FilledButton(
              key: const ValueKey('sessionChooseSticker'),
              onPressed: open,
              child: Text(SessionTexts(context).resumeAction(session)),
            ),
          ),
        ),
      );
    },
  );
}
