import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

bool _isUserCancel(Object e) => e.toString().contains('AbortError');

Future<bool> webShareFile({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/pdf',
  String? title,
  String? text,
}) async {
  try {
    final file = web.File(
      [bytes.toJS].toJS,
      filename,
      web.FilePropertyBag(type: mimeType),
    );
    final data = web.ShareData(
      files: [file].toJS,
      title: title ?? filename,
      text: text ?? '',
    );
    final navigator = web.window.navigator;
    if (!navigator.canShare(data)) return false;
    await navigator.share(data).toDart;
    return true;
  } catch (e) {
    // User dismissed the share sheet: treat as handled, don't fall back to download.
    if (_isUserCancel(e)) return true;
    return false;
  }
}

Future<bool> webShareText({String? title, required String text}) async {
  try {
    final data = web.ShareData(title: title ?? '', text: text);
    final navigator = web.window.navigator;
    if (!navigator.canShare(data)) return false;
    await navigator.share(data).toDart;
    return true;
  } catch (e) {
    if (_isUserCancel(e)) return true;
    return false;
  }
}
