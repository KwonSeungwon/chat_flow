import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'knit_patterns.dart';

// 그림 배경지 3종(눈사람·몽글 친구들·크레용 낙서). v3에서 사용자가 요청해 만든 테마를
// 반복 패턴으로 다시 그렸다. 한 타일을 한 번 녹화해 줄마다 반 칸씩 엇갈려 깐다.
// 모두 특정 캐릭터를 흉내 내지 않은 오리지널 그림이고 캔버스로 직접 그린다.

void paintSnowmanPattern(
    Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  _tiled(canvas, area, const Size(300, 260), unit, (c) => _snowmanTile(c, p));
}

void paintMonglePattern(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  _tiled(canvas, area, const Size(320, 290), unit, (c) => _mongleTile(c, p));
}

void paintCrayonPattern(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  _tiled(canvas, area, const Size(360, 340), unit, (c) => _crayonTile(c, p));
}

/// [paintTile]이 그린 [tile] 크기 그림 하나를 녹화해 [area]를 덮는다(줄마다 반 칸 엇갈림).
/// 타일 밖으로 조금 삐져나온 그림도 이웃 타일 자리에서 이어 보이게 한 줄·한 칸 앞에서 시작한다.
void _tiled(Canvas canvas, Rect area, Size tile, double unit,
    void Function(Canvas canvas) paintTile) {
  final recorder = ui.PictureRecorder();
  paintTile(Canvas(recorder));
  final picture = recorder.endRecording();
  final tw = tile.width * unit, th = tile.height * unit;
  var row = 0;
  for (var y = area.top - th; y < area.bottom + th; y += th, row++) {
    final dx = row.isOdd ? tw / 2 : 0.0;
    for (var x = area.left - tw - dx; x < area.right + tw; x += tw) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(unit);
      canvas.drawPicture(picture);
      canvas.restore();
    }
  }
  picture.dispose();
}

// ── 공용

const _white = Color(0xFFFFFFFF);

Color _shade(Color c, double k) =>
    Color.from(alpha: c.a, red: c.r * k, green: c.g * k, blue: c.b * k);

Color _tint(Color c, double t) => Color.lerp(c, _white, t)!;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

bool _isLight(Color c) => c.computeLuminance() > 0.45;

/// 바탕 [base] 위에서 [want]가 잘 안 보이면(대비 2 미만) 밝히거나 어둡게 하고,
/// 그래도 안 되면 무늬색으로 바꾼다.
Color _visible(Color want, BoothPalette p) {
  if (_contrast(want, p.base) >= 2) return want;
  final moved = _isLight(p.base) ? _shade(want, 0.55) : _tint(want, 0.55);
  return _contrast(moved, p.base) >= 2 ? moved : p.motif;
}

Paint _outline(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round
  ..color = color;

/// 네 갈래 반짝이.
void _sparkle(Canvas canvas, Offset c, double r, Color color) {
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

/// 작은 호랑가시나무: 잎 두 장과 열매 세 알. [s]는 잎 길이.
void _holly(Canvas canvas, Offset c, double s, double rotation) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rotation);
  final leaf = Paint()..color = const Color(0xFF2F7D55);
  for (final a in const [-0.5, math.pi + 0.5]) {
    canvas.save();
    canvas.rotate(a);
    canvas.drawOval(Rect.fromLTWH(s * 0.1, -s * 0.22, s, s * 0.44), leaf);
    canvas.restore();
  }
  for (final o in const [
    Offset(-0.12, 0.04),
    Offset(0.12, 0.04),
    Offset(0, -0.1)
  ]) {
    canvas.drawCircle(
        o * s, s * 0.14, Paint()..color = const Color(0xFFD12B37));
  }
  canvas.restore();
}

// ── 눈사람: 목도리·당근 코 눈사람 둘(방울 비니 / 실크해트), 눈송이

const _snowShade = Color(0xFFDCE8F3);
const _coal = Color(0xFF262A33);
const _carrot = Color(0xFFF28C28);
const _carrotDeep = Color(0xFFC9621A);
const _twig = Color(0xFF6B4A2F);
const _knitCream = Color(0xFFFFF7F2);
const _hatBlack = Color(0xFF2A2D36);

void _snowmanTile(Canvas canvas, BoothPalette p) {
  // 밝은 바탕(아이보리)에서는 흰 눈사람이 묻히지 않게 테두리를 진하게.
  final edge =
      _isLight(p.base) ? const Color(0xFF7E94AE) : const Color(0xFF9FB8D0);
  // 둘째 눈사람 목도리: 무늬색이 흰 눈사람과 구분되면 무늬색, 아니면 바탕색.
  final second = _contrast(p.motif, _white) >= 2 ? p.motif : p.base;
  final flake = p.motif.withValues(alpha: 0.85);
  snowflake(canvas, const Offset(150, 50), 20, flake, 0.2);
  snowflake(canvas, const Offset(22, 92), 12, flake, 0.6);
  snowflake(canvas, const Offset(282, 150), 14, flake, 0.1);
  final dot = Paint()..color = p.motif.withValues(alpha: 0.6);
  for (final o in const [
    Offset(150, 150),
    Offset(96, 28),
    Offset(214, 96),
    Offset(270, 30),
    Offset(30, 200),
  ]) {
    canvas.drawCircle(o, 4, dot);
  }
  _snowman(canvas, const Offset(76, 248), 156, p,
      edge: edge, scarf: p.accent, faceRight: true, topHat: false);
  _snowman(canvas, const Offset(226, 248), 146, p,
      edge: edge, scarf: second, faceRight: false, topHat: true);
}

/// 눈사람. [base]는 바닥에 닿는 점, [h]는 머리 꼭대기까지 높이(모자 제외).
void _snowman(Canvas canvas, Offset base, double h, BoothPalette p,
    {required Color edge,
    required Color scarf,
    required bool faceRight,
    required bool topHat}) {
  final r1 = h * 0.24, r2 = h * 0.18, r3 = h * 0.145;
  final c1 = base - Offset(0, r1);
  final c2 = c1 - Offset(0, r1 + r2 * 0.72);
  final c3 = c2 - Offset(0, r2 + r3 * 0.78);
  final side = faceRight ? 1.0 : -1.0;
  final scarfDeep = _shade(scarf, 0.7);

  canvas.drawOval(
      Rect.fromCenter(
          center: base.translate(0, -2), width: r1 * 2.4, height: h * 0.07),
      Paint()..color = const Color(0x33000000));

  // 팔: 바깥쪽 팔은 들어 흔들고 안쪽 팔은 짧게.
  final armColor = _visible(_twig, p);
  final arm = _outline(armColor, h * 0.03);
  final twig = _outline(armColor, h * 0.022);
  final outer = c2 + Offset(-side * r2 * 0.85, -r2 * 0.1);
  final outerEnd = outer + Offset(-side * h * 0.2, -h * 0.16);
  canvas.drawLine(outer, outerEnd, arm);
  final mid = Offset.lerp(outer, outerEnd, 0.7)!;
  canvas.drawLine(mid, mid + Offset(-side * h * 0.07, h * 0.01), twig);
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
              const [_white, Color(0xFFF7FAFD), _snowShade],
              const [0, 0.55, 1]));
    canvas.drawCircle(c, r, _outline(edge, h * 0.02));
  }

  for (final dy in [-0.35, 0.05, 0.45]) {
    canvas.drawCircle(c2 + Offset(side * r2 * 0.12, r2 * dy), h * 0.02,
        Paint()..color = _coal);
  }
  // 얼굴: 눈, 볼, 숯 입, 당근 코.
  final eye = Paint()..color = _coal;
  for (final dx in [-0.36, 0.30]) {
    final e = c3 + Offset(side * r3 * dx + side * r3 * 0.12, -r3 * 0.22);
    canvas.drawCircle(e, h * 0.022, eye);
    canvas.drawCircle(e.translate(-h * 0.007, -h * 0.008), h * 0.007,
        Paint()..color = _white);
  }
  for (final (dx, r) in [(0.62, 0.03), (-0.35, 0.028)]) {
    canvas.drawCircle(c3 + Offset(side * r3 * dx, r3 * 0.22), h * r,
        Paint()..color = const Color(0x66F28CA0));
  }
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
  canvas.drawPath(nose, _outline(_carrotDeep, h * 0.01));

  // 목도리: 목둘레 띠 + 늘어진 꼬리(가로 줄무늬).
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
  canvas.drawRRect(tail, _outline(scarfDeep, h * 0.012));
  canvas.restore();
  canvas.drawRRect(neck, Paint()..color = scarf);
  for (var k = -2; k <= 2; k++) {
    canvas.drawLine(
        Offset(c3.dx + k * r3 * 0.4, neck.top + h * 0.018),
        Offset(c3.dx + k * r3 * 0.4, neck.bottom - h * 0.018),
        _outline(_knitCream, h * 0.016));
  }
  canvas.drawRRect(neck, _outline(scarfDeep, h * 0.012));

  // 모자. 어두운 바탕에서도 윤곽이 보이게 옅은 테두리를 두른다.
  final hatEdge =
      _outline(_tint(p.motif, 0.3).withValues(alpha: 0.7), h * 0.014);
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
    canvas.drawRect(body, hatEdge);
    canvas.drawRRect(brim, hatEdge);
    canvas.drawRect(body, Paint()..color = _hatBlack);
    canvas.drawRect(
        Rect.fromLTRB(body.left, body.bottom - h * 0.055, body.right,
            body.bottom - h * 0.02),
        Paint()..color = p.accent);
    canvas.drawRRect(brim, Paint()..color = _hatBlack);
    _holly(canvas, Offset(body.right - r3 * 0.3, body.bottom - h * 0.04),
        h * 0.07, side * -0.3);
  } else {
    // 방울 달린 니트 비니.
    final dome = Rect.fromCenter(
        center: Offset(c3.dx, crown + r3 * 0.32),
        width: r3 * 2.0,
        height: r3 * 1.7);
    final hat = scarf;
    canvas.drawArc(dome, math.pi, math.pi, true, hatEdge);
    canvas.drawArc(dome, math.pi, math.pi, true, Paint()..color = hat);
    for (var k = -2; k <= 2; k++) {
      canvas.drawLine(
          Offset(c3.dx + k * r3 * 0.34, crown - r3 * 0.4),
          Offset(c3.dx + k * r3 * 0.4, crown + r3 * 0.25),
          _outline(_shade(hat, 0.7).withValues(alpha: 0.6), h * 0.012));
    }
    final cuff = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(c3.dx, crown + r3 * 0.32),
            width: r3 * 2.15,
            height: h * 0.06),
        Radius.circular(h * 0.03));
    canvas.drawRRect(cuff, Paint()..color = _knitCream);
    canvas.drawRRect(cuff, _outline(const Color(0xFFCFC6BE), h * 0.01));
    final pom = Offset(c3.dx, crown - r3 * 0.56);
    canvas.drawCircle(pom, h * 0.05, Paint()..color = _knitCream);
    canvas.drawCircle(
        pom, h * 0.05, _outline(const Color(0xFFCFC6BE), h * 0.01));
  }
}

// ── 몽글 친구들: 목도리 눈토끼, 산타 모자 곰, 선물 상자 위로 내다보는 햄스터

const _faceInk = Color(0xFF3A2E39);
const _cheek = Color(0xCCF7A8B8);

void _mongleTile(Canvas canvas, BoothPalette p) {
  // 동물 뒤 동그란 몽글 방울: 어두운 바탕은 조금 밝게, 밝은 바탕은 조금 어둡게 깔아
  // 파스텔 동물이 바탕에 묻히지 않게 한다.
  final bubble = Paint()
    ..color = _isLight(p.base) ? _shade(p.base, 0.9) : _tint(p.base, 0.2);
  canvas.drawCircle(const Offset(84, 196), 84, bubble);
  canvas.drawCircle(const Offset(240, 200), 80, bubble);
  for (final (o, r) in const [
    (Offset(164, 40), 12.0),
    (Offset(20, 60), 9.0),
    (Offset(300, 70), 10.0),
    (Offset(166, 270), 8.0),
  ]) {
    _sparkle(canvas, o, r, p.motif);
  }
  final dot = Paint()..color = p.motif.withValues(alpha: 0.55);
  for (final o in const [Offset(120, 20), Offset(214, 26), Offset(300, 270)]) {
    canvas.drawCircle(o, 4, dot);
  }
  _hamsterOnGift(canvas, const Offset(162, 150), 26, p);
  _bunny(canvas, const Offset(84, 282), 168, p);
  _bear(canvas, const Offset(240, 282), 156);
}

void _eyes(Canvas canvas, Offset l, Offset r, double s) {
  for (final e in [l, r]) {
    canvas.drawOval(Rect.fromCenter(center: e, width: s, height: s * 1.25),
        Paint()..color = _faceInk);
    canvas.drawCircle(
        e.translate(-s * 0.18, -s * 0.24), s * 0.2, Paint()..color = _white);
  }
}

/// 크림색 눈토끼. 귀가 길고(한쪽은 살짝 접힘) 줄무늬 목도리를 둘렀다.
void _bunny(Canvas canvas, Offset base, double h, BoothPalette p) {
  const fur = Color(0xFFFFFAF5);
  const furEdge = Color(0xFFA493B5);
  const inner = Color(0xFFF6B8C8);
  final line = h * 0.02;
  final head = base - Offset(0, h * 0.58);
  final hr = h * 0.22;
  final body = Rect.fromCenter(
      center: base - Offset(0, h * 0.2), width: h * 0.56, height: h * 0.42);
  canvas.drawOval(body, Paint()..color = fur);
  canvas.drawOval(body, _outline(furEdge, line));
  for (final (dx, rot, len) in [(-0.1, -0.12, 0.40), (0.1, 0.32, 0.34)]) {
    canvas.save();
    canvas.translate(head.dx + h * dx, head.dy - hr * 0.7);
    canvas.rotate(rot);
    final ear = Rect.fromCenter(
        center: Offset(0, -h * len / 2), width: h * 0.13, height: h * len);
    canvas.drawOval(ear, Paint()..color = fur);
    canvas.drawOval(ear, _outline(furEdge, line));
    canvas.drawOval(ear.deflate(h * 0.03), Paint()..color = inner);
    canvas.restore();
  }
  canvas.drawCircle(head, hr, Paint()..color = fur);
  canvas.drawCircle(head, hr, _outline(furEdge, line));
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
  final mouth = _outline(_faceInk, h * 0.012);
  canvas.drawLine(nose, nose.translate(0, h * 0.03), mouth);
  for (final dx in [-0.02, 0.02]) {
    canvas.drawArc(
        Rect.fromCenter(
            center: nose.translate(h * dx, h * 0.03),
            width: h * 0.04,
            height: h * 0.03),
        0,
        math.pi,
        false,
        mouth);
  }
  // 목도리(보조색, 흰 줄무늬). 크림색 털과 구분이 안 되는 보조색이면 바탕색.
  final scarfColor =
      _contrast(p.accent, fur) >= 1.8 ? p.accent : _shade(p.base, 0.9);
  final scarf = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: head + Offset(0, hr * 1.05),
          width: hr * 1.9,
          height: h * 0.07),
      Radius.circular(h * 0.035));
  final tail = RRect.fromRectAndRadius(
      Rect.fromLTWH(scarf.center.dx + hr * 0.35, scarf.bottom - h * 0.03,
          h * 0.06, h * 0.14),
      Radius.circular(h * 0.02));
  canvas.drawRRect(tail, Paint()..color = scarfColor);
  canvas.drawRRect(scarf, Paint()..color = scarfColor);
  for (var k = -2; k <= 2; k++) {
    canvas.drawLine(
        Offset(scarf.center.dx + k * hr * 0.36, scarf.top + h * 0.016),
        Offset(scarf.center.dx + k * hr * 0.36, scarf.bottom - h * 0.016),
        _outline(_white, h * 0.014));
  }
  for (final dx in [-0.12, 0.12]) {
    final paw = Rect.fromCenter(
        center: base + Offset(h * dx, -h * 0.06),
        width: h * 0.13,
        height: h * 0.08);
    canvas.drawOval(paw, Paint()..color = fur);
    canvas.drawOval(paw, _outline(furEdge, line * 0.85));
  }
  _holly(canvas, head + Offset(-h * 0.16, -hr * 0.78), h * 0.1, 0.5);
}

/// 캐러멜색 곰. 산타 모자를 썼다.
void _bear(Canvas canvas, Offset base, double h) {
  const fur = Color(0xFFC98B5A);
  const furEdge = Color(0xFF8E5B36);
  const light = Color(0xFFF3DDBF);
  final line = h * 0.02;
  final head = base - Offset(0, h * 0.56);
  final hr = h * 0.23;
  final body = Rect.fromCenter(
      center: base - Offset(0, h * 0.2), width: h * 0.6, height: h * 0.44);
  canvas.drawOval(body, Paint()..color = fur);
  canvas.drawOval(body, _outline(furEdge, line));
  canvas.drawOval(
      Rect.fromCenter(
          center: body.center.translate(0, h * 0.03),
          width: h * 0.34,
          height: h * 0.28),
      Paint()..color = light);
  for (final dx in [-0.78, 0.78]) {
    final ear = head + Offset(hr * dx, -hr * 0.72);
    canvas.drawCircle(ear, h * 0.085, Paint()..color = fur);
    canvas.drawCircle(ear, h * 0.085, _outline(furEdge, line));
    canvas.drawCircle(ear, h * 0.045, Paint()..color = light);
  }
  canvas.drawCircle(head, hr, Paint()..color = fur);
  canvas.drawCircle(head, hr, _outline(furEdge, line));
  canvas.drawOval(
      Rect.fromCenter(
          center: head + Offset(0, hr * 0.34),
          width: hr * 0.95,
          height: hr * 0.68),
      Paint()..color = light);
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
  const brown = Color(0xFF4A2E22);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: nose, width: h * 0.07, height: h * 0.045),
          Radius.circular(h * 0.022)),
      Paint()..color = brown);
  canvas.drawArc(
      Rect.fromCenter(
          center: nose.translate(0, h * 0.035),
          width: h * 0.07,
          height: h * 0.04),
      0.2,
      math.pi - 0.4,
      false,
      _outline(brown, h * 0.012));
  for (final dx in [-0.13, 0.13]) {
    final paw = Rect.fromCenter(
        center: base + Offset(h * dx, -h * 0.06),
        width: h * 0.14,
        height: h * 0.09);
    canvas.drawOval(paw, Paint()..color = fur);
    canvas.drawOval(paw, _outline(furEdge, line * 0.85));
  }
  _santaHat(canvas, head + Offset(-hr * 0.05, -hr * 0.78), hr * 1.7,
      lean: -1, rotation: -0.12);
}

/// 선물 상자 뒤에서 앞발을 걸치고 내다보는 햄스터. [c]는 머리 가운데, [r]은 머리 반지름.
void _hamsterOnGift(Canvas canvas, Offset c, double r, BoothPalette p) {
  const fur = Color(0xFFF2B266);
  const cream = Color(0xFFFFF1DC);
  const edge = Color(0xFFB9783A);
  for (final dx in [-0.62, 0.55]) {
    final ear = c + Offset(r * dx, -r * 0.78);
    canvas.drawCircle(ear, r * 0.26, Paint()..color = fur);
    canvas.drawCircle(ear, r * 0.26, _outline(edge, r * 0.08));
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
  canvas.drawOval(head, _outline(edge, r * 0.1));
  _eyes(canvas, c + Offset(-r * 0.45, -r * 0.1), c + Offset(r * 0.45, -r * 0.1),
      r * 0.22);
  for (final dx in [-0.75, 0.75]) {
    canvas.drawOval(
        Rect.fromCenter(
            center: c + Offset(r * dx, r * 0.3),
            width: r * 0.32,
            height: r * 0.2),
        Paint()..color = _cheek);
  }
  canvas.drawCircle(c + Offset(0, r * 0.18), r * 0.09,
      Paint()..color = const Color(0xFFE98AA0));
  // 상자: 보조색 바탕, 무늬색 리본(둘이 비슷하면 흰 리본).
  final box = Rect.fromCenter(
      center: c + Offset(0, r * 1.6), width: r * 2.6, height: r * 1.7);
  final boxColor = _visible(p.accent, p);
  final ribbon = _contrast(p.motif, boxColor) >= 1.8 ? p.motif : _white;
  canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(r * 0.16)),
      Paint()..color = boxColor);
  canvas.drawRect(
      Rect.fromCenter(center: box.center, width: r * 0.4, height: box.height),
      Paint()..color = ribbon);
  canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(r * 0.16)),
      _outline(_shade(boxColor, 0.7), r * 0.08));
  for (final dx in [-0.55, 0.55]) {
    final paw = Rect.fromCenter(
        center: Offset(c.dx + r * dx, box.top + r * 0.04),
        width: r * 0.46,
        height: r * 0.32);
    canvas.drawOval(paw, Paint()..color = cream);
    canvas.drawOval(paw, _outline(edge, r * 0.08));
  }
}

/// 산타 모자. [brim]은 챙 가운데, [width]는 챙 폭. 끝이 [lean] 방향(+1 오른쪽)으로 휜다.
/// 빨간 바탕에서도 모양이 보이게 흰 테두리를 먼저 두른다.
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
  canvas.drawPath(body, _outline(const Color(0xE6FFFFFF), 0.06));
  canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(-0.3, -0.6),
            const Offset(0.4, 0),
            const [Color(0xFFEF5A62), Color(0xFFC8232E)]));
  canvas.drawCircle(const Offset(0.56, -0.42), 0.12, Paint()..color = _white);
  final band = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-0.54, -0.10, 1.08, 0.22),
      const Radius.circular(0.11));
  canvas.drawRRect(band, Paint()..color = _white);
  canvas.drawRRect(band, _outline(const Color(0xFFD9DEE8), 0.02));
  canvas.restore();
}

// ── 크레용 낙서: 전구 줄, 손그림 트리·집·선물·별·눈꽃

const _crYellow = Color(0xFFF7C21B);
const _crOrange = Color(0xFFF08A24);
const _crSky = Color(0xFF7FB7E6);
const _crBrown = Color(0xFF8B5A2B);
const _crayonTileWidth = 360.0;

void _crayonTile(Canvas canvas, BoothPalette p) {
  // 고정 시드라 썸네일·화면·저장본이 같다.
  final rnd = math.Random(57);
  final speck = Paint()
    ..color = (_isLight(p.base) ? const Color(0xFF000000) : _white)
        .withValues(alpha: 0.06);
  for (var i = 0; i < 160; i++) {
    canvas.drawCircle(
        Offset(rnd.nextDouble() * _crayonTileWidth, rnd.nextDouble() * 340),
        0.8 + rnd.nextDouble() * 1.6,
        speck);
  }
  final tree = _visible(p.accent, p);
  final trim = _visible(p.motif, p);
  final yellow = _visible(_crYellow, p);
  final sky = _visible(_crSky, p);
  final brown = _visible(_crBrown, p);
  _garland(canvas, rnd, [trim, tree, yellow, sky],
      _visible(const Color(0xFF2E9E4F), p));
  _crayonTree(canvas, const Offset(78, 326), 168, rnd,
      green: tree, trunk: brown, dots: [trim, yellow, sky]);
  _crayonHouse(canvas, const Offset(268, 326), 112, rnd,
      wall: trim, roof: tree, window: yellow, smoke: sky);
  _crayonStar(
      canvas, const Offset(176, 120), 22, rnd, yellow, _visible(_crOrange, p));
  _crayonGift(canvas, const Offset(178, 290), 46, rnd, box: sky, ribbon: trim);
  _crayonFlake(canvas, const Offset(330, 116), 18, rnd, sky);
  _crayonFlake(canvas, const Offset(28, 108), 16, rnd, trim);
}

/// 크레용으로 그은 선. 옅은 바탕 선 위에 짧은 조각을 진하게/옅게 겹쳐 종이 결을 낸다.
void _crayon(
    Canvas canvas, Path path, Color color, double width, math.Random rnd) {
  final base = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = color.withValues(alpha: 0.55);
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
      grain.color = color.withValues(alpha: 0.45 + rnd.nextDouble() * 0.55);
      canvas.drawPath(seg.shift(Offset(off, -off * 0.5)), grain);
    }
  }
}

/// [shape] 안을 크레용으로 지그재그 색칠한다(가장자리 밖으로 삐져나오지 않게 자른다).
void _crayonFill(Canvas canvas, Path shape, Color color, math.Random rnd,
    {double angle = -0.6, double gap = 8}) {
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
        ..color = color.withValues(alpha: 0.6));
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
      final q = Offset.lerp(a, b, k / n)!;
      out.add(k == n ? q : q + normal * ((rnd.nextDouble() - 0.5) * 2 * amp));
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

/// 타일 위쪽을 가로지르는 전구 줄. 물결이 타일 폭으로 한 주기라 옆 타일과 이어진다.
void _garland(Canvas canvas, math.Random rnd, List<Color> bulbs, Color wire) {
  double wave(double x) =>
      34 + math.sin(x / _crayonTileWidth * math.pi * 2) * 12;
  // 양끝은 흔들지 않아야 옆 타일 줄과 맞닿는다.
  final pts = [
    for (var x = 0.0; x <= _crayonTileWidth; x += 30) Offset(x, wave(x))
  ];
  final line = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (var i = 1; i < pts.length; i++) {
    final j = i == pts.length - 1 ? 0.0 : (rnd.nextDouble() - 0.5) * 3;
    line.lineTo(pts[i].dx, pts[i].dy + j);
  }
  _crayon(canvas, line, wire, 6, rnd);
  for (var i = 0; i < 4; i++) {
    final x = 45 + i * _crayonTileWidth / 4;
    final c = Offset(x, wave(x) + 16);
    final shape = _circlePath(c, 10, rnd);
    _crayonFill(canvas, shape, bulbs[i], rnd, gap: 5);
    _crayon(canvas, shape, bulbs[i], 4, rnd);
    _crayon(canvas, _wobbly([c.translate(0, -10), c.translate(0, -17)], rnd),
        wire, 4, rnd);
  }
}

void _crayonStar(Canvas canvas, Offset c, double r, math.Random rnd, Color fill,
    Color edge) {
  final pts = <Offset>[];
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.45;
    final a = -math.pi / 2 + i * math.pi / 5;
    pts.add(c + Offset(math.cos(a) * rr, math.sin(a) * rr));
  }
  final path = _wobbly(pts, rnd, amp: 1.2, step: 30, close: true);
  _crayonFill(canvas, path, fill, rnd, gap: 5);
  _crayon(canvas, path, edge, 4, rnd);
}

void _crayonFlake(
    Canvas canvas, Offset c, double r, math.Random rnd, Color color) {
  for (var k = 0; k < 3; k++) {
    final a = k * math.pi / 3 + 0.2;
    final d = Offset(math.cos(a), math.sin(a)) * r;
    _crayon(canvas, _wobbly([c - d, c + d], rnd, amp: 1.2, step: 14), color, 4,
        rnd);
  }
}

void _crayonGift(Canvas canvas, Offset c, double s, math.Random rnd,
    {required Color box, required Color ribbon}) {
  final r = Rect.fromCenter(
      center: c.translate(0, s * 0.1), width: s, height: s * 0.8);
  final shape = _wobbly(
      [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft], rnd,
      amp: 1.2, step: 20, close: true);
  _crayonFill(canvas, shape, box, rnd, gap: 6);
  _crayon(canvas, shape, box, 4, rnd);
  _crayon(canvas, _wobbly([r.topCenter, r.bottomCenter], rnd, amp: 1.2), ribbon,
      6, rnd);
  _crayon(canvas, _wobbly([r.centerLeft, r.centerRight], rnd, amp: 1.2), ribbon,
      6, rnd);
  for (final side in const [-1.0, 1.0]) {
    _crayon(
        canvas,
        _wobbly([
          r.topCenter,
          r.topCenter + Offset(side * s * 0.3, -s * 0.28),
          r.topCenter + Offset(side * s * 0.34, -s * 0.02),
          r.topCenter,
        ], rnd, amp: 1, step: 12),
        ribbon,
        4,
        rnd);
  }
}

/// 크레용 트리: 세 층 삼각형, 줄기, 꼭대기 별, 알록달록 방울.
void _crayonTree(Canvas canvas, Offset base, double h, math.Random rnd,
    {required Color green, required Color trunk, required List<Color> dots}) {
  final stem =
      Rect.fromLTWH(base.dx - h * 0.06, base.dy - h * 0.14, h * 0.12, h * 0.14);
  final stemPath = _wobbly(
      [stem.topLeft, stem.topRight, stem.bottomRight, stem.bottomLeft], rnd,
      amp: 1.2, step: 16, close: true);
  _crayonFill(canvas, stemPath, trunk, rnd, gap: 5, angle: 0.4);
  _crayon(canvas, stemPath, trunk, 4, rnd);
  for (final (bottom, half, height) in const [
    (0.14, 0.58, 0.44),
    (0.38, 0.48, 0.38),
    (0.58, 0.36, 0.34),
  ]) {
    final by = base.dy - h * bottom;
    final tri = _wobbly([
      Offset(base.dx - h * half / 2 * 1.1, by),
      Offset(base.dx, by - h * height),
      Offset(base.dx + h * half / 2 * 1.1, by),
    ], rnd, amp: 1.6, step: 22, close: true);
    _crayonFill(canvas, tri, green, rnd, gap: 7);
    _crayon(canvas, tri, green, 5, rnd);
  }
  const spots = [
    Offset(-0.12, 0.2),
    Offset(0.1, 0.26),
    Offset(-0.06, 0.42),
    Offset(0.12, 0.48),
    Offset(-0.1, 0.62),
    Offset(0.05, 0.7),
  ];
  for (var i = 0; i < spots.length; i++) {
    final c = base + Offset(spots[i].dx * h, -spots[i].dy * h);
    final color = dots[i % dots.length];
    final dot = _circlePath(c, h * 0.03, rnd);
    _crayonFill(canvas, dot, color, rnd, gap: 3);
    _crayon(canvas, dot, color, 3, rnd);
  }
  _crayonStar(
      canvas, base - Offset(0, h * 0.94), h * 0.09, rnd, dots[1], dots[1]);
}

/// 크레용 집: 눈 덮인 지붕, 불 켜진 창, 굴뚝 연기.
void _crayonHouse(Canvas canvas, Offset base, double w, math.Random rnd,
    {required Color wall,
    required Color roof,
    required Color window,
    required Color smoke}) {
  final walls = Rect.fromLTWH(base.dx - w / 2, base.dy - w * 0.72, w, w * 0.72);
  final chimney = Rect.fromLTWH(
      walls.right - w * 0.3, walls.top - w * 0.52, w * 0.14, w * 0.32);
  final chimneyPath = _wobbly([
    chimney.topLeft,
    chimney.topRight,
    chimney.bottomRight,
    chimney.bottomLeft
  ], rnd, amp: 1, step: 16, close: true);
  _crayonFill(canvas, chimneyPath, roof, rnd, gap: 4);
  _crayon(canvas, chimneyPath, roof, 4, rnd);
  _crayon(
      canvas,
      _wobbly([
        chimney.topCenter.translate(0, -6),
        chimney.topCenter + Offset(-w * 0.1, -w * 0.14),
        chimney.topCenter + Offset(w * 0.04, -w * 0.24),
        chimney.topCenter + Offset(-w * 0.08, -w * 0.34),
      ], rnd, amp: 1.6, step: 12),
      smoke,
      4,
      rnd);
  final wallPath = _wobbly(
      [walls.topLeft, walls.topRight, walls.bottomRight, walls.bottomLeft], rnd,
      amp: 1.6, step: 26, close: true);
  _crayonFill(canvas, wallPath, wall, rnd, gap: 8, angle: 0.5);
  _crayon(canvas, wallPath, wall, 5, rnd);
  final roofPath = _wobbly([
    Offset(walls.left - w * 0.1, walls.top + 3),
    Offset(base.dx, walls.top - w * 0.5),
    Offset(walls.right + w * 0.1, walls.top + 3),
  ], rnd, amp: 1.6, step: 24, close: true);
  _crayonFill(canvas, roofPath, roof, rnd, gap: 7);
  _crayon(canvas, roofPath, roof, 5, rnd);
  // 지붕 위 눈.
  _crayon(
      canvas,
      _wobbly([
        Offset(walls.left - w * 0.06, walls.top - 5),
        Offset(base.dx, walls.top - w * 0.44),
        Offset(walls.right + w * 0.06, walls.top - 5),
      ], rnd, amp: 1.2, step: 18),
      _white,
      7,
      rnd);
  final win = Rect.fromLTWH(
      walls.left + w * 0.12, walls.top + w * 0.14, w * 0.3, w * 0.26);
  final winPath = _wobbly(
      [win.topLeft, win.topRight, win.bottomRight, win.bottomLeft], rnd,
      amp: 1, step: 14, close: true);
  _crayonFill(canvas, winPath, window, rnd, gap: 4);
  _crayon(canvas, winPath, window, 4, rnd);
  final door = Rect.fromLTWH(
      walls.right - w * 0.36, walls.bottom - w * 0.42, w * 0.24, w * 0.42);
  final doorPath = _wobbly(
      [door.bottomLeft, door.topLeft, door.topRight, door.bottomRight], rnd,
      amp: 1, step: 14);
  _crayonFill(canvas, Path.from(doorPath)..close(), roof, rnd, gap: 4);
  _crayon(canvas, doorPath, roof, 4, rnd);
}
