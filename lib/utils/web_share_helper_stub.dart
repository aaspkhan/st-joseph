import 'dart:typed_data';

Future<bool> webShareFile({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/pdf',
  String? title,
  String? text,
}) async =>
    false;

Future<bool> webShareText({String? title, required String text}) async => false;
