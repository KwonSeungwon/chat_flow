// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

/// 웹: PNG를 내려받는다.
Future<bool> saveStripPng(Uint8List bytes, String fileName) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], 'image/png'));
  html.AnchorElement(href: url)
    ..setAttribute('download', fileName)
    ..click();
  // 내려받기가 시작될 시간을 두고 놓아준다(iOS Safari는 바로 놓으면 실패한다).
  Future.delayed(
      const Duration(seconds: 30), () => html.Url.revokeObjectUrl(url));
  return true;
}
