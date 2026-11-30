import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import '../../theme/app_spacing.dart';
import 'session_texts.dart';

class SessionRecoveryNotice extends StatefulWidget {
  const SessionRecoveryNotice({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  State<SessionRecoveryNotice> createState() => _SessionRecoveryNoticeState();
}

class _SessionRecoveryNoticeState extends State<SessionRecoveryNotice> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (!mounted || _retrying) return;
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } catch (_) {
      // The owner retains the failure until recovery succeeds.
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(SessionTexts(context).saveError, textAlign: TextAlign.center),
          TextButton(
            onPressed: _retrying ? null : () => unawaited(_retry()),
            child: Text(AppTexts.of(context).common.retry),
          ),
        ],
      ),
    ),
  );
}
