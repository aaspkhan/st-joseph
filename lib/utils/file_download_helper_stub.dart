import 'dart:typed_data';

Future<void> downloadBytesAsFile({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/pdf',
}) async {
  throw UnsupportedError('downloadBytesAsFile is not supported on this platform');
}
