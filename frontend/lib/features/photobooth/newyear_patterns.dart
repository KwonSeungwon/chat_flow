import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'illustrated_patterns.dart' show paintTiled;
import 'knit_patterns.dart';
import 'newyear_art.dart';

// 새해 배경지 6종(불꽃놀이·해돋이·복주머니·구름 물결·골드 컨페티·2027).
// 타일 하나를 녹화해 줄마다 반 칸 엇갈려 깐다. 타일 그림은 모두 타일 사각형 안에 있다.

const _white = Color(0xFFFFFFFF);

Color _tint(Color c, double t) => Color.lerp(c, _white, t)!;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 바탕과 잘 구분되지 않으면(대비 1.6 미만) 무늬색으로 바꾼다.
Color _visible(Color c, BoothPalette p) =>
    _contrast(c, p.base) >= 1.6 ? c : p.motif;

void paintNewYearPattern(Canvas canvas, Rect area, BoothPattern pattern,
    BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  switch (pattern) {
    case BoothPattern.fireworks:
      paintTiled(canvas, area, const Size(240, 240), unit,
          (c) => _fireworksTile(c, p));
    case BoothPattern.sunrise:
      paintTiled(
          canvas, area, const Size(320, 250), unit, (c) => _sunriseTile(c, p));
    case BoothPattern.pouch:
      paintTiled(
          canvas, area, const Size(220, 230), unit, (c) => _pouchTile(c, p));
    case BoothPattern.cloud:
      paintTiled(
          canvas, area, const Size(360, 220), unit, (c) => _cloudTile(c, p));
    case BoothPattern.confetti:
      paintTiled(
          canvas, area, const Size(200, 200), unit, (c) => _confettiTile(c, p));
    case BoothPattern.year:
      paintTiled(
          canvas, area, const Size(260, 170), unit, (c) => _yearTile(c, p));
    default:
      throw ArgumentError.value(pattern, 'pattern', '새해 패턴이 아니에요');
  }
}

void _fireworksTile(Canvas canvas, BoothPalette p) {
  final accent = _visible(p.accent, p);
  paintBurst(canvas, const Offset(76, 76), 56, p.motif, width: 0.09);
  paintBurst(canvas, const Offset(180, 156), 40, accent,
      rays: 12, turn: 0.5, width: 0.1);
  paintBurst(canvas, const Offset(66, 192), 28, p.motif,
      rays: 10, turn: 0.25, width: 0.11);
  // 불꽃이 올라간 자리(옅은 점선).
  final trail = Paint()..color = p.motif.withValues(alpha: 0.5);
  for (var i = 0; i < 3; i++) {
    canvas.drawCircle(Offset(182 + i * 2.0, 204 + i * 11.0), 2.6, trail);
  }
  final spark = Paint()..color = p.motif;
  canvas.drawPath(sparklePath(const Offset(186, 44), 12), spark);
  canvas.drawPath(
      sparklePath(const Offset(130, 222), 8), Paint()..color = accent);
  canvas.drawCircle(const Offset(146, 18), 3.2, spark);
  canvas.drawCircle(const Offset(222, 96), 3, spark);
  canvas.drawCircle(const Offset(18, 130), 2.6, spark);
}

void _sunriseTile(Canvas canvas, BoothPalette p) {
  final sun = _visible(p.accent, p);
  canvas.save();
  canvas.translate(64, 56);
  canvas.scale(200);
  paintRisingSun(canvas, sun, p.motif);
  canvas.restore();
  final cloudFill = Color.lerp(p.base, p.motif, 0.14)!;
  canvas.save();
  canvas.translate(12, 14);
  canvas.scale(92);
  paintCloud(canvas, cloudFill, p.motif, stroke: 0.04);
  canvas.restore();
  canvas.save();
  canvas.translate(222, 168);
  canvas.scale(84);
  paintCloud(canvas, cloudFill, p.motif, stroke: 0.04);
  canvas.restore();
  final spark = Paint()..color = p.motif;
  canvas.drawPath(sparklePath(const Offset(292, 40), 9), spark);
  canvas.drawCircle(const Offset(36, 222), 3, spark);
}

void _pouchTile(Canvas canvas, BoothPalette p) {
  final weak = _contrast(p.accent, p.base) < 1.6;
  canvas.save();
  canvas.translate(56, 34);
  canvas.scale(104);
  paintPouch(canvas, p.accent, p.motif, edge: weak ? p.motif : null);
  canvas.restore();
  final spark = Paint()..color = p.motif;
  canvas.drawPath(sparklePath(const Offset(186, 44), 10), spark);
  canvas.drawPath(sparklePath(const Offset(28, 176), 7), spark);
  canvas.drawCircle(const Offset(190, 196), 3.2, spark);
  canvas.drawCircle(const Offset(22, 30), 2.6, spark);
}

void _cloudTile(Canvas canvas, BoothPalette p) {
  final fill = Color.lerp(p.base, p.motif, 0.12)!;
  canvas.save();
  canvas.translate(18, 26);
  canvas.scale(200);
  paintCloud(canvas, fill, p.motif);
  canvas.restore();
  canvas.save();
  canvas.translate(206, 128);
  canvas.scale(134);
  paintCloud(canvas, fill, p.motif, stroke: 0.036);
  canvas.restore();
  // 구름 사이 잔물결.
  final wave = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..strokeCap = StrokeCap.round
    ..color = _visible(p.accent, p);
  for (final (x, y) in const [(30.0, 170.0), (250.0, 54.0)]) {
    final path = Path()..moveTo(x, y);
    for (var i = 0; i < 3; i++) {
      path.quadraticBezierTo(
          x + i * 26 + 13, y + (i.isEven ? -9 : 9), x + (i + 1) * 26, y);
    }
    canvas.drawPath(path, wave);
  }
}

void _confettiTile(Canvas canvas, BoothPalette p) {
  final rnd = math.Random(2027);
  final accent = _visible(p.accent, p);
  final colors = [p.motif, p.motif, accent, _tint(p.motif, 0.35), p.motif];
  // 6x6 칸마다 하나씩 흔들어 놓는다(뭉치지 않고 고르게 흩어지게).
  for (var i = 0; i < 36; i++) {
    final c = Offset(12 + (i % 6 + rnd.nextDouble()) * 29.3,
        12 + (i ~/ 6 + rnd.nextDouble()) * 29.3);
    final a = rnd.nextDouble() * math.pi;
    final paint = Paint()..color = colors[i % colors.length];
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(a);
    switch (i % 4) {
      case 0:
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset.zero, width: 9, height: 24),
                const Radius.circular(1.5)),
            paint);
      case 1:
        canvas.drawCircle(Offset.zero, 6, paint);
      case 2:
        canvas.drawPath(
            Path()
              ..moveTo(-12, 0)
              ..quadraticBezierTo(-6, -8, 0, 0)
              ..quadraticBezierTo(6, 8, 12, 0),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4.6
              ..strokeCap = StrokeCap.round
              ..color = paint.color);
      default:
        canvas.drawPath(sparklePath(Offset.zero, 11), paint);
    }
    canvas.restore();
  }
}

void _yearTile(Canvas canvas, BoothPalette p) {
  // 작은 견본 타일에서도 네 자리가 다 보이게 타일을 좁게 잡는다.
  const h = 56.0;
  final w = digitsWidth('2027', h);
  paintDigits(canvas, '2027', Offset((260 - w) / 2, 46), h, p.motif);
  final accent = Paint()..color = _visible(p.accent, p);
  canvas.drawPath(sparklePath(const Offset(22, 40), 10), accent);
  canvas.drawPath(sparklePath(const Offset(238, 132), 9), accent);
  final dot = Paint()..color = p.motif;
  canvas.drawCircle(const Offset(30, 142), 3.2, dot);
  canvas.drawCircle(const Offset(236, 28), 2.8, dot);
  canvas.drawCircle(const Offset(130, 152), 2.4, dot);
}
