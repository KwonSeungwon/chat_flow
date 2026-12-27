import 'dart:math' as math;

import 'package:flutter/painting.dart';

// 새해 그림 조각(숫자·반짝이·불꽃·복주머니·해·구름). 배경지 패턴과 스티커가 같이 쓴다.
// 모두 캔버스로 직접 그린다(글꼴·이미지 없음).

/// 숫자 한 글자의 폭(높이 1 기준)과 글자 사이 간격.
const double digitWidth = 0.62;
const double digitGap = 0.26;

/// 숫자 [ch]의 획을 높이 1, 폭 [digitWidth] 상자 좌표로 돌려준다. 모르는 글자는 null.
Path? digitPath(String ch) {
  const w = digitWidth;
  switch (ch) {
    case '0':
      return Path()
        ..addRRect(RRect.fromRectAndRadius(
            const Rect.fromLTWH(0, 0, w, 1), const Radius.circular(w / 2)));
    case '1':
      return Path()
        ..moveTo(0.14, 0.2)
        ..lineTo(0.36, 0)
        ..lineTo(0.36, 1);
    case '2':
      return Path()
        ..moveTo(0.02, 0.27)
        ..cubicTo(0.02, 0.03, w - 0.02, -0.02, w - 0.02, 0.26)
        ..cubicTo(w - 0.02, 0.46, 0.3, 0.62, 0.02, 1)
        ..lineTo(w, 1);
    case '6':
      return Path()
        ..moveTo(w - 0.06, 0.06)
        ..cubicTo(0.28, 0.06, 0.02, 0.3, 0.02, 0.68)
        ..addOval(const Rect.fromLTWH(0.02, 0.38, w - 0.02, 0.62));
    case '7':
      return Path()
        ..moveTo(0, 0)
        ..lineTo(w, 0)
        ..lineTo(0.2, 1);
  }
  return null;
}

/// [text]를 왼쪽 위 [topLeft]에서 높이 [height]로 그린 폭.
double digitsWidth(String text, double height) => text.isEmpty
    ? 0
    : (text.length * (digitWidth + digitGap) - digitGap) * height;

/// 숫자 [text]를 획으로 그린다. [stroke]는 선 굵기(높이 대비)를 [height]에 맞춰 쓴다.
void paintDigits(
    Canvas canvas, String text, Offset topLeft, double height, Color color,
    {double stroke = 0.15}) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;
  canvas.save();
  canvas.translate(topLeft.dx, topLeft.dy);
  canvas.scale(height);
  var x = 0.0;
  for (final ch in text.split('')) {
    final p = digitPath(ch);
    if (p != null) canvas.drawPath(p.shift(Offset(x, 0)), paint);
    x += digitWidth + digitGap;
  }
  canvas.restore();
}

/// 네 갈래 반짝이(가운데로 오목하게 모이는 별). [r]은 끝까지의 반지름.
Path sparklePath(Offset c, double r) {
  final k = r * 0.18;
  return Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
    ..close();
}

/// 불꽃 한 송이: 가운데서 퍼지는 [rays]개의 빛줄기와 끝의 불똥.
void paintBurst(Canvas canvas, Offset c, double r, Color color,
    {int rays = 14, double turn = 0, double width = 0.045}) {
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, r * width)
    ..strokeCap = StrokeCap.round
    ..color = color;
  final dot = Paint()..color = color;
  final path = Path();
  for (var i = 0; i < rays; i++) {
    final a = (i + turn) / rays * math.pi * 2;
    final d = Offset(math.cos(a), math.sin(a));
    final inner = i.isEven ? 0.28 : 0.42;
    path
      ..moveTo(c.dx + d.dx * r * inner, c.dy + d.dy * r * inner)
      ..lineTo(c.dx + d.dx * r * 0.82, c.dy + d.dy * r * 0.82);
    canvas.drawCircle(c + d * r, r * (i.isEven ? 0.06 : 0.04), dot);
  }
  canvas.drawPath(path, line);
  canvas.drawCircle(c, r * 0.07, dot);
}

/// 복주머니(폭 1, 높이 1.1 상자 좌표). [body] 주머니, [trim] 끈·매듭·동전 무늬.
void paintPouch(Canvas canvas, Color body, Color trim, {Color? edge}) {
  // 오므린 주둥이 위 주름.
  final frill = Path()
    ..moveTo(0.32, 0.3)
    ..quadraticBezierTo(0.2, 0.12, 0.34, 0.08)
    ..quadraticBezierTo(0.42, 0.06, 0.5, 0.16)
    ..quadraticBezierTo(0.58, 0.06, 0.66, 0.08)
    ..quadraticBezierTo(0.8, 0.12, 0.68, 0.3)
    ..close();
  final bag = Path()
    ..moveTo(0.34, 0.3)
    ..cubicTo(0.08, 0.42, 0.0, 0.66, 0.06, 0.86)
    ..cubicTo(0.12, 1.06, 0.88, 1.06, 0.94, 0.86)
    ..cubicTo(1.0, 0.66, 0.92, 0.42, 0.66, 0.3)
    ..close();
  final fill = Paint()..color = body;
  canvas.drawPath(frill, fill);
  canvas.drawPath(bag, fill);
  if (edge != null) {
    final e = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.035
      ..strokeJoin = StrokeJoin.round
      ..color = edge;
    canvas.drawPath(frill, e);
    canvas.drawPath(bag, e);
  }
  final t = Paint()..color = trim;
  // 주둥이를 묶은 끈.
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.28, 0.27, 0.44, 0.08),
          const Radius.circular(0.04)),
      t);
  // 매듭 고리 두 개와 늘어진 술.
  final cord = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.035
    ..strokeCap = StrokeCap.round
    ..color = trim;
  canvas.drawOval(const Rect.fromLTWH(0.3, 0.34, 0.16, 0.12), cord);
  canvas.drawOval(const Rect.fromLTWH(0.54, 0.34, 0.16, 0.12), cord);
  canvas.drawLine(const Offset(0.47, 0.38), const Offset(0.42, 0.56), cord);
  canvas.drawLine(const Offset(0.53, 0.38), const Offset(0.58, 0.56), cord);
  // 가운데 엽전 무늬(동그라미 안 네모 구멍).
  canvas.drawCircle(const Offset(0.5, 0.74), 0.15, t);
  canvas.drawRect(
      Rect.fromCenter(
          center: const Offset(0.5, 0.74), width: 0.09, height: 0.09),
      fill);
}

/// 물결 위로 떠오르는 해(폭 1, 높이 0.7 상자 좌표). 수평선은 y 0.5.
void paintRisingSun(Canvas canvas, Color sun, Color wave) {
  const c = Offset(0.5, 0.5);
  canvas.save();
  canvas.clipRect(const Rect.fromLTWH(-0.2, -0.2, 1.4, 0.7));
  canvas.drawCircle(c, 0.26, Paint()..color = sun);
  canvas.restore();
  final ray = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.04
    ..strokeCap = StrokeCap.round
    ..color = sun;
  for (var i = 0; i < 7; i++) {
    final a = math.pi + (i + 0.5) / 7 * math.pi;
    final d = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(c + d * 0.33, c + d * 0.44, ray);
  }
  final w = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.045
    ..strokeCap = StrokeCap.round
    ..color = wave;
  for (final (y, inset) in const [(0.55, 0.0), (0.63, 0.1), (0.7, 0.22)]) {
    final p = Path()..moveTo(inset, y);
    const n = 4;
    final span = 1 - inset * 2;
    for (var i = 0; i < n; i++) {
      final x0 = inset + span * i / n;
      p.quadraticBezierTo(
          x0 + span / n / 2, y + (i.isEven ? -0.035 : 0.035), x0 + span / n, y);
    }
    canvas.drawPath(p, w);
  }
}

/// 끝이 동그랗게 말린 구름 한 덩이(폭 1, 높이 0.5 상자 좌표). [fill]로 칠하고 [line]으로 그린다.
void paintCloud(Canvas canvas, Color fill, Color line, {double stroke = 0.03}) {
  final body = Path()
    ..moveTo(0.06, 0.4)
    ..cubicTo(0.0, 0.26, 0.14, 0.14, 0.26, 0.22)
    ..cubicTo(0.3, 0.04, 0.58, 0.0, 0.64, 0.18)
    ..cubicTo(0.76, 0.08, 0.98, 0.16, 0.92, 0.34)
    ..cubicTo(0.98, 0.42, 0.9, 0.46, 0.84, 0.44)
    ..lineTo(0.12, 0.44)
    ..cubicTo(0.08, 0.44, 0.06, 0.42, 0.06, 0.4)
    ..close();
  canvas.drawPath(body, Paint()..color = fill);
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = line;
  canvas.drawPath(body, pen);
  // 덩이마다 안쪽으로 말린 소용돌이.
  for (final (c, r, start) in const [
    (Offset(0.25, 0.3), 0.07, 0.0),
    (Offset(0.47, 0.22), 0.09, 0.6),
    (Offset(0.76, 0.3), 0.07, 1.2),
  ]) {
    final spiral = Path();
    for (var i = 0; i <= 24; i++) {
      final t = i / 24;
      final a = start + t * math.pi * 1.6;
      final rr = r * (1 - t * 0.65);
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? spiral.moveTo(p.dx, p.dy) : spiral.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(spiral, pen);
  }
  // 길게 흘러가는 꼬리.
  canvas.drawPath(
      Path()
        ..moveTo(0.84, 0.44)
        ..quadraticBezierTo(1.02, 0.46, 1.06, 0.36),
      pen);
}
