import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/booth_theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('새해 화면 색: 한지 바탕·카드 위 글자와 홍 버튼 위 글자가 읽힌다', () {
    for (final bg in [BoothColors.ivory, BoothColors.card]) {
      expect(_contrast(BoothColors.ink, bg), greaterThanOrEqualTo(4.5));
      expect(_contrast(BoothColors.subInk, bg), greaterThanOrEqualTo(4.5));
      expect(_contrast(BoothColors.red, bg), greaterThanOrEqualTo(4.5),
          reason: '고른 값 글자');
      expect(_contrast(BoothColors.redDeep, bg), greaterThanOrEqualTo(4.5));
    }
    expect(_contrast(BoothColors.onRed, BoothColors.red),
        greaterThanOrEqualTo(4.5));
    // 금박 장식은 홍 버튼 위에서 보인다(장식이라 3:1).
    expect(_contrast(BoothColors.gold, BoothColors.red),
        greaterThanOrEqualTo(3));
  });

  testWidgets('화면 바탕은 한지 결이다(니트 아님)', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: HanjiBackdrop(child: SizedBox(width: 400, height: 800))));
    expect(find.byType(HanjiBackdrop), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
