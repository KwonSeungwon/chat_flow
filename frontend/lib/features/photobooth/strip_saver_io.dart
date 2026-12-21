import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'strip_share.dart';

/// Android: 저장 위치를 고르게 하고 PNG를 쓴다. 사용자가 취소하면 null.
Future<SaveOutcome?> saveStripPng(Uint8List bytes, String fileName) async {
  final path = await FilePicker.platform.saveFile(
    fileName: fileName,
    type: FileType.image,
    bytes: bytes,
  );
  return path == null ? null : SaveOutcome.saved;
}
