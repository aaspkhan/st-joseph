import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Utility class to compress and optimize images before uploading to cloud storage.
/// Dramatically reduces storage usage (typically 80-95% reduction) so free-tier limits last years.
class ImageCompressor {
  /// Checks if the file name has a common image extension.
  static bool isImageFile(String fileName) {
    final lower = fileName.toLowerCase().trim();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp');
  }

  /// Compresses raw image bytes to an optimized JPEG.
  ///
  /// - [maxWidth]: Maximum dimension (width or height) in pixels. Default is 1080px (Full HD clarity for certificates).
  /// - [quality]: JPEG compression quality between 1 and 100. Default is 75 (excellent readability for text & certificates).
  ///
  /// Returns compressed bytes, or the original bytes if the file cannot be decoded or is already smaller.
  static Future<Uint8List> compressImageBytes(
    Uint8List rawBytes, {
    int maxWidth = 1080,
    int quality = 75,
  }) async {
    // If the image is already tiny (< 80 KB), skipping re-compression avoids unnecessary work.
    if (rawBytes.lengthInBytes < 80 * 1024) {
      return rawBytes;
    }

    try {
      // Decode image
      final original = img.decodeImage(rawBytes);
      if (original == null) {
        debugPrint('[ImageCompressor] Unable to decode image; returning original bytes');
        return rawBytes;
      }

      img.Image processed = original;

      // Resize down while maintaining aspect ratio if either dimension exceeds maxWidth
      if (original.width > maxWidth || original.height > maxWidth) {
        if (original.width >= original.height) {
          processed = img.copyResize(original, width: maxWidth);
        } else {
          processed = img.copyResize(original, height: maxWidth);
        }
      }

      // Re-encode to optimized JPEG
      final compressed = img.encodeJpg(processed, quality: quality);
      final compressedBytes = Uint8List.fromList(compressed);

      final originalKB = (rawBytes.lengthInBytes / 1024).toStringAsFixed(1);
      final compressedKB = (compressedBytes.lengthInBytes / 1024).toStringAsFixed(1);
      final savedPercent = ((1 - (compressedBytes.lengthInBytes / rawBytes.lengthInBytes)) * 100).toStringAsFixed(0);

      debugPrint(
        '[ImageCompressor] Optimized image: $originalKB KB -> $compressedKB KB ($savedPercent% space saved)',
      );

      // Only return compressed if it's actually smaller
      if (compressedBytes.lengthInBytes < rawBytes.lengthInBytes) {
        return compressedBytes;
      }
      return rawBytes;
    } catch (e) {
      debugPrint('[ImageCompressor] Compression skipped due to error: $e');
      return rawBytes;
    }
  }

  /// Normalizes an image file name to end in `.jpg` if it was converted to JPEG.
  static String ensureJpegExtension(String fileName) {
    if (!isImageFile(fileName)) return fileName;
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1) return '$fileName.jpg';
    final base = fileName.substring(0, dotIndex);
    return '$base.jpg';
  }
}
