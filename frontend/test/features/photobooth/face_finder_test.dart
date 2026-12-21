import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/face_finder.dart';

void main() {
  group('faceToCell: 원본 사진의 얼굴을 칸 정규 좌표로 옮긴다', () {
    test('4:3 원본이면 그대로 비율만 바꾼다', () {
      final r = faceToCell(
          const Rect.fromLTWH(100, 75, 100, 150), const Size(400, 300),
          mirror: false)!;
      expect(r.left, closeTo(0.25, 1e-9));
      expect(r.top, closeTo(0.25, 1e-9));
      expect(r.width, closeTo(0.25, 1e-9));
      expect(r.height, closeTo(0.5, 1e-9));
    });

    test('거울로 합성하면 좌우를 뒤집는다', () {
      final r = faceToCell(
          const Rect.fromLTWH(100, 75, 100, 150), const Size(400, 300),
          mirror: true)!;
      expect(r.left, closeTo(0.5, 1e-9));
      expect(r.right, closeTo(0.75, 1e-9));
    });

    test('16:9 원본은 칸처럼 가운데를 잘라 낸 좌표로', () {
      // 1600x900에서 4:3 칸은 가운데 1200폭(왼쪽 200 잘림).
      final r = faceToCell(
          const Rect.fromLTWH(800, 300, 120, 160), const Size(1600, 900),
          mirror: false)!;
      expect(r.left, closeTo(600 / 1200, 1e-9));
      expect(r.width, closeTo(120 / 1200, 1e-9));
      expect(r.top, closeTo(300 / 900, 1e-9));
    });

    test('잘려 나간 쪽에 있는 얼굴은 버린다', () {
      expect(
          faceToCell(
              const Rect.fromLTWH(20, 300, 120, 160), const Size(1600, 900),
              mirror: false),
          isNull);
    });
  });
}
