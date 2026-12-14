import 'dart:typed_data';

/// Reglas de subida de avatar alineadas con el bucket `avatars` de Supabase
/// (`file_size_limit = 5242880`, `allowed_mime_types = jpeg/png/webp`).
abstract final class AvatarUploadPolicy {
  static const int maxBytes = 5242880;

  static const Set<String> allowedMimeTypes = {
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  static const Map<String, String> _mimeByExtension = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  static const Map<String, String> _extensionByMime = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
  };

  /// Normaliza una extensión (`.JPEG` → `jpeg`).
  static String normalizeExtension(String extension) {
    var value = extension.trim().toLowerCase();
    if (value.startsWith('.')) {
      value = value.substring(1);
    }
    return value;
  }

  /// Normaliza un MIME type (` Image/JPEG ` → `image/jpeg`).
  static String normalizeMimeType(String mimeType) =>
      mimeType.trim().toLowerCase();

  /// MIME a partir de la extensión, o `null` si no está permitida.
  static String? mimeTypeForExtension(String extension) =>
      _mimeByExtension[normalizeExtension(extension)];

  /// Extensión canónica para un MIME permitido, o `null`.
  static String? extensionForMimeType(String mimeType) =>
      _extensionByMime[normalizeMimeType(mimeType)];

  /// Extrae la extensión de un nombre/ruta de fichero (`foto.PNG` → `png`).
  static String extensionFromFileName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) {
      return '';
    }
    return normalizeExtension(fileName.substring(dot + 1));
  }

  /// Detecta el MIME real inspeccionando los magic bytes (cabecera binaria)
  /// de la imagen para soportar Flutter Web (blobs sin extensión o `mimeType: ""`)
  /// y rechazar archivos renombrados con formatos no soportados (GIF/HEIC/etc.).
  static String? detectMimeTypeFromBytes(Uint8List bytes) {
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    // WEBP: "RIFF" .... "WEBP"
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  /// Resuelve el par canónico `(mimeType, fileExtension)` a partir de los bytes,
  /// el `mimeType` reportado por la plataforma (que en Web puede ser `""`) y el
  /// nombre de archivo. Prioriza siempre la cabecera binaria real si se reconoce.
  static ({String mimeType, String fileExtension}) resolveFormat({
    required Uint8List bytes,
    String? platformMimeType,
    String? fileName,
  }) {
    final sniffedMime = detectMimeTypeFromBytes(bytes);
    if (sniffedMime != null) {
      return (
        mimeType: sniffedMime,
        fileExtension: extensionForMimeType(sniffedMime)!,
      );
    }

    // Si los bytes tienen cabecera pero NO coinciden con JPG/PNG/WEBP (p. ej. GIF89a,
    // ftyp/HEIC o texto arbitrario), no debemos confiar en una extensión `.jpg` falsa.
    if (_looksLikeKnownUnsupportedMagicBytes(bytes)) {
      return (mimeType: 'application/octet-stream', fileExtension: '');
    }

    final rawExt = fileName != null ? extensionFromFileName(fileName) : '';
    final cleanPlatformMime = (platformMimeType ?? '').trim().toLowerCase();
    final resolvedMime = cleanPlatformMime.isNotEmpty
        ? cleanPlatformMime
        : (mimeTypeForExtension(rawExt) ?? 'application/octet-stream');
    final canonicalExt = extensionForMimeType(resolvedMime) ?? rawExt;

    return (mimeType: resolvedMime, fileExtension: canonicalExt);
  }

  static bool _looksLikeKnownUnsupportedMagicBytes(Uint8List bytes) {
    // GIF: "GIF8"
    if (bytes.length >= 4 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // BM (BMP)
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }
    // ISO BMFF / HEIC / AVIF ("ftyp" en offset 4..7)
    if (bytes.length >= 8 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      return true;
    }
    return false;
  }

  /// Devuelve un mensaje de error en español o `null` si el fichero es válido.
  static String? validate({
    required int sizeBytes,
    required String mimeType,
    String? fileExtension,
    Uint8List? bytes,
  }) {
    if (sizeBytes <= 0) {
      return 'La imagen está vacía.';
    }
    if (sizeBytes > maxBytes) {
      return 'La imagen supera el máximo de 5 MB.';
    }
    if (bytes != null && _looksLikeKnownUnsupportedMagicBytes(bytes)) {
      return 'Formato no permitido. Usa JPG, PNG o WEBP.';
    }
    final mime = normalizeMimeType(mimeType);
    if (!allowedMimeTypes.contains(mime)) {
      return 'Formato no permitido. Usa JPG, PNG o WEBP.';
    }
    if (bytes != null) {
      final sniffed = detectMimeTypeFromBytes(bytes);
      if (sniffed != null && sniffed != mime) {
        return 'El contenido real de la imagen no coincide con su formato declarado.';
      }
    }
    if (fileExtension != null) {
      final extMime = mimeTypeForExtension(fileExtension);
      if (extMime == null || extMime != mime) {
        return 'La extensión del archivo no coincide con su formato.';
      }
    }
    return null;
  }
}
