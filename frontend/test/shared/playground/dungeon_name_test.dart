import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/shared/playground/plays.dart';

/// 학습 게임 이름은 "개발 위키던전"이다. 옛 이름(띄어 쓴 "위키 던전", 앞에 "개발"이
/// 없는 "위키던전")이 화면 문구에 남지 않았는지 소스와 웹 셸을 훑는다.
void main() {
  test('로비·로그인 태그·앱바 툴팁이 쓰는 이름', () {
    expect(Play.dungeon.title, '개발 위키던전');
    expect(Play.dungeon.tag, contains('개발 위키던전'));
  });

  test('lib/와 web/에 옛 이름이 남지 않았다', () {
    final old = RegExp(r'위키 던전|(?<!개발 )위키던전');
    final hits = <String>[];
    for (final dir in ['lib', 'web']) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File) continue;
        final path = f.path;
        if (!(path.endsWith('.dart') ||
            path.endsWith('.html') ||
            path.endsWith('.json'))) {
          continue;
        }
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (old.hasMatch(lines[i])) hits.add('$path:${i + 1}: ${lines[i]}');
        }
      }
    }
    expect(hits, isEmpty);
  });

  test('웹 셸(meta description, manifest)에 새 이름이 있다', () {
    expect(File('web/index.html').readAsStringSync(), contains('개발 위키던전'));
    expect(File('web/manifest.json').readAsStringSync(), contains('개발 위키던전'));
  });
}
