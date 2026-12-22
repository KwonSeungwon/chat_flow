import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'frame_decor.dart';
import 'strip_composer.dart';

// v3에 더한 배경지 4종(눈사람·하트·몽글 친구들·크레용 낙서)의 장식.
// 모두 1200x3600 좌표계에서 직접 그린다(이미지 에셋 없음). 흩뿌리는 위치는 고정
// 시드라 썸네일·화면·저장본이 같다. 동물과 낙서는 특정 캐릭터를 흉내 내지 않은
// 오리지널 그림이다.

const double _w = StripLayout.width;
const double _h = StripLayout.height;

// ── 공용 그림 도구

/// 폭 1, 높이 0.9 상자 안의 하트(가운데 위쪽이 오목).
final Path _unitHeart = Path()
  ..moveTo(0.5, 0.88)
  ..cubicTo(0.18, 0.66, 0.0, 0.46, 0.0, 0.28)
  ..cubicTo(0.0, 0.10, 0.14, 0.0, 0.28, 0.0)
  ..cubicTo(0.39, 0.0, 0.47, 0.07, 0.5, 0.16)
  ..cubicTo(0.53, 0.07, 0.61, 0.0, 0.72, 0.0)
  ..cubicTo(0.86, 0.0, 1.0, 0.10, 1.0, 0.28)
  ..cubicTo(1.0, 0.46, 0.82, 0.66, 0.5, 0.88)
  ..close();

/// [c]를 가운데로 폭 [width]의 하트. [edge]가 있으면 바깥 테두리를 두른다.
void heart(Canvas canvas, Offset c, double width, Color color,
    {double rotation = 0, Color? edge, bool shine = true}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rotation);
  canvas.scale(width);
  canvas.translate(-0.5, -0.44);
  if (edge != null) {
    canvas.drawPath(
        _unitHeart,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 0.09
          ..color = edge);
  }
  canvas.drawPath(_unitHeart, Paint()..color = color);
  if (shine) {
    canvas.drawOval(const Rect.fromLTWH(0.16, 0.12, 0.2, 0.12),
        Paint()..color = const Color(0x8CFFFFFF));
  }
  canvas.restore();
}

/// 다섯 갈래 별 경로.
Path _starPath(Offset c, double r, {double inner = 0.45, double turn = 0}) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * inner;
    final a = -math.pi / 2 + turn + i * math.pi / 5;
    final q = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
    i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
  }
  return p..close();
}

void _goldStar(Canvas canvas, Offset c, double r, {double turn = 0}) {
  final path = _starPath(c, r, turn: turn);
  canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.radial(
            c.translate(-r * 0.2, -r * 0.3),
            r * 1.2,
            const [Color(0xFFFFF1B8), Color(0xFFF2C14E), Color(0xFFC98A1E)],
            const [0, 0.5, 1]));
}

/// 네 갈래 반짝이.
void _sparkle(Canvas canvas, Offset c, double r, Color color) {
  final p = Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
    ..close();
  canvas.drawPath(p, Paint()..color = color);
}

Offset _quadAt(Offset a, Offset c, Offset b, double t) =>
    a * ((1 - t) * (1 - t)) + c * (2 * (1 - t) * t) + b * (t * t);

Offset _quadDir(Offset a, Offset c, Offset b, double t) =>
    (c - a) * (2 * (1 - t)) + (b - c) * (2 * t);

Paint _outline(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round
  ..color = color;

/// 산타 모자. [brim]은 챙 가운데, [width]는 챙 폭. 끝이 [lean] 방향(+1 오른쪽)으로 휜다.
void _santaHat(Canvas canvas, Offset brim, double width,
    {double lean = 1, double rotation = 0}) {
  canvas.save();
  canvas.translate(brim.dx, brim.dy);
  canvas.rotate(rotation);
  canvas.scale(width);
  canvas.scale(lean.sign, 1);
  final body = Path()
    ..moveTo(-0.46, 0)
    ..cubicTo(-0.40, -0.50, -0.05, -0.78, 0.36, -0.70)
    ..cubicTo(0.52, -0.66, 0.58, -0.52, 0.56, -0.40)
    ..cubicTo(0.44, -0.46, 0.30, -0.36, 0.36, -0.18)
    ..lineTo(0.46, 0)
    ..close();
  canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(-0.3, -0.6),
            const Offset(0.4, 0),
            const [Color(0xFFEF5A62), Color(0xFFC8232E)]));
  canvas.drawCircle(const Offset(0.56, -0.42), 0.12,
      Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawCircle(
      const Offset(0.56, -0.42), 0.12, _outline(const Color(0xFFD9DEE8), 0.02));
  final band = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-0.54, -0.10, 1.08, 0.22),
      const Radius.circular(0.11));
  canvas.drawRRect(band, Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawRRect(band, _outline(const Color(0xFFD9DEE8), 0.02));
  canvas.restore();
}

// ── 눈사람

const _snowShade = Color(0xFFDCE8F3);
const _snowEdge = Color(0xFF9FB8D0);
const _coal = Color(0xFF262A33);
const _carrot = Color(0xFFF28C28);
const _carrotDeep = Color(0xFFC9621A);
const _twig = Color(0xFF6B4A2F);
const _knitRed = Color(0xFFD63A44);
const _knitRedDeep = Color(0xFFA82530);
const _knitGreen = Color(0xFF2F7D55);
const _knitGreenDeep = Color(0xFF1F5A3C);
const _knitCream = Color(0xFFFFF7F2);

void snowmanBackdrop(Canvas canvas) {
  final rnd = math.Random(23);
  for (var i = 0; i < 150; i++) {
    canvas.drawCircle(
      Offset(rnd.nextDouble() * _w, rnd.nextDouble() * StripLayout.captionTop),
      3 + rnd.nextDouble() * 6,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, 0.35 + rnd.nextDouble() * 0.5),
    );
  }
  // 문구 띠는 눈 쌓인 바닥. 위쪽 가장자리는 완만하게 쌓인 눈더미.
  final top = StripLayout.captionTop + 2;
  final edge = Path()
    ..moveTo(0, top + 10)
    ..cubicTo(200, top - 8, 380, top + 14, 600, top + 2)
    ..cubicTo(820, top - 10, 1000, top + 12, _w, top);
  final ground = Path.from(edge)
    ..lineTo(_w, _h)
    ..lineTo(0, _h)
    ..close();
  canvas.drawPath(
      ground,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, top), const Offset(0, _h),
            const [Color(0xFFFFFFFF), Color(0xFFF1F6FB)]));
  canvas.drawPath(edge, _outline(const Color(0xFFB5D0E8), 4));
}

void snowmanForeground(Canvas canvas) {
  final rnd = math.Random(31);
  for (final cell in StripLayout.cells) {
    _snowCap(canvas, cell, rnd);
  }
  _scarfBand(canvas);
  // 문구 양옆에 서 있는 눈사람 둘(당근 코는 문구 쪽을 본다).
  _snowman(canvas, const Offset(102, 3578), 238,
      scarf: _knitRed, scarfDeep: _knitRedDeep, faceRight: true, topHat: false);
  _snowman(canvas, const Offset(1100, 3580), 212,
      scarf: _knitGreen,
      scarfDeep: _knitGreenDeep,
      faceRight: false,
      topHat: true);
}

/// 칸 윗변에 소복이 쌓인 눈. 칸 안으로는 녹아 흐른 방울만 조금 내려온다.
void _snowCap(Canvas canvas, Rect cell, math.Random rnd) {
  final y = cell.top;
  final path = Path()..moveTo(cell.left - 12, y + 8);
  var x = cell.left - 12;
  while (x < cell.right + 12) {
    final w = math.min(60 + rnd.nextDouble() * 70, cell.right + 12 - x);
    path.quadraticBezierTo(
        x + w / 2, y - 14 - rnd.nextDouble() * 16, x + w, y + 2);
    x += w;
  }
  path.lineTo(cell.right + 12, y + 10);
  while (x > cell.left - 12) {
    final w = math.min(40 + rnd.nextDouble() * 60, x - (cell.left - 12));
    if (rnd.nextDouble() < 0.3 && w > 30) {
      final d = 16 + rnd.nextDouble() * 18;
      final m = x - w / 2;
      path
        ..lineTo(m + 9, y + 12)
        ..cubicTo(m + 9, y + d, m - 9, y + d, m - 9, y + 12)
        ..lineTo(x - w, y + 10);
    } else {
      path.quadraticBezierTo(x - w / 2, y + 18, x - w, y + 10);
    }
    x -= w;
  }
  path.close();
  canvas.drawPath(path, Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawPath(path, _outline(const Color(0xFFC3D7EA), 3));
}

/// 위쪽을 가로지르는 줄무늬 니트 목도리. 매듭과 꼬리는 오른쪽 여백에 늘어진다.
void _scarfBand(Canvas canvas) {
  const band = Rect.fromLTWH(0, 18, _w, 70);
  canvas.drawRect(band, Paint()..color = _knitRed);
  for (final y in const [32.0, 66.0]) {
    canvas.drawRect(Rect.fromLTWH(0, y, _w, 9), Paint()..color = _knitCream);
  }
  // 니트 결(작은 V자 코).
  final rib = _outline(_knitRedDeep.withValues(alpha: 0.55), 2.5);
  for (var x = 6.0; x < _w; x += 16) {
    for (final y in const [20.0, 46.0, 76.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, y)
            ..lineTo(x + 5, y + 7)
            ..lineTo(x + 10, y),
          rib);
    }
  }
  canvas.drawLine(const Offset(0, 88), const Offset(_w, 88),
      _outline(const Color(0x33000000), 3));
  // 꼬리 두 갈래.
  for (final (from, to, wd) in const [
    (Offset(1138, 70), Offset(1126, 470), 40.0),
    (Offset(1168, 70), Offset(1182, 390), 36.0),
  ]) {
    final dir = (to - from) / (to - from).distance;
    final n = Offset(-dir.dy, dir.dx) * (wd / 2);
    final tail = Path()
      ..moveTo(from.dx + n.dx, from.dy + n.dy)
      ..lineTo(to.dx + n.dx, to.dy + n.dy)
      ..lineTo(to.dx - n.dx, to.dy - n.dy)
      ..lineTo(from.dx - n.dx, from.dy - n.dy)
      ..close();
    canvas.drawPath(tail, Paint()..color = _knitRed);
    for (final t in const [0.62, 0.74]) {
      final c = Offset.lerp(from, to, t)!;
      canvas.drawLine(
          c + n, c - n, _outline(_knitCream, 9)..strokeCap = StrokeCap.butt);
    }
    canvas.drawPath(tail, _outline(_knitRedDeep, 2.5));
    // 술
    final fringe = _outline(_knitRed, 4);
    for (var k = -2; k <= 2; k++) {
      final s = to + n * (k / 2.5);
      canvas.drawLine(s, s + dir * 22, fringe);
    }
  }
  // 매듭
  final knot = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(1153, 58), width: 64, height: 80),
      const Radius.circular(24));
  canvas.drawRRect(knot, Paint()..color = _knitRed);
  canvas.drawRRect(knot, _outline(_knitRedDeep, 3));
  canvas.drawLine(const Offset(1140, 30), const Offset(1146, 86),
      _outline(_knitRedDeep.withValues(alpha: 0.6), 3));
}

/// 눈사람. [base]는 바닥에 닿는 점, [h]는 머리 꼭대기까지 높이(모자 제외).
void _snowman(Canvas canvas, Offset base, double h,
    {required Color scarf,
    required Color scarfDeep,
    required bool faceRight,
    required bool topHat}) {
  final r1 = h * 0.24, r2 = h * 0.18, r3 = h * 0.145;
  final c1 = base - Offset(0, r1);
  final c2 = c1 - Offset(0, r1 + r2 * 0.72);
  final c3 = c2 - Offset(0, r2 + r3 * 0.78);
  final side = faceRight ? 1.0 : -1.0;

  canvas.drawOval(
      Rect.fromCenter(
          center: base.translate(0, -2), width: r1 * 2.3, height: 18),
      Paint()..color = const Color(0x22305A80));

  // 팔: 바깥쪽 팔은 들어 흔들고, 문구 쪽 팔은 짧게.
  final arm = _outline(_twig, h * 0.03);
  final twig = _outline(_twig, h * 0.022);
  final outer = c2 + Offset(-side * r2 * 0.85, -r2 * 0.1);
  final outerEnd = outer + Offset(-side * h * 0.2, -h * 0.16);
  canvas.drawLine(outer, outerEnd, arm);
  canvas.drawLine(
      Offset.lerp(outer, outerEnd, 0.7)!,
      Offset.lerp(outer, outerEnd, 0.7)! + Offset(-side * h * 0.07, h * 0.01),
      twig);
  canvas.drawLine(
      outerEnd, outerEnd + Offset(-side * h * 0.01, -h * 0.06), twig);
  final inner = c2 + Offset(side * r2 * 0.85, 0);
  final innerEnd = inner + Offset(side * h * 0.1, h * 0.05);
  canvas.drawLine(inner, innerEnd, arm);
  canvas.drawLine(
      innerEnd, innerEnd + Offset(side * h * 0.03, -h * 0.04), twig);

  for (final (c, r) in [(c1, r1), (c2, r2), (c3, r3)]) {
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
              c + Offset(-r * 0.35, -r * 0.4),
              r * 1.5,
              const [Color(0xFFFFFFFF), Color(0xFFF7FAFD), _snowShade],
              const [0, 0.55, 1]));
    canvas.drawCircle(c, r, _outline(_snowEdge, 3));
  }

  // 단추
  for (final dy in [-0.35, 0.05, 0.45]) {
    canvas.drawCircle(c2 + Offset(side * r2 * 0.12, r2 * dy), h * 0.02,
        Paint()..color = _coal);
  }
  // 얼굴
  final eye = Paint()..color = _coal;
  for (final dx in [-0.36, 0.30]) {
    final e = c3 + Offset(side * r3 * dx + side * r3 * 0.12, -r3 * 0.22);
    canvas.drawCircle(e, h * 0.022, eye);
    canvas.drawCircle(e.translate(-h * 0.007, -h * 0.008), h * 0.007,
        Paint()..color = const Color(0xFFFFFFFF));
  }
  canvas.drawCircle(c3 + Offset(side * r3 * 0.62, r3 * 0.2), h * 0.03,
      Paint()..color = const Color(0x55F28CA0));
  canvas.drawCircle(c3 + Offset(-side * r3 * 0.35, r3 * 0.22), h * 0.028,
      Paint()..color = const Color(0x55F28CA0));
  for (var i = 0; i < 5; i++) {
    final a = math.pi * (0.25 + i * 0.125);
    canvas.drawCircle(
        c3 +
            Offset(side * r3 * 0.12 + math.cos(a) * r3 * 0.48,
                r3 * 0.05 + math.sin(a) * r3 * 0.42),
        h * 0.011,
        eye);
  }
  final noseRoot = c3 + Offset(side * r3 * 0.2, r3 * 0.02);
  final nose = Path()
    ..moveTo(noseRoot.dx, noseRoot.dy - h * 0.024)
    ..lineTo(noseRoot.dx + side * h * 0.15, noseRoot.dy + h * 0.012)
    ..lineTo(noseRoot.dx, noseRoot.dy + h * 0.026)
    ..close();
  canvas.drawPath(nose, Paint()..color = _carrot);
  canvas.drawPath(nose, _outline(_carrotDeep, 1.5));
  for (final t in [0.3, 0.55]) {
    final x = noseRoot.dx + side * h * 0.15 * t;
    canvas.drawLine(
        Offset(x, noseRoot.dy - h * 0.012 * (1 - t)),
        Offset(x + side * 3, noseRoot.dy + h * 0.008),
        _outline(_carrotDeep, 1.5));
  }

  // 목도리: 목둘레 띠 + 늘어진 꼬리.
  final neckY = c3.dy + r3 * 0.9;
  final neck = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: Offset(c3.dx, neckY), width: r3 * 2.25, height: h * 0.075),
      Radius.circular(h * 0.035));
  final tailTop = Offset(c3.dx - side * r3 * 0.55, neckY);
  final tail = RRect.fromRectAndRadius(
      Rect.fromLTWH(tailTop.dx - h * 0.035, tailTop.dy, h * 0.07, h * 0.2),
      Radius.circular(h * 0.02));
  canvas.save();
  canvas.translate(tailTop.dx, tailTop.dy);
  canvas.rotate(side * 0.18);
  canvas.translate(-tailTop.dx, -tailTop.dy);
  canvas.drawRRect(tail, Paint()..color = scarf);
  canvas.drawRect(
      Rect.fromLTWH(tail.left, tail.top + h * 0.12, tail.width, h * 0.025),
      Paint()..color = _knitCream);
  canvas.drawRRect(tail, _outline(scarfDeep, 2));
  canvas.restore();
  canvas.drawRRect(neck, Paint()..color = scarf);
  for (var k = -2; k <= 2; k++) {
    canvas.drawLine(
        Offset(c3.dx + k * r3 * 0.4, neck.top + 3),
        Offset(c3.dx + k * r3 * 0.4, neck.bottom - 3),
        _outline(_knitCream, h * 0.016));
  }
  canvas.drawRRect(neck, _outline(scarfDeep, 2));

  // 모자
  final crown = c3.dy - r3;
  if (topHat) {
    final brim = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(c3.dx, crown + r3 * 0.25),
            width: r3 * 2.3,
            height: h * 0.045),
        Radius.circular(h * 0.02));
    final body = Rect.fromLTRB(
        c3.dx - r3 * 0.78, crown - h * 0.2, c3.dx + r3 * 0.78, brim.top + 2);
    canvas.drawRect(body, Paint()..color = const Color(0xFF2A2D36));
    canvas.drawRect(
        Rect.fromLTRB(body.left, body.bottom - h * 0.055, body.right,
            body.bottom - h * 0.02),
        Paint()..color = _knitRed);
    canvas.drawRRect(brim, Paint()..color = const Color(0xFF2A2D36));
    holly(canvas, Offset(body.right - r3 * 0.25, body.bottom - h * 0.04),
        h * 0.0018, side * -0.3);
  } else {
    // 방울 달린 니트 비니.
    final dome = Rect.fromCenter(
        center: Offset(c3.dx, crown + r3 * 0.32),
        width: r3 * 2.0,
        height: r3 * 1.7);
    canvas.drawArc(dome, math.pi, math.pi, true, Paint()..color = _knitGreen);
    for (var k = -2; k <= 2; k++) {
      canvas.drawLine(
          Offset(c3.dx + k * r3 * 0.34, crown - r3 * 0.4),
          Offset(c3.dx + k * r3 * 0.4, crown + r3 * 0.25),
          _outline(_knitGreenDeep.withValues(alpha: 0.6), 2));
    }
    final cuff = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(c3.dx, crown + r3 * 0.32),
            width: r3 * 2.15,
            height: h * 0.06),
        Radius.circular(h * 0.03));
    canvas.drawRRect(cuff, Paint()..color = _knitCream);
    canvas.drawRRect(cuff, _outline(const Color(0xFFCFC6BE), 2));
    final pom = Offset(c3.dx, crown - r3 * 0.56);
    canvas.drawCircle(pom, h * 0.05, Paint()..color = _knitRed);
    canvas.drawCircle(pom.translate(-h * 0.015, -h * 0.015), h * 0.015,
        Paint()..color = const Color(0x66FFFFFF));
  }
}

// ── 하트

const _ribbonHi = Color(0xFFF0566F);
const _ribbonMid = Color(0xFFD3203F);
const _ribbonLow = Color(0xFFA3172F);

void heartBackdrop(Canvas canvas) {
  final rnd = math.Random(14);
  const colors = [
    Color(0xFFE23E5C),
    Color(0xBFFFFFFF),
    Color(0xFFEE7D99),
    Color(0xFFE23E5C),
    Color(0xFFFFFFFF),
  ];
  var row = 0;
  for (var y = 20.0; y < StripLayout.captionTop - 10; y += 96, row++) {
    for (var x = row.isOdd ? 52.0 : 0.0; x < _w + 40; x += 104) {
      heart(
        canvas,
        Offset(x + (rnd.nextDouble() - 0.5) * 24,
            y + (rnd.nextDouble() - 0.5) * 24),
        22 + rnd.nextDouble() * 18,
        colors[rnd.nextInt(colors.length)],
        rotation: (rnd.nextDouble() - 0.5) * 0.8,
        shine: false,
      );
    }
  }
  for (var i = 0; i < 60; i++) {
    _sparkle(
        canvas,
        Offset(rnd.nextDouble() * _w,
            rnd.nextDouble() * (StripLayout.captionTop - 20)),
        6 + rnd.nextDouble() * 8,
        const Color(0xFFF7D26A));
  }
}

void heartForeground(Canvas canvas) {
  _ribbonBandWithBow(canvas);
  final first = StripLayout.cells.first;
  final last = StripLayout.cells.last;
  // 첫 칸 왼쪽 위와 마지막 칸 오른쪽 아래에 하트 묶음.
  heart(canvas, Offset(first.left + 6, first.top + 26), 74,
      const Color(0xFFEE7D99),
      rotation: -0.35, edge: const Color(0xFFFFFFFF));
  _goldStar(canvas, Offset(first.left + 58, first.top - 4), 20, turn: 0.2);
  heart(canvas, Offset(last.right - 18, last.bottom - 26), 112,
      const Color(0xFFE23E5C),
      rotation: -0.22, edge: const Color(0xFFFFFFFF));
  heart(canvas, Offset(last.right + 30, last.bottom - 110), 62,
      const Color(0xFFFFFFFF),
      rotation: 0.35, edge: const Color(0xFFEE7D99));
  _goldStar(canvas, Offset(last.right + 40, last.bottom - 190), 22, turn: -0.2);
  holly(canvas, Offset(last.right - 100, last.bottom + 4), 0.55, -0.2);
}

/// 위쪽을 가로지르는 빨간 리본 띠와 가운데 나비 매듭.
void _ribbonBandWithBow(Canvas canvas) {
  const band = Rect.fromLTWH(0, 42, _w, 36);
  canvas.drawRect(
      band,
      Paint()
        ..shader = ui.Gradient.linear(band.topCenter, band.bottomCenter,
            const [_ribbonHi, _ribbonMid, _ribbonLow], const [0, 0.5, 1]));
  canvas.drawLine(const Offset(0, 50), const Offset(_w, 50),
      _outline(const Color(0x55FFFFFF), 3));

  const knot = Offset(600, 60);
  final fill = Paint()
    ..shader = ui.Gradient.linear(const Offset(470, 0), const Offset(730, 120),
        const [_ribbonHi, _ribbonMid, _ribbonLow], const [0, 0.5, 1]);
  // 꼬리(V자로 자른 끝)
  for (final side in const [-1.0, 1.0]) {
    final tail = Path()
      ..moveTo(knot.dx + side * 8, knot.dy + 8)
      ..lineTo(knot.dx + side * 62, knot.dy + 92)
      ..lineTo(knot.dx + side * 44, knot.dy + 82)
      ..lineTo(knot.dx + side * 34, knot.dy + 100)
      ..lineTo(knot.dx - side * 12, knot.dy + 14)
      ..close();
    canvas.drawPath(tail, Paint()..color = _ribbonLow);
  }
  // 고리
  for (final side in const [-1.0, 1.0]) {
    final loop = Path()
      ..moveTo(knot.dx, knot.dy)
      ..cubicTo(knot.dx + side * 40, knot.dy - 70, knot.dx + side * 118,
          knot.dy - 52, knot.dx + side * 104, knot.dy + 4)
      ..cubicTo(knot.dx + side * 94, knot.dy + 44, knot.dx + side * 34,
          knot.dy + 26, knot.dx, knot.dy)
      ..close();
    canvas.drawPath(loop, fill);
    canvas.drawPath(
        Path()
          ..moveTo(knot.dx + side * 14, knot.dy - 2)
          ..quadraticBezierTo(knot.dx + side * 58, knot.dy - 16,
              knot.dx + side * 84, knot.dy + 2),
        _outline(const Color(0x55000000), 4));
  }
  final k = RRect.fromRectAndRadius(
      Rect.fromCenter(center: knot, width: 34, height: 38),
      const Radius.circular(10));
  canvas.drawRRect(k, Paint()..color = _ribbonMid);
  canvas.drawOval(
      Rect.fromCenter(center: knot.translate(-5, -7), width: 14, height: 7),
      Paint()..color = const Color(0x88FFFFFF));
}

/// 하트 배경지의 문구 양옆 장식.
void heartCaptionAccent(Canvas canvas, Offset c) {
  heart(canvas, c, 58, const Color(0xFFE23E5C), edge: const Color(0xFFFFFFFF));
}

// ── 몽글 친구들

const _pastels = [
  Color(0xFFF59A9A),
  Color(0xFF9ED9BC),
  Color(0xFFF7DA8A),
  Color(0xFFA9CDF2),
];
const _faceInk = Color(0xFF3A2E39);
const _cheek = Color(0xCCF7A8B8);

void mongleBackdrop(Canvas canvas) {
  final dot = Paint()..color = const Color(0x99FFFFFF);
  var row = 0;
  for (var y = 24.0; y < _h; y += 64, row++) {
    for (var x = row.isOdd ? 36.0 : 0.0; x <= _w; x += 72) {
      canvas.drawCircle(Offset(x, y), 8, dot);
    }
  }
  final rnd = math.Random(8);
  for (var i = 0; i < 36; i++) {
    _sparkle(
        canvas,
        Offset(rnd.nextDouble() * _w,
            140 + rnd.nextDouble() * (StripLayout.captionTop - 160)),
        9 + rnd.nextDouble() * 7,
        const Color(0xFFF7DA8A));
  }
  // 문구 띠는 물방울 무늬를 걷어 글자가 잘 읽히게 한다.
  canvas.drawRect(
      Rect.fromLTRB(0, StripLayout.captionTop, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, StripLayout.captionTop),
            const Offset(0, _h), const [Color(0xFFEDE7FA), Color(0xFFF2EDFB)]));
}

void mongleForeground(Canvas canvas) {
  _bunting(canvas);
  _hamsterPeek(canvas, const Offset(1150, 1300), 46);
  _bunny(canvas, const Offset(100, 3582), 250);
  _bear(canvas, const Offset(1100, 3582), 236);
}

/// 파스텔 삼각 깃발 줄 두 굽이.
void _bunting(Canvas canvas) {
  final swags = [
    (const Offset(-20, 18), const Offset(300, 92), const Offset(600, 18)),
    (const Offset(600, 18), const Offset(900, 92), const Offset(1220, 18)),
  ];
  final string = _outline(const Color(0xFF8E7FB8), 3);
  var n = 0;
  for (final (a, c, b) in swags) {
    canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(c.dx, c.dy, b.dx, b.dy),
        string);
    for (var i = 1; i <= 7; i++) {
      final t = i / 8;
      final p = _quadAt(a, c, b, t);
      final d = _quadDir(a, c, b, t);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(math.atan2(d.dy, d.dx));
      final flag = Path()
        ..moveTo(-22, 0)
        ..lineTo(22, 0)
        ..lineTo(0, 46)
        ..close();
      canvas.drawPath(flag, Paint()..color = _pastels[n++ % _pastels.length]);
      canvas.drawPath(flag, _outline(const Color(0x33000000), 1.5));
      canvas.restore();
    }
  }
}

void _eyes(Canvas canvas, Offset l, Offset r, double s) {
  for (final e in [l, r]) {
    canvas.drawOval(Rect.fromCenter(center: e, width: s, height: s * 1.25),
        Paint()..color = _faceInk);
    canvas.drawCircle(e.translate(-s * 0.18, -s * 0.24), s * 0.2,
        Paint()..color = const Color(0xFFFFFFFF));
  }
}

/// 크림색 눈토끼. 귀가 길고 줄무늬 목도리를 둘렀다.
void _bunny(Canvas canvas, Offset base, double h) {
  const fur = Color(0xFFFFFAF5);
  const furEdge = Color(0xFFCDBFD6);
  const inner = Color(0xFFF6B8C8);
  final head = base - Offset(0, h * 0.58);
  final hr = h * 0.22;
  canvas.drawOval(
      Rect.fromCenter(
          center: base.translate(0, -2), width: h * 0.6, height: 16),
      Paint()..color = const Color(0x22403070));
  // 몸
  final body = Rect.fromCenter(
      center: base - Offset(0, h * 0.2), width: h * 0.56, height: h * 0.42);
  canvas.drawOval(body, Paint()..color = fur);
  canvas.drawOval(body, _outline(furEdge, 3.5));
  // 귀(오른쪽 귀는 살짝 접힘)
  for (final (dx, rot, len) in [(-0.1, -0.12, 0.40), (0.1, 0.32, 0.34)]) {
    canvas.save();
    canvas.translate(head.dx + h * dx, head.dy - hr * 0.7);
    canvas.rotate(rot);
    final ear = Rect.fromCenter(
        center: Offset(0, -h * len / 2), width: h * 0.13, height: h * len);
    canvas.drawOval(ear, Paint()..color = fur);
    canvas.drawOval(ear, _outline(furEdge, 3.5));
    canvas.drawOval(ear.deflate(h * 0.03), Paint()..color = inner);
    canvas.restore();
  }
  canvas.drawCircle(head, hr, Paint()..color = fur);
  canvas.drawCircle(head, hr, _outline(furEdge, 3.5));
  _eyes(canvas, head + Offset(-hr * 0.4, -hr * 0.02),
      head + Offset(hr * 0.4, -hr * 0.02), h * 0.045);
  for (final dx in [-0.62, 0.62]) {
    canvas.drawOval(
        Rect.fromCenter(
            center: head + Offset(hr * dx, hr * 0.32),
            width: h * 0.07,
            height: h * 0.04),
        Paint()..color = _cheek);
  }
  final nose = head + Offset(0, hr * 0.2);
  canvas.drawOval(
      Rect.fromCenter(center: nose, width: h * 0.04, height: h * 0.028),
      Paint()..color = const Color(0xFFE98AA0));
  final mouth = _outline(_faceInk, 2.5);
  canvas.drawLine(nose, nose.translate(0, h * 0.03), mouth);
  canvas.drawArc(
      Rect.fromCenter(
          center: nose.translate(-h * 0.02, h * 0.03),
          width: h * 0.04,
          height: h * 0.03),
      0,
      math.pi,
      false,
      mouth);
  canvas.drawArc(
      Rect.fromCenter(
          center: nose.translate(h * 0.02, h * 0.03),
          width: h * 0.04,
          height: h * 0.03),
      0,
      math.pi,
      false,
      mouth);
  // 목도리
  final scarf = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: head + Offset(0, hr * 1.05),
          width: hr * 1.9,
          height: h * 0.07),
      Radius.circular(h * 0.035));
  canvas.drawRRect(scarf, Paint()..color = const Color(0xFFE8646C));
  for (var k = -2; k <= 2; k++) {
    canvas.drawLine(
        Offset(scarf.center.dx + k * hr * 0.36, scarf.top + 3),
        Offset(scarf.center.dx + k * hr * 0.36, scarf.bottom - 3),
        _outline(const Color(0xFFFFFFFF), h * 0.014));
  }
  final tail = RRect.fromRectAndRadius(
      Rect.fromLTWH(
          scarf.center.dx + hr * 0.35, scarf.bottom - 6, h * 0.06, h * 0.14),
      Radius.circular(h * 0.02));
  canvas.drawRRect(tail, Paint()..color = const Color(0xFFE8646C));
  // 앞발
  for (final dx in [-0.12, 0.12]) {
    final paw = Rect.fromCenter(
        center: base + Offset(h * dx, -h * 0.06),
        width: h * 0.13,
        height: h * 0.08);
    canvas.drawOval(paw, Paint()..color = fur);
    canvas.drawOval(paw, _outline(furEdge, 3));
  }
  holly(canvas, head + Offset(-h * 0.16, -hr * 0.78), h * 0.0015, 0.5);
}

/// 캐러멜색 곰. 산타 모자를 썼다.
void _bear(Canvas canvas, Offset base, double h) {
  const fur = Color(0xFFC98B5A);
  const furEdge = Color(0xFF8E5B36);
  const light = Color(0xFFF3DDBF);
  final head = base - Offset(0, h * 0.56);
  final hr = h * 0.23;
  canvas.drawOval(
      Rect.fromCenter(
          center: base.translate(0, -2), width: h * 0.62, height: 16),
      Paint()..color = const Color(0x22403070));
  final body = Rect.fromCenter(
      center: base - Offset(0, h * 0.2), width: h * 0.6, height: h * 0.44);
  canvas.drawOval(body, Paint()..color = fur);
  canvas.drawOval(body, _outline(furEdge, 3.5));
  canvas.drawOval(
      Rect.fromCenter(
          center: body.center.translate(0, h * 0.03),
          width: h * 0.34,
          height: h * 0.28),
      Paint()..color = light);
  for (final dx in [-0.78, 0.78]) {
    final ear = head + Offset(hr * dx, -hr * 0.72);
    canvas.drawCircle(ear, h * 0.085, Paint()..color = fur);
    canvas.drawCircle(ear, h * 0.085, _outline(furEdge, 3.5));
    canvas.drawCircle(ear, h * 0.045, Paint()..color = light);
  }
  canvas.drawCircle(head, hr, Paint()..color = fur);
  canvas.drawCircle(head, hr, _outline(furEdge, 3.5));
  final muzzle = Rect.fromCenter(
      center: head + Offset(0, hr * 0.34), width: hr * 0.95, height: hr * 0.68);
  canvas.drawOval(muzzle, Paint()..color = light);
  _eyes(canvas, head + Offset(-hr * 0.42, -hr * 0.12),
      head + Offset(hr * 0.42, -hr * 0.12), h * 0.045);
  for (final dx in [-0.66, 0.66]) {
    canvas.drawOval(
        Rect.fromCenter(
            center: head + Offset(hr * dx, hr * 0.3),
            width: h * 0.07,
            height: h * 0.04),
        Paint()..color = _cheek);
  }
  final nose = head + Offset(0, hr * 0.2);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: nose, width: h * 0.07, height: h * 0.045),
          Radius.circular(h * 0.022)),
      Paint()..color = const Color(0xFF4A2E22));
  canvas.drawArc(
      Rect.fromCenter(
          center: nose.translate(0, h * 0.035),
          width: h * 0.07,
          height: h * 0.04),
      0.2,
      math.pi - 0.4,
      false,
      _outline(const Color(0xFF4A2E22), 2.5));
  for (final dx in [-0.13, 0.13]) {
    final paw = Rect.fromCenter(
        center: base + Offset(h * dx, -h * 0.06),
        width: h * 0.14,
        height: h * 0.09);
    canvas.drawOval(paw, Paint()..color = fur);
    canvas.drawOval(paw, _outline(furEdge, 3));
  }
  _santaHat(canvas, head + Offset(-hr * 0.05, -hr * 0.78), hr * 1.7,
      lean: -1, rotation: -0.12);
}

/// 칸 오른쪽 가장자리를 붙잡고 빼꼼 내다보는 햄스터.
void _hamsterPeek(Canvas canvas, Offset c, double r) {
  const fur = Color(0xFFF2B266);
  const cream = Color(0xFFFFF1DC);
  const edge = Color(0xFFB9783A);
  for (final dx in [-0.62, 0.55]) {
    final ear = c + Offset(r * dx, -r * 0.78);
    canvas.drawCircle(ear, r * 0.26, Paint()..color = fur);
    canvas.drawCircle(ear, r * 0.26, _outline(edge, 2.5));
    canvas.drawCircle(ear, r * 0.14, Paint()..color = const Color(0xFFF6B8C8));
  }
  final head = Rect.fromCenter(center: c, width: r * 2.1, height: r * 1.9);
  canvas.drawOval(head, Paint()..color = fur);
  canvas.save();
  canvas.clipPath(Path()..addOval(head));
  canvas.drawOval(
      Rect.fromCenter(
          center: c + Offset(0, r * 0.55), width: r * 2.0, height: r * 1.3),
      Paint()..color = cream);
  canvas.restore();
  canvas.drawOval(head, _outline(edge, 3));
  _eyes(canvas, c + Offset(-r * 0.48, -r * 0.1), c + Offset(r * 0.38, -r * 0.1),
      r * 0.2);
  for (final dx in [-0.78, 0.7]) {
    canvas.drawOval(
        Rect.fromCenter(
            center: c + Offset(r * dx, r * 0.3),
            width: r * 0.32,
            height: r * 0.2),
        Paint()..color = _cheek);
  }
  canvas.drawCircle(c + Offset(-r * 0.05, r * 0.18), r * 0.08,
      Paint()..color = const Color(0xFFE98AA0));
  // 칸 가장자리를 잡은 앞발 두 개.
  for (final dy in [0.55, 0.95]) {
    final paw = Rect.fromCenter(
        center: Offset(StripLayout.cells.first.right + 2, c.dy + r * dy),
        width: r * 0.42,
        height: r * 0.3);
    canvas.drawOval(paw, Paint()..color = cream);
    canvas.drawOval(paw, _outline(edge, 2.5));
  }
  _santaHat(canvas, c + Offset(-r * 0.05, -r * 0.72), r * 1.3,
      lean: 1, rotation: 0.18);
}

// ── 크레용 낙서

const _crRed = Color(0xFFE2383F);
const _crGreen = Color(0xFF2E9E4F);
const _crDeepGreen = Color(0xFF1C6E35);
const _crBlue = Color(0xFF2F6FD6);
const _crOrange = Color(0xFFF08A24);
const _crYellow = Color(0xFFF7C21B);
const _crBrown = Color(0xFF8B5A2B);
const _crSky = Color(0xFF7FB7E6);

/// 크레용으로 그은 선. 옅은 바탕 선 위에 짧은 조각을 진하게/옅게 겹쳐 종이 결을 낸다.
void _crayon(
    Canvas canvas, Path path, Color color, double width, math.Random rnd) {
  final base = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = color.withValues(alpha: 0.5);
  canvas.drawPath(path, base);
  canvas.drawPath(
      path.shift(
          Offset(rnd.nextDouble() * 3 - 1.5, rnd.nextDouble() * 3 - 1.5)),
      base..strokeWidth = width * 0.7);
  final grain = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt
    ..strokeWidth = width * 0.42;
  for (final m in path.computeMetrics()) {
    for (var d = 0.0; d < m.length; d += 4 + rnd.nextDouble() * 5) {
      final seg =
          m.extractPath(d, math.min(m.length, d + 3 + rnd.nextDouble() * 6));
      final off = (rnd.nextDouble() - 0.5) * width * 0.6;
      grain.color = color.withValues(alpha: 0.4 + rnd.nextDouble() * 0.55);
      canvas.drawPath(seg.shift(Offset(off, -off * 0.5)), grain);
    }
  }
}

/// [shape] 안을 크레용으로 지그재그 색칠한다(가장자리 밖으로 삐져나오지 않게 자른다).
void _crayonFill(Canvas canvas, Path shape, Color color, math.Random rnd,
    {double angle = -0.6, double gap = 10}) {
  final b = shape.getBounds();
  final reach = b.longestSide * 0.75 + 20;
  canvas.save();
  canvas.clipPath(shape);
  canvas.translate(b.center.dx, b.center.dy);
  canvas.rotate(angle);
  final p = Path()..moveTo(-reach, -reach);
  var left = true;
  for (var y = -reach; y <= reach; y += gap) {
    final j = (rnd.nextDouble() - 0.5) * gap * 0.8;
    p.lineTo(left ? reach : -reach, y + j);
    left = !left;
  }
  canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = gap * 1.15
        ..color = color.withValues(alpha: 0.5));
  canvas.restore();
}

/// 점들을 잇되 사이사이를 손떨림처럼 흔든다.
Path _wobbly(List<Offset> pts, math.Random rnd,
    {double amp = 3, double step = 36, bool close = false}) {
  final all = close ? [...pts, pts.first] : pts;
  final out = <Offset>[all.first];
  for (var i = 1; i < all.length; i++) {
    final a = all[i - 1], b = all[i];
    final len = (b - a).distance;
    final n = math.max(1, (len / step).round());
    final normal =
        len == 0 ? Offset.zero : Offset(-(b - a).dy, (b - a).dx) / len;
    for (var k = 1; k <= n; k++) {
      final p = Offset.lerp(a, b, k / n)!;
      out.add(k == n ? p : p + normal * ((rnd.nextDouble() - 0.5) * 2 * amp));
    }
  }
  final path = Path()..moveTo(out.first.dx, out.first.dy);
  for (var i = 1; i < out.length - 1; i++) {
    final mid = Offset.lerp(out[i], out[i + 1], 0.5)!;
    path.quadraticBezierTo(out[i].dx, out[i].dy, mid.dx, mid.dy);
  }
  path.lineTo(out.last.dx, out.last.dy);
  if (close) path.close();
  return path;
}

Path _circlePath(Offset c, double r, math.Random rnd) => _wobbly([
      for (var i = 0; i < 10; i++)
        c + Offset(math.cos(i * math.pi / 5), math.sin(i * math.pi / 5)) * r
    ], rnd, amp: r * 0.06, step: r, close: true);

void crayonBackdrop(Canvas canvas) {
  // 도화지 결: 아주 옅은 점.
  final rnd = math.Random(41);
  final speck = Paint()..color = const Color(0x14A07A10);
  for (var i = 0; i < 900; i++) {
    canvas.drawCircle(Offset(rnd.nextDouble() * _w, rnd.nextDouble() * _h),
        0.8 + rnd.nextDouble() * 1.6, speck);
  }
}

void crayonForeground(Canvas canvas) {
  final rnd = math.Random(57);
  const borders = [_crRed, _crGreen, _crBlue, _crOrange];
  for (var i = 0; i < 4; i++) {
    _crayonCellBorder(canvas, StripLayout.cells[i], borders[i], rnd);
  }
  _crayonGarland(canvas, rnd);
  // 여백 낙서(칸과 칸 사이·양옆).
  final doodles = [
    (const Offset(45, 480), 0),
    (const Offset(1155, 690), 1),
    (const Offset(45, 1240), 1),
    (const Offset(1155, 1500), 0),
    (const Offset(45, 2060), 0),
    (const Offset(1155, 2280), 1),
    (const Offset(45, 2880), 1),
    (const Offset(1155, 3060), 0),
  ];
  for (final (c, kind) in doodles) {
    if (kind == 0) {
      _crayonStar(canvas, c, 26, rnd);
    } else {
      _crayonFlake(canvas, c, 24, rnd);
    }
  }
  _crayonGift(canvas, const Offset(46, 1697), 64, rnd);
  _crayonGift(canvas, const Offset(1154, 2490), 58, rnd,
      box: _crBlue, ribbon: _crYellow);
  _crayonTree(canvas, const Offset(100, 3584), 252, rnd);
  _crayonHouse(canvas, const Offset(1102, 3584), 150, rnd);
}

/// 칸마다 다른 색 크레용 테두리. 아이 그림처럼 모서리에서 선이 조금 삐져나온다.
void _crayonCellBorder(Canvas canvas, Rect cell, Color color, math.Random rnd) {
  final r = cell.inflate(2);
  final o = 8 + rnd.nextDouble() * 8;
  final edges = [
    [Offset(r.left - o, r.top + 2), Offset(r.right + o * 0.6, r.top - 2)],
    [Offset(r.right + 1, r.top - o), Offset(r.right - 2, r.bottom + o)],
    [
      Offset(r.right + o * 0.8, r.bottom + 1),
      Offset(r.left - o * 0.5, r.bottom - 2)
    ],
    [Offset(r.left - 2, r.bottom + o * 0.7), Offset(r.left + 2, r.top - o)],
  ];
  for (final e in edges) {
    _crayon(canvas, _wobbly(e, rnd, amp: 3.5, step: 60), color, 11, rnd);
  }
}

void _crayonGarland(Canvas canvas, math.Random rnd) {
  final pts = [
    for (var x = 10.0; x <= _w - 10; x += 40)
      Offset(x, 58 + math.sin(x / 95) * 18)
  ];
  _crayon(canvas, _wobbly(pts, rnd, amp: 2, step: 40), _crGreen, 9, rnd);
  const bulbs = [_crRed, _crBlue, _crYellow, _crOrange];
  var n = 0;
  for (var x = 70.0; x < _w - 40; x += 112) {
    final c = Offset(x, 58 + math.sin(x / 95) * 18 + 22);
    final color = bulbs[n++ % bulbs.length];
    final shape = _circlePath(c, 14, rnd);
    _crayonFill(canvas, shape, color, rnd, gap: 6);
    _crayon(canvas, shape, color, 5, rnd);
    _crayon(canvas, _wobbly([c.translate(0, -14), c.translate(0, -24)], rnd),
        _crDeepGreen, 5, rnd);
  }
}

void _crayonStar(Canvas canvas, Offset c, double r, math.Random rnd) {
  final pts = <Offset>[];
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.45;
    final a = -math.pi / 2 + i * math.pi / 5;
    pts.add(c + Offset(math.cos(a) * rr, math.sin(a) * rr));
  }
  final path = _wobbly(pts, rnd, amp: 1.5, step: 30, close: true);
  _crayonFill(canvas, path, _crYellow, rnd, gap: 6);
  _crayon(canvas, path, _crOrange, 5, rnd);
}

void _crayonFlake(Canvas canvas, Offset c, double r, math.Random rnd) {
  for (var k = 0; k < 3; k++) {
    final a = k * math.pi / 3 + 0.2;
    final d = Offset(math.cos(a), math.sin(a)) * r;
    _crayon(canvas, _wobbly([c - d, c + d], rnd, amp: 1.5, step: 16), _crSky, 5,
        rnd);
  }
}

void _crayonGift(Canvas canvas, Offset c, double s, math.Random rnd,
    {Color box = _crRed, Color ribbon = _crGreen}) {
  final r = Rect.fromCenter(
      center: c.translate(0, s * 0.1), width: s, height: s * 0.8);
  final shape = _wobbly(
      [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft], rnd,
      amp: 1.5, step: 24, close: true);
  _crayonFill(canvas, shape, box, rnd, gap: 7);
  _crayon(canvas, shape, box, 5, rnd);
  _crayon(canvas, _wobbly([r.topCenter, r.bottomCenter], rnd, amp: 1.5), ribbon,
      7, rnd);
  _crayon(canvas, _wobbly([r.centerLeft, r.centerRight], rnd, amp: 1.5), ribbon,
      7, rnd);
  for (final side in const [-1.0, 1.0]) {
    _crayon(
        canvas,
        _wobbly([
          r.topCenter,
          r.topCenter + Offset(side * s * 0.3, -s * 0.28),
          r.topCenter + Offset(side * s * 0.34, -s * 0.02),
          r.topCenter,
        ], rnd, amp: 1, step: 14),
        ribbon,
        5,
        rnd);
  }
}

/// 크레용 트리. 세 층 삼각형, 줄기, 꼭대기 별, 알록달록 방울.
void _crayonTree(Canvas canvas, Offset base, double h, math.Random rnd) {
  final trunk =
      Rect.fromLTWH(base.dx - h * 0.06, base.dy - h * 0.14, h * 0.12, h * 0.14);
  final trunkPath = _wobbly(
      [trunk.topLeft, trunk.topRight, trunk.bottomRight, trunk.bottomLeft], rnd,
      amp: 1.5, step: 20, close: true);
  _crayonFill(canvas, trunkPath, _crBrown, rnd, gap: 6, angle: 0.4);
  _crayon(canvas, trunkPath, _crBrown, 5, rnd);
  final tiers = [
    (0.14, 0.58, 0.44),
    (0.38, 0.48, 0.38),
    (0.58, 0.36, 0.34),
  ];
  for (final (bottom, half, height) in tiers) {
    final by = base.dy - h * bottom;
    final tri = _wobbly([
      Offset(base.dx - h * half / 2 * 1.1, by),
      Offset(base.dx, by - h * height),
      Offset(base.dx + h * half / 2 * 1.1, by),
    ], rnd, amp: 2, step: 26, close: true);
    _crayonFill(canvas, tri, _crGreen, rnd, gap: 8);
    _crayon(canvas, tri, _crDeepGreen, 6, rnd);
  }
  const dots = [_crRed, _crBlue, _crYellow, _crOrange, _crRed, _crBlue];
  final spots = [
    const Offset(-0.12, 0.2),
    const Offset(0.1, 0.26),
    const Offset(-0.06, 0.42),
    const Offset(0.12, 0.48),
    const Offset(-0.1, 0.62),
    const Offset(0.05, 0.7),
  ];
  for (var i = 0; i < spots.length; i++) {
    final c = base + Offset(spots[i].dx * h, -spots[i].dy * h);
    final dot = _circlePath(c, h * 0.026, rnd);
    _crayonFill(canvas, dot, dots[i], rnd, gap: 4);
    _crayon(canvas, dot, dots[i], 4, rnd);
  }
  _crayonStar(canvas, base - Offset(0, h * 0.94), h * 0.09, rnd);
}

/// 크레용 집. 눈 덮인 지붕, 불 켜진 창, 굴뚝 연기.
void _crayonHouse(Canvas canvas, Offset base, double w, math.Random rnd) {
  final walls = Rect.fromLTWH(base.dx - w / 2, base.dy - w * 0.72, w, w * 0.72);
  // 굴뚝과 연기
  final chimney = Rect.fromLTWH(
      walls.right - w * 0.3, walls.top - w * 0.52, w * 0.14, w * 0.32);
  final chimneyPath = _wobbly([
    chimney.topLeft,
    chimney.topRight,
    chimney.bottomRight,
    chimney.bottomLeft
  ], rnd, amp: 1.2, step: 20, close: true);
  _crayonFill(canvas, chimneyPath, _crRed, rnd, gap: 5);
  _crayon(canvas, chimneyPath, _crRed, 5, rnd);
  _crayon(
      canvas,
      _wobbly([
        chimney.topCenter.translate(0, -8),
        chimney.topCenter + Offset(-w * 0.1, -w * 0.14),
        chimney.topCenter + Offset(w * 0.04, -w * 0.24),
        chimney.topCenter + Offset(-w * 0.08, -w * 0.34),
      ], rnd, amp: 2, step: 14),
      const Color(0xFF8C93A0),
      5,
      rnd);
  final wallPath = _wobbly(
      [walls.topLeft, walls.topRight, walls.bottomRight, walls.bottomLeft], rnd,
      amp: 2, step: 30, close: true);
  _crayonFill(canvas, wallPath, const Color(0xFFF4A3A8), rnd,
      gap: 9, angle: 0.5);
  _crayon(canvas, wallPath, _crRed, 6, rnd);
  final roof = _wobbly([
    Offset(walls.left - w * 0.1, walls.top + 4),
    Offset(base.dx, walls.top - w * 0.5),
    Offset(walls.right + w * 0.1, walls.top + 4),
  ], rnd, amp: 2, step: 28, close: true);
  _crayonFill(canvas, roof, _crBrown, rnd, gap: 8);
  _crayon(canvas, roof, _crBrown, 6, rnd);
  // 지붕 위 눈
  _crayon(
      canvas,
      _wobbly([
        Offset(walls.left - w * 0.06, walls.top - 6),
        Offset(base.dx, walls.top - w * 0.44),
        Offset(walls.right + w * 0.06, walls.top - 6),
      ], rnd, amp: 1.5, step: 22),
      const Color(0xFFFFFFFF),
      10,
      rnd);
  final win = Rect.fromLTWH(
      walls.left + w * 0.12, walls.top + w * 0.14, w * 0.3, w * 0.26);
  final winPath = _wobbly(
      [win.topLeft, win.topRight, win.bottomRight, win.bottomLeft], rnd,
      amp: 1.2, step: 16, close: true);
  _crayonFill(canvas, winPath, _crYellow, rnd, gap: 5);
  _crayon(canvas, winPath, _crOrange, 5, rnd);
  _crayon(canvas, _wobbly([win.topCenter, win.bottomCenter], rnd, amp: 1),
      _crOrange, 4, rnd);
  _crayon(canvas, _wobbly([win.centerLeft, win.centerRight], rnd, amp: 1),
      _crOrange, 4, rnd);
  final door = Rect.fromLTWH(
      walls.right - w * 0.36, walls.bottom - w * 0.42, w * 0.24, w * 0.42);
  final doorPath = _wobbly(
      [door.bottomLeft, door.topLeft, door.topRight, door.bottomRight], rnd,
      amp: 1.2, step: 16);
  _crayonFill(canvas, Path.from(doorPath)..close(), _crBlue, rnd, gap: 5);
  _crayon(canvas, doorPath, _crBlue, 5, rnd);
  // 문에 건 작은 리스
  final wreath =
      _circlePath(door.center.translate(0, -w * 0.06), w * 0.05, rnd);
  _crayon(canvas, wreath, _crGreen, 5, rnd);
}
