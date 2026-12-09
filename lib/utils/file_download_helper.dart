import 'dart:typed_data';

import 'file_download_helper_stub.dart'
    if (dart.library.js_interop) 'file_download_helper_web.dart' as platform_impl;

Future<void> downloadBytesAsFile({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/pdf',
}) async {
  await platform_impl.downloadBytesAsFile(
    bytes: bytes,
    filename: filename,
    mimeType: mimeType,
  );
}
