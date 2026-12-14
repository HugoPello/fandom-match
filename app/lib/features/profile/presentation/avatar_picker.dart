import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/avatar_upload_policy.dart';

/// Imagen elegida por el usuario, aún sin subir.
@immutable
class PickedAvatar {
  const PickedAvatar({
    required this.bytes,
    required this.fileExtension,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String fileExtension;
  final String mimeType;

  /// Mensaje de error en español o `null` si cumple la política del bucket.
  String? get validationError => AvatarUploadPolicy.validate(
    sizeBytes: bytes.length,
    mimeType: mimeType,
    fileExtension: fileExtension,
    bytes: bytes,
  );
}

/// Abstracción del selector de imágenes (sustituible en tests).
abstract interface class AvatarPicker {
  /// Devuelve `null` si el usuario cancela.
  Future<PickedAvatar?> pickFromGallery();
}

/// Selector real con `image_picker` (Android / iOS / Web).
class ImagePickerAvatarPicker implements AvatarPicker {
  ImagePickerAvatarPicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedAvatar?> pickFromGallery() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (file == null) {
      return null;
    }
    final bytes = await file.readAsBytes();
    final resolved = AvatarUploadPolicy.resolveFormat(
      bytes: bytes,
      platformMimeType: file.mimeType,
      fileName: file.name,
    );
    return PickedAvatar(
      bytes: bytes,
      fileExtension: resolved.fileExtension,
      mimeType: resolved.mimeType,
    );
  }
}

final avatarPickerProvider = Provider<AvatarPicker>((ref) {
  return ImagePickerAvatarPicker();
});
