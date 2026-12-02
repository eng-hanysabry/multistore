import 'dart:typed_data';

/// The image formats the backend accepts (JPEG, PNG, WebP). The format is
/// sniffed from the bytes, never taken from the file name or a picker hint.
enum ImageKind {
  jpeg('image/jpeg', 'jpg'),
  png('image/png', 'png'),
  webp('image/webp', 'webp');

  const ImageKind(this.mimeType, this.extension);

  final String mimeType;
  final String extension;
}

/// Backend intake cap (5 MB). Checked before any upload starts.
const int maxImageBytes = 5 * 1024 * 1024;

/// Why a picked image is refused locally. The backend stays the final
/// authority (it also checks the decoded dimensions).
enum ImageIssue { empty, tooLarge, unsupportedType }

/// Returns the format whose magic bytes [bytes] start with, or null.
ImageKind? sniffImageKind(Uint8List bytes) {
  bool starts(List<int> magic, {int offset = 0}) {
    if (bytes.length < offset + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[offset + i] != magic[i]) return false;
    }
    return true;
  }

  if (starts(const [0xFF, 0xD8, 0xFF])) return ImageKind.jpeg;
  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return ImageKind.png;
  }
  // RIFF <size> WEBP
  if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
      starts(const [0x57, 0x45, 0x42, 0x50], offset: 8)) {
    return ImageKind.webp;
  }
  return null;
}

/// Local pre-upload validation by size and sniffed type. Size is judged
/// first so an oversized file is never inspected further.
ImageIssue? validateImage(int byteLength, Uint8List? bytes) {
  if (byteLength == 0) return ImageIssue.empty;
  if (byteLength > maxImageBytes) return ImageIssue.tooLarge;
  if (bytes == null || bytes.isEmpty) return ImageIssue.empty;
  return sniffImageKind(bytes) == null ? ImageIssue.unsupportedType : null;
}
