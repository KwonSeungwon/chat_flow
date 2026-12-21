import 'dart:typed_data';

/// 저장 버튼을 누른 결과. null은 사용자가 저장 위치 고르기를 취소한 것.
enum SaveOutcome {
  /// 파일로 저장했다(Android).
  saved,

  /// 공유 시트로 넘겼다(웹, iPhone은 여기서 "이미지 저장"으로 사진 앱에 들어간다).
  shared,

  /// 브라우저 내려받기를 시작했다(웹). 실제로 저장됐는지는 알 수 없다.
  downloaded,
}

typedef StripSaver = Future<SaveOutcome?> Function(
    Uint8List bytes, String fileName);

/// 파일 공유가 되면 공유 시트를 열고, 안 되거나 닫거나 실패하면 내려받는다.
///
/// [share]는 첫 await 전에 동기로 부른다. Safari는 사용자 제스처가 이어진
/// 동안에만 navigator.share를 허용하기 때문이다.
Future<SaveOutcome> shareOrDownload({
  required bool Function() canShare,
  required Future<void> Function() share,
  required void Function() download,
}) async {
  bool can;
  try {
    can = canShare();
  } catch (_) {
    can = false;
  }
  if (can) {
    try {
      await share();
      return SaveOutcome.shared;
    } catch (_) {
      // 공유 시트를 닫았거나(AbortError) 공유가 막혔다. 실패로 알리지 않고 내려받는다.
    }
  }
  download();
  return SaveOutcome.downloaded;
}
