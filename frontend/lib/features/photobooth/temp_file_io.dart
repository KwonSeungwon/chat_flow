import 'dart:io';

/// 앱 캐시에 남은 임시 파일을 지운다. 이미 없거나 못 지워도 조용히 넘어간다.
Future<void> deleteTempFile(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // 없는 파일
  }
}
