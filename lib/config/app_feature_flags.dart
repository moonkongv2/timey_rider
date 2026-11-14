import 'package:flutter/foundation.dart';

abstract final class AppFeatureFlags {
  static const bool unificationPreviewRequested = bool.fromEnvironment(
    'ENABLE_UNIFICATION_PREVIEW',
    defaultValue: false,
  );

  static const bool unificationPreviewAvailable =
      !kReleaseMode && unificationPreviewRequested;

  static const bool motivationMediaAvailable = bool.fromEnvironment(
    'ENABLE_MOTIVATION_MEDIA',
    defaultValue: false,
  );
}
