import 'dart:typed_data';

import 'web_share_helper_stub.dart'
    if (dart.library.js_interop) 'web_share_helper_web.dart' as platform_impl;

/// Opens the browser's native share sheet (Web Share API) with a file attached.
/// Returns `true` if the share sheet was shown (or the user cancelled it),
/// `false` if file sharing is not supported so the caller can fall back.
Future<bool> webShareFile({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/pdf',
  String? title,
  String? text,
}) =>
    platform_impl.webShareFile(
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      title: title,
      text: text,
    );

/// Opens the browser's native share sheet with plain text.
/// Returns `false` if the Web Share API is unavailable.
Future<bool> webShareText({String? title, required String text}) =>
    platform_impl.webShareText(title: title, text: text);
