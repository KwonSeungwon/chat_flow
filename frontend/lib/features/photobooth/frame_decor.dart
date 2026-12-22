import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'frame_themes.dart';
import 'strip_composer.dart';

// 프레임 장식. 모두 1200x3600 좌표계에서 직접 그린다(이미지 에셋 없음).
// 흩뿌리는 위치는 고정 시드라 미리보기와 저장본이 같다.

const _hollyLeaf = Color(0xFF1F6B3A);
const _hollyRib = Color(0xFF3C9A5F);
const _berry = Color(0xFFE3303A);
const _berryEdge = Color(0xFF7A1018);

/// 칸 뒤에 깔리는 장식(칸이 덮는다).
void paintBackdrop(Canvas canvas, XmasFrame frame) {
  switch (frame) {
    case XmasFrame.snowNight:
      final rnd = math.Random(11);
      for (var i = 0; i < 170; i++) {
        canvas.drawCircle(
          Offset(rnd.nextDouble() * StripLayout.width,
              rnd.nextDouble() * StripLayout.height),
          2 + rnd.nextDouble() * 4,
          Paint()
            ..color =
                Color.fromRGBO(255, 255, 255, 0.25 + rnd.nextDouble() * 0.5),
        );
      }
      for (var i = 0; i < 46; i++) {
        snowflake(
          canvas,
          Offset(rnd.nextDouble() * StripLayout.width,
              rnd.nextDouble() * StripLayout.height),
          12 + rnd.nextDouble() * 26,
          Color.fromRGBO(255, 255, 255, 0.35 + rnd.nextDouble() * 0.5),
          rnd.nextDouble(),
        );
      }
    case XmasFrame.santaRed:
      final rnd = math.Random(7);
      for (var i = 0; i < 140; i++) {
        canvas.drawCircle(
          Offset(rnd.nextDouble() * StripLayout.width,
              rnd.nextDouble() * StripLayout.height),
          6 + rnd.nextDouble() * 10,
          Paint()..color = const Color(0x1FFFFFFF),
        );
      }
    case XmasFrame.snowWhite:
      final rnd = math.Random(5);
      for (var i = 0; i < 52; i++) {
        snowflake(
          canvas,
          Offset(rnd.nextDouble() * StripLayout.width,
              rnd.nextDouble() * StripLayout.height),
          10 + rnd.nextDouble() * 22,
          Color.fromRGBO(150, 182, 226, 0.35 + rnd.nextDouble() * 0.4),
          rnd.nextDouble(),
        );
      }
    case XmasFrame.snowman:
      snowmanBackdrop(canvas);
    case XmasFrame.heart:
      heartBackdrop(canvas);
    case XmasFrame.mongle:
      mongleBackdrop(canvas);
    case XmasFrame.crayon:
      crayonBackdrop(canvas);
  }
}

/// 칸 위에 얹는 장식.
void paintForeground(Canvas canvas, XmasFrame frame) {
  final first = StripLayout.cells.first;
  final last = StripLayout.cells.last;
  switch (frame) {
    case XmasFrame.snowNight:
      _stringLights(canvas);
    case XmasFrame.santaRed:
      _furTrim(canvas);
      holly(canvas, Offset(first.left + 12, first.top + 12), 0.95, 0.55);
      holly(canvas, Offset(last.right - 12, last.bottom - 12), 0.95, -0.5);
    case XmasFrame.snowWhite:
      _ornaments(canvas);
      holly(canvas, Offset(last.right - 12, last.bottom - 12), 0.9, -0.5);
    case XmasFrame.snowman:
      snowmanForeground(canvas);
    case XmasFrame.heart:
      heartForeground(canvas);
    case XmasFrame.mongle:
      mongleForeground(canvas);
    case XmasFrame.crayon:
      crayonForeground(canvas);
  }
}

/// "Merry Christmas" 양옆의 작은 장식. 눈사람·몽글 친구들·크레용 낙서는 문구 띠
/// 양 끝에 캐릭터·그림이 서 있어서 따로 두지 않는다(긴 문구와 겹치지 않게).
void paintCaptionAccents(Canvas canvas, XmasFrame frame, Rect title) {
  final y = title.center.dy + 4;
  final left = Offset(title.left - 86, y);
  final right = Offset(title.right + 86, y);
  switch (frame) {
    case XmasFrame.snowNight:
      snowflake(canvas, left, 34, frame.ink, 0);
      snowflake(canvas, right, 34, frame.ink, 0);
    case XmasFrame.santaRed:
    case XmasFrame.snowWhite:
      holly(canvas, left, 0.62, 0);
      holly(canvas, right, 0.62, 0);
    case XmasFrame.heart:
      heartCaptionAccent(canvas, left);
      heartCaptionAccent(canvas, right);
    case XmasFrame.snowman:
    case XmasFrame.mongle:
    case XmasFrame.crayon:
      break;
  }
}

/// 여섯 갈래 눈송이. [r]은 반지름, [turn]은 0..1 회전.
void snowflake(Canvas canvas, Offset c, double r, Color color, double turn) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = math.max(1.5, r * 0.13)
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  for (var k = 0; k < 6; k++) {
    final a = (k / 6 + turn / 6) * math.pi * 2;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(c, c + dir * r, paint);
    final b = c + dir * (r * 0.58);
    for (final s in const [-1, 1]) {
      final ba = a + s * math.pi / 4;
      canvas.drawLine(
          b, b + Offset(math.cos(ba), math.sin(ba)) * (r * 0.32), paint);
    }
  }
}

/// 호랑가시나무 잎 두 장과 열매 세 알. [scale] 1이면 잎 길이 약 96.
void holly(Canvas canvas, Offset c, double scale, double rotation) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rotation);
  canvas.scale(scale);
  _leaf(canvas, math.pi + 0.5);
  _leaf(canvas, -0.5);
  for (final o in const [Offset(-11, 4), Offset(11, 4), Offset(0, -9)]) {
    canvas.drawCircle(o, 13, Paint()..color = _berryEdge);
    canvas.drawCircle(o, 11, Paint()..color = _berry);
    canvas.drawCircle(o + const Offset(-4, -4), 3.5,
        Paint()..color = const Color(0xCCFFFFFF));
  }
  canvas.restore();
}

void _leaf(Canvas canvas, double angle) {
  const l = 96.0;
  const w = 44.0;
  // 위쪽 가장자리의 가시 점(밑동 → 끝). 아래쪽은 뒤집어서 되돌아온다.
  const edge = [
    Offset(0.12, -0.30),
    Offset(0.24, -0.52),
    Offset(0.36, -0.32),
    Offset(0.50, -0.54),
    Offset(0.62, -0.32),
    Offset(0.76, -0.46),
    Offset(0.88, -0.22),
  ];
  final path = Path()..moveTo(0, 0);
  for (final p in edge) {
    path.lineTo(p.dx * l, p.dy * w);
  }
  path.lineTo(l, 0);
  for (final p in edge.reversed) {
    path.lineTo(p.dx * l, -p.dy * w);
  }
  path.close();
  canvas.save();
  canvas.rotate(angle);
  canvas.translate(10, 0);
  canvas.drawPath(path, Paint()..color = _hollyLeaf);
  canvas.drawLine(
      const Offset(4, 0),
      const Offset(l * 0.86, 0),
      Paint()
        ..color = _hollyRib
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round);
  canvas.restore();
}

/// 위쪽에 늘어진 전구 줄 두 굽이.
void _stringLights(Canvas canvas) {
  const colors = [
    Color(0xFFFFD36B),
    Color(0xFFFF6B6B),
    Color(0xFF7BE0A0),
    Color(0xFF7FB4FF),
  ];
  final swags = [
    (const Offset(-20, 24), const Offset(300, 118), const Offset(600, 24)),
    (const Offset(600, 24), const Offset(900, 118), const Offset(1220, 24)),
  ];
  final wire = Paint()
    ..color = const Color(0xFF0D1628)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;
  var n = 0;
  for (final (a, ctrl, b) in swags) {
    canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy),
        wire);
    for (var i = 1; i <= 6; i++) {
      final t = i / 7;
      final p = _quad(a, ctrl, b, t);
      final tangent = _quadTangent(a, ctrl, b, t);
      final angle = math.atan2(tangent.dy, tangent.dx);
      final color = colors[n++ % colors.length];
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(angle);
      canvas.drawCircle(
          const Offset(0, 34),
          30,
          Paint()
            ..color = color.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(-8, 0, 16, 14), const Radius.circular(3)),
          Paint()..color = const Color(0xFF39404F));
      canvas.drawOval(
          const Rect.fromLTWH(-12, 11, 24, 40), Paint()..color = color);
      canvas.drawOval(const Rect.fromLTWH(-6, 17, 6, 14),
          Paint()..color = const Color(0x99FFFFFF));
      canvas.restore();
    }
  }
}

Offset _quad(Offset a, Offset c, Offset b, double t) =>
    a * ((1 - t) * (1 - t)) + c * (2 * (1 - t) * t) + b * (t * t);

Offset _quadTangent(Offset a, Offset c, Offset b, double t) =>
    (c - a) * (2 * (1 - t)) + (b - c) * (2 * t);

/// 산타 모자 끝단 같은 흰 털 띠.
void _furTrim(Canvas canvas) {
  final fur = Paint()..color = const Color(0xFFFFFBF6);
  canvas.drawRect(const Rect.fromLTWH(0, 0, StripLayout.width, 58), fur);
  for (var x = 0.0; x <= StripLayout.width + 30; x += 54) {
    canvas.drawCircle(Offset(x, 60), 31, fur);
  }
  final shade = Paint()..color = const Color(0x14000000);
  for (var x = 27.0; x <= StripLayout.width; x += 54) {
    canvas.drawCircle(Offset(x, 70), 6, shade);
  }
}

/// 위에서 늘어뜨린 장식볼.
void _ornaments(Canvas canvas) {
  const balls = [
    (95.0, 34.0, 26.0, Color(0xFFD83A3A)),
    (255.0, 58.0, 30.0, Color(0xFF2F7D55)),
    (430.0, 28.0, 24.0, Color(0xFFE0A93A)),
    (600.0, 50.0, 32.0, Color(0xFFD83A3A)),
    (770.0, 30.0, 25.0, Color(0xFF2F7D55)),
    (940.0, 56.0, 29.0, Color(0xFFE0A93A)),
    (1105.0, 32.0, 26.0, Color(0xFFD83A3A)),
  ];
  final string = Paint()
    ..color = const Color(0xFFB3BFD3)
    ..strokeWidth = 2.5;
  for (final (x, y, r, color) in balls) {
    canvas.drawLine(Offset(x, 0), Offset(x, y - r), string);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(x, y - r - 2), width: r * 0.62, height: r * 0.4),
            const Radius.circular(3)),
        Paint()..color = const Color(0xFFC9B27A));
    final center = Offset(x, y + 4);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          center + Offset(-r * 0.35, -r * 0.4),
          r * 1.4,
          [
            Color.lerp(color, const Color(0xFFFFFFFF), 0.35)!,
            color,
            Color.lerp(color, const Color(0xFF000000), 0.3)!
          ],
          const [0, 0.55, 1],
        ),
    );
    canvas.drawOval(
        Rect.fromCenter(
            center: center + Offset(-r * 0.38, -r * 0.42),
            width: r * 0.42,
            height: r * 0.26),
        Paint()..color = const Color(0x8CFFFFFF));
  }
}
