import 'package:flutter/painting.dart';

/// 칸 사진에 입히는 색 필터. 미리보기와 합성이 같은 5x4 색행렬을 쓴다.
/// 행렬은 Flutter [ColorFilter.matrix] 규칙(행 우선, 다섯째 열은 0..255 오프셋)이다.
enum PhotoFilter {
  original('원본', null),
  mono('흑백', [
    0.299, 0.587, 0.114, 0, 0, //
    0.299, 0.587, 0.114, 0, 0, //
    0.299, 0.587, 0.114, 0, 0, //
    0, 0, 0, 1, 0,
  ]),
  // 촛불: 붉은·노란 빛을 올리고 푸른 빛을 덜어 낸다.
  candle('촛불', [
    1.10, 0.06, 0.00, 0, 10, //
    0.02, 1.00, 0.02, 0, 2, //
    0.00, 0.02, 0.82, 0, -8, //
    0, 0, 0, 1, 0,
  ]),
  // 겨울: 붉은 빛을 낮추고 푸른 빛을 올려 눈 오는 밤처럼 차게.
  winter('겨울', [
    0.86, 0.04, 0.04, 0, -6, //
    0.02, 0.98, 0.06, 0, 2, //
    0.04, 0.08, 1.12, 0, 14, //
    0, 0, 0, 1, 0,
  ]);

  const PhotoFilter(this.label, this.matrix);

  final String label;
  final List<double>? matrix;

  ColorFilter? get colorFilter {
    final m = matrix;
    return m == null ? null : ColorFilter.matrix(m);
  }

  /// 0..255 RGB 한 점에 행렬을 적용한 값(테스트와 색 견본용).
  List<int> apply(List<int> rgb) {
    final m = matrix;
    if (m == null) return List.of(rgb);
    return [
      for (var row = 0; row < 3; row++)
        (m[row * 5] * rgb[0] +
                m[row * 5 + 1] * rgb[1] +
                m[row * 5 + 2] * rgb[2] +
                m[row * 5 + 3] * 255 +
                m[row * 5 + 4])
            .round()
            .clamp(0, 255),
    ];
  }

  /// SVG `feColorMatrix type="matrix"`의 values. SVG는 오프셋을 0..1로 받는다.
  /// 웹 카메라 미리보기(video 요소)에 같은 색을 입힐 때 쓴다.
  String get svgMatrixValues {
    final m = matrix ??
        const [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
    return [
      for (var i = 0; i < 20; i++) i % 5 == 4 ? m[i] / 255 : m[i].toDouble(),
    ].map((v) => v.toStringAsFixed(6)).join(' ');
  }
}
