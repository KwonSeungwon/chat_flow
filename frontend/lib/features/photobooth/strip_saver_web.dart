// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'strip_share.dart';

/// 웹: 파일 공유가 되면 공유 시트로 PNG를 넘기고(iPhone은 "이미지 저장"으로 사진 앱),
/// 안 되거나 닫거나 실패하면 내려받는다.
Future<SaveOutcome?> saveStripPng(Uint8List bytes, String fileName) {
  final nav = globalContext['navigator'] as JSObject;
  JSObject? data;
  return shareOrDownload(
    canShare: () {
      if (!nav.has('canShare') || !nav.has('share')) return false;
      data = _shareData(bytes, fileName);
      return nav.callMethod<JSBoolean>('canShare'.toJS, data).toDart;
    },
    share: () => nav.callMethod<JSPromise<JSAny?>>('share'.toJS, data).toDart,
    download: () => _download(bytes, fileName),
  );
}

/// navigator.share에 넘길 {files: [File]}.
JSObject _shareData(Uint8List bytes, String fileName) {
  final fileCtor = globalContext['File'] as JSFunction;
  final file = fileCtor.callAsConstructor<JSObject>(
    [bytes.toJS].toJS,
    fileName.toJS,
    {'type': 'image/png'}.jsify(),
  );
  return JSObject()..['files'] = [file].toJS;
}

void _download(Uint8List bytes, String fileName) {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], 'image/png'));
  html.AnchorElement(href: url)
    ..setAttribute('download', fileName)
    ..click();
  // 내려받기가 시작될 시간을 두고 놓아준다(iOS Safari는 바로 놓으면 실패한다).
  Future.delayed(
      const Duration(seconds: 30), () => html.Url.revokeObjectUrl(url));
}
