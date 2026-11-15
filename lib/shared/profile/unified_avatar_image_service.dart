import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as paths;
import '../../services/local_avatar_image_service.dart';
import '../storage/storage_models.dart';

/// Unified images have one durable Documents root. No temporary-directory fallback.
class UnifiedAvatarImageService extends LocalAvatarImageService {
  UnifiedAvatarImageService(this.documentsDirectory, {this.writeImage});
  final Directory documentsDirectory;
  final Future<void> Function(File file, Uint8List bytes)? writeImage;
  static const directoryName = 'unified_avatar_images';

  String referenceFor(String value) {
    final reference = paths.isAbsolute(value)
        ? paths.relative(paths.normalize(value), from: documentsDirectory.path)
        : value;
    final normalized = paths.normalize(reference);
    if (normalized != reference ||
        paths.isAbsolute(normalized) ||
        !normalized.startsWith('$directoryName${paths.separator}') ||
        normalized.split(paths.separator).contains('..')) {
      throw const UnifiedDataException(
        'Avatar reference is outside the unified directory',
      );
    }
    return normalized;
  }

  String pathFor(String reference) =>
      paths.join(documentsDirectory.path, referenceFor(reference));

  JsonMap encodeProfilePaths(JsonMap value) => _mapPaths(value, referenceFor);
  JsonMap resolveProfilePaths(JsonMap value) => _mapPaths(value, pathFor);
  JsonMap _mapPaths(JsonMap value, String Function(String) convert) {
    final result = copyJson(value);
    final path = result['customAvatarImagePath'];
    if (path is String && path.isNotEmpty) {
      result['customAvatarImagePath'] = convert(path);
    }
    final avatars = result['customAvatarsByVehicle'];
    if (avatars is Map) {
      for (final raw in avatars.values) {
        final imagePath = (raw as Map)['imagePath'];
        if (imagePath is String && imagePath.isNotEmpty) {
          raw['imagePath'] = convert(imagePath);
        }
      }
    }
    return result;
  }

  Set<String> references(JsonMap profile) => {
    if (profile['customAvatarImagePath'] case final String value
        when value.isNotEmpty)
      referenceFor(value),
    for (final raw in (profile['customAvatarsByVehicle'] as Map? ?? {}).values)
      if (raw case {'imagePath': final String value} when value.isNotEmpty)
        referenceFor(value),
  };
  Future<void> verifyNewReferences(JsonMap next, JsonMap previous) async {
    for (final reference in references(next).difference(references(previous))) {
      if (!await File(pathFor(reference)).exists()) {
        throw const UnifiedDataException(
          'Avatar file must be durable before its reference is committed',
        );
      }
    }
  }

  @override
  Future<String> savePickedAvatarImage(XFile pickedFile) async {
    final bytes = LocalAvatarImageService.normalizeAvatarImageBytes(
      await pickedFile.readAsBytes(),
    );
    if (bytes == null) throw const FormatException('Unsupported avatar image');
    final directory = Directory(
      paths.join(documentsDirectory.path, directoryName),
    );
    await directory.create(recursive: true);
    final file = File(
      paths.join(directory.path, 'avatar_${newUnifiedId()}.png'),
    );
    if (writeImage != null) {
      await writeImage!(file, bytes);
    } else {
      await file.writeAsBytes(bytes, flush: true);
    }
    if (!listEquals(await file.readAsBytes(), bytes)) {
      throw const FileSystemException('Avatar write verification failed');
    }
    return file.path;
  }

  @override
  Future<bool> exists(String? imagePath) async =>
      imagePath != null &&
      imagePath.isNotEmpty &&
      await File(pathFor(imagePath)).exists();
  @override
  Future<void> deleteAvatarImage(String? imagePath) async {
    // P4 deliberately retains image files, including abandoned edits. A later
    // collector must account for profile, active and all recoverable outcomes.
    // Retention prevents a profile edit or old screen from deleting a live snapshot.
  }
}
