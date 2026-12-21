import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/temp_file.dart';

void main() {
  test('찍은 사진 임시 파일을 지운다', () async {
    final dir = await Directory.systemTemp.createTemp('booth');
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/CAP123.jpg')..writeAsBytesSync([1, 2, 3]);
    await deleteTempFile(f.path);
    expect(f.existsSync(), isFalse);
  });

  test('없는 파일이어도 던지지 않는다', () async {
    await deleteTempFile('${Directory.systemTemp.path}/no-such-booth-file.jpg');
  });
}
