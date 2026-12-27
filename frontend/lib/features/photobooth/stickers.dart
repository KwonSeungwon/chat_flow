import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

import 'knit_patterns.dart' show BoothSeason;
import 'newyear_art.dart';
import 'strip_composer.dart';

// 얼굴 스티커. 모두 벡터로 직접 그린다(이미지 에셋 없음).
// 새해 스티커는 홍·금·아이보리, 크리스마스 스티커는 산타 레드·눈 흰색·호랑가시 초록·전구 금색.

const _red = Color(0xFFC8232E);
const _redDeep = Color(0xFF8F1820);
const _redLight = Color(0xFFE8484F);
const _snow = Color(0xFFF6F8FF);
const _snowShade = Color(0xFFD3DDEB);
const _gold = Color(0xFFF2C14E);
const _goldDeep = Color(0xFFC98A1E);
const _antler = Color(0xFF8A5A3B);
const _antlerLight = Color(0xFFB98352);
const _pouchRed = Color(0xFFC8232E);
const _ivory = Color(0xFFFFF4DD);
const _whiteEdge = Color(0xE6FFFFFF);

enum StickerKind {
  luckyPouch('복주머니', 1.1, BoothSeason.newYear),
  badge2027('2027', 0.5, BoothSeason.newYear),
  firework('불꽃', 1.0, BoothSeason.newYear),
  partyHat('파티 모자', 1.25, BoothSeason.newYear),
  cracker('크래커', 0.8, BoothSeason.newYear),
  sun('해', 1.0, BoothSeason.newYear),

  /// 별·하트는 시즌과 상관없이 늘 보인다.
  star('별', 1.0),
  heart('하트', 0.9),
  rudolphNose('루돌프 코', 1.0, BoothSeason.christmas),
  santaHat('산타 모자', 0.95, BoothSeason.christmas),
  antlers('사슴뿔', 0.62, BoothSeason.christmas),
  ribbon('리본', 0.66, BoothSeason.christmas),
  snowman('눈사람', 1.4, BoothSeason.christmas),
  gift('선물상자', 1.0, BoothSeason.christmas),

  /// 사용자가 기기에서 고른 이미지([PlacedSticker.image]). 비율은 이미지를 따른다.
  myImage('내 이미지', 1.0);

  const StickerKind(this.label, this.aspect, [this.season]);

  final String label;

  /// 높이 / 너비.
  final double aspect;

  /// 속한 시즌. null이면 시즌과 상관없는 스티커.
  final BoothSeason? season;

  /// 앱에 들어 있는 벡터 스티커 전부.
  static final List<StickerKind> presets =
      List.unmodifiable(values.where((k) => k != myImage));

  /// 목록에 늘 보이는 스티커(새해 + 시즌 무관).
  static final List<StickerKind> current = List.unmodifiable(
      presets.where((k) => k.season != BoothSeason.christmas));

  /// 지난 시즌 묶음에 접어 두는 크리스마스 스티커.
  static final List<StickerKind> past = List.unmodifiable(
      presets.where((k) => k.season == BoothSeason.christmas));
}

/// 칸 위에 놓인 스티커. 위치·크기는 칸 기준이라 프레임·필터를 바꿔 다시 합성해도 그대로다.
@immutable
class PlacedSticker {
  const PlacedSticker({
    required this.id,
    required this.kind,
    required this.cell,
    required this.center,
    this.width = 0.3,
    this.rotation = 0,
    this.image,
  }) : assert((kind == StickerKind.myImage) == (image != null));

  static const double minWidth = 0.06;
  static const double maxWidth = 1.2;

  final int id;
  final StickerKind kind;

  /// 몇 번째 칸(0..3).
  final int cell;

  /// 칸 안의 가운데 위치. x는 칸 폭, y는 칸 높이 대비(0..1).
  final Offset center;

  /// 너비(칸 폭 대비).
  final double width;

  /// 라디안.
  final double rotation;

  /// 내 이미지 스티커의 그림. 화면이 들고 있는 이미지라 놓아주는 것도 화면이 한다.
  final ui.Image? image;

  /// 높이 / 너비.
  double get aspect {
    final img = image;
    return img == null ? kind.aspect : img.height / img.width;
  }

  PlacedSticker _with(
          {Offset? center, double? width, double? rotation, ui.Image? image}) =>
      PlacedSticker(
        id: id,
        kind: kind,
        cell: cell,
        center: center ?? this.center,
        width: width ?? this.width,
        rotation: rotation ?? this.rotation,
        image: image ?? this.image,
      );

  /// 같은 자리에 다른 이미지 핸들(clone)을 쓴 스티커.
  PlacedSticker withImage(ui.Image image) => _with(image: image);

  /// 칸 정규 좌표만큼 옮긴다. 가운데는 칸 밖으로 나가지 않는다.
  PlacedSticker moveBy(Offset delta) => _with(
      center: Offset((center.dx + delta.dx).clamp(0.0, 1.0),
          (center.dy + delta.dy).clamp(0.0, 1.0)));

  PlacedSticker scaleBy(double factor) =>
      _with(width: (width * factor).clamp(minWidth, maxWidth));

  PlacedSticker rotateBy(double radians) => _with(rotation: rotation + radians);

  PlacedSticker withTransform({double? width, double? rotation}) =>
      _with(width: width?.clamp(minWidth, maxWidth), rotation: rotation);

  /// [cellRect] 안에서의 가운데와 크기(회전 전).
  Offset centerIn(Rect cellRect) => Offset(
      cellRect.left + center.dx * cellRect.width,
      cellRect.top + center.dy * cellRect.height);

  Size sizeIn(Rect cellRect) {
    final w = width * cellRect.width;
    return Size(w, w * aspect);
  }

  @override
  bool operator ==(Object other) =>
      other is PlacedSticker &&
      other.id == id &&
      other.kind == kind &&
      other.cell == cell &&
      other.center == center &&
      other.width == width &&
      other.rotation == rotation &&
      identical(other.image, image);

  @override
  int get hashCode =>
      Object.hash(id, kind, cell, center, width, rotation, image);
}

/// [cellRect] 칸에 스티커를 그린다. 칸으로 자르는 건 호출하는 쪽이 한다.
void paintPlacedSticker(Canvas canvas, PlacedSticker s, Rect cellRect) {
  final c = s.centerIn(cellRect);
  final size = s.sizeIn(cellRect);
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(s.rotation);
  final box =
      Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height);
  final img = s.image;
  if (img != null) {
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        box,
        Paint()..filterQuality = FilterQuality.medium);
  } else {
    paintSticker(canvas, s.kind, box);
  }
  canvas.restore();
}

/// [box] 안에 스티커를 그린다. 그림은 폭 1 기준 좌표(높이는 [StickerKind.aspect])로 짠다.
void paintSticker(Canvas canvas, StickerKind kind, Rect box) {
  canvas.save();
  canvas.translate(box.left, box.top);
  canvas.scale(box.width);
  switch (kind) {
    case StickerKind.luckyPouch:
      paintPouch(canvas, _pouchRed, _gold, edge: _whiteEdge);
    case StickerKind.badge2027:
      _badge2027(canvas);
    case StickerKind.firework:
      _fireworkSticker(canvas);
    case StickerKind.partyHat:
      _partyHat(canvas);
    case StickerKind.cracker:
      _cracker(canvas);
    case StickerKind.sun:
      _sunSticker(canvas);
    case StickerKind.rudolphNose:
      _nose(canvas);
    case StickerKind.santaHat:
      _hat(canvas);
    case StickerKind.antlers:
      _antlers(canvas);
    case StickerKind.ribbon:
      _ribbon(canvas);
    case StickerKind.star:
      _star(canvas);
    case StickerKind.snowman:
      _snowmanSticker(canvas);
    case StickerKind.heart:
      _heartSticker(canvas);
    case StickerKind.gift:
      _giftSticker(canvas);
    case StickerKind.myImage:
      break; // 이미지는 [paintPlacedSticker]가 그린다.
  }
  canvas.restore();
}

void _nose(Canvas canvas) {
  const c = Offset(0.5, 0.5);
  canvas.drawCircle(
      c.translate(0, 0.03), 0.47, Paint()..color = const Color(0x33000000));
  canvas.drawCircle(
    c,
    0.46,
    Paint()
      ..shader = ui.Gradient.radial(
          const Offset(0.4, 0.38),
          0.6,
          const [Color(0xFFFF5A5F), Color(0xFFD7263D), Color(0xFF8F0A1F)],
          const [0, 0.55, 1]),
  );
  canvas.drawOval(
      Rect.fromCenter(
          center: const Offset(0.36, 0.32), width: 0.22, height: 0.14),
      Paint()..color = const Color(0xCCFFFFFF));
  canvas.drawCircle(const Offset(0.58, 0.26), 0.035,
      Paint()..color = const Color(0x99FFFFFF));
}

void _hat(Canvas canvas) {
  // 몸통: 챙 왼쪽에서 오른쪽 위 끝으로 휘어 올라갔다가 늘어진다.
  final body = Path()
    ..moveTo(0.10, 0.80)
    ..cubicTo(0.14, 0.42, 0.34, 0.12, 0.62, 0.10)
    ..cubicTo(0.76, 0.09, 0.86, 0.14, 0.90, 0.22)
    ..cubicTo(0.82, 0.24, 0.76, 0.34, 0.80, 0.50)
    ..cubicTo(0.84, 0.62, 0.90, 0.72, 0.92, 0.80)
    ..close();
  canvas.drawPath(
    body,
    Paint()
      ..shader = ui.Gradient.linear(
          const Offset(0.2, 0.2),
          const Offset(0.9, 0.8),
          const [_redLight, _red, _redDeep],
          const [0, 0.5, 1]),
  );
  // 접힌 주름
  canvas.drawPath(
    Path()
      ..moveTo(0.46, 0.20)
      ..quadraticBezierTo(0.50, 0.50, 0.40, 0.76),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.025
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x55000000),
  );
  // 흰 부분은 흰 배경에서도 보이게 옅은 테두리를 두른다.
  final rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.018
    ..color = const Color(0xFFB9C6D8);
  // 방울
  canvas.drawCircle(const Offset(0.90, 0.25), 0.11, rim);
  canvas.drawCircle(const Offset(0.90, 0.25), 0.11, Paint()..color = _snow);
  canvas.drawCircle(
      const Offset(0.93, 0.29), 0.06, Paint()..color = _snowShade);
  // 털 챙
  final brim = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0.02, 0.70, 0.96, 0.24), const Radius.circular(0.12));
  canvas.drawRRect(brim, rim);
  canvas.drawRRect(
    brim,
    Paint()
      ..shader = ui.Gradient.linear(const Offset(0, 0.70),
          const Offset(0, 0.94), const [_snow, _snowShade]),
  );
  final fluff = Paint()..color = _snow;
  for (var i = 0; i < 7; i++) {
    canvas.drawCircle(Offset(0.10 + i * 0.13, 0.74), 0.05, fluff);
  }
}

void _antlers(Canvas canvas) {
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 0.06
    ..shader = ui.Gradient.linear(const Offset(0, 0.6), const Offset(0, 0),
        const [_antler, _antlerLight]);
  for (final side in [-1.0, 1.0]) {
    canvas.save();
    if (side > 0) {
      canvas.translate(1, 0);
      canvas.scale(-1, 1);
    }
    final main = Path()
      ..moveTo(0.40, 0.60)
      ..cubicTo(0.34, 0.44, 0.24, 0.30, 0.18, 0.06);
    canvas.drawPath(main, stroke);
    canvas.drawPath(
        Path()
          ..moveTo(0.31, 0.39)
          ..quadraticBezierTo(0.16, 0.36, 0.06, 0.24),
        stroke);
    canvas.drawPath(
        Path()
          ..moveTo(0.23, 0.22)
          ..quadraticBezierTo(0.30, 0.14, 0.32, 0.04),
        stroke);
    canvas.restore();
  }
  // 가운데 호랑가시 잎과 열매
  final leaf = Paint()..color = const Color(0xFF1F6B3A);
  for (final dx in [-1.0, 1.0]) {
    canvas.save();
    canvas.translate(0.5, 0.56);
    canvas.rotate(dx * 0.5);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(dx * 0.07, 0), width: 0.14, height: 0.06),
        leaf);
    canvas.restore();
  }
  canvas.drawCircle(
      const Offset(0.47, 0.55), 0.03, Paint()..color = const Color(0xFFE3303A));
  canvas.drawCircle(
      const Offset(0.53, 0.55), 0.03, Paint()..color = const Color(0xFFE3303A));
}

void _ribbon(Canvas canvas) {
  final fill = Paint()
    ..shader = ui.Gradient.linear(const Offset(0, 0), const Offset(1, 0.66),
        const [_redLight, _red, _redDeep], const [0, 0.5, 1]);
  const knot = Offset(0.5, 0.30);
  // 꼬리
  for (final side in [-1.0, 1.0]) {
    canvas.drawPath(
      Path()
        ..moveTo(knot.dx + side * 0.04, knot.dy + 0.04)
        ..lineTo(knot.dx + side * 0.20, 0.62)
        ..lineTo(knot.dx + side * 0.12, 0.58)
        ..lineTo(knot.dx + side * 0.07, 0.64)
        ..lineTo(knot.dx - side * 0.02, knot.dy + 0.06)
        ..close(),
      Paint()..color = _redDeep,
    );
  }
  // 고리 두 개
  for (final side in [-1.0, 1.0]) {
    final loop = Path()
      ..moveTo(knot.dx, knot.dy)
      ..cubicTo(knot.dx + side * 0.18, knot.dy - 0.34, knot.dx + side * 0.52,
          knot.dy - 0.22, knot.dx + side * 0.44, knot.dy + 0.04)
      ..cubicTo(knot.dx + side * 0.38, knot.dy + 0.22, knot.dx + side * 0.14,
          knot.dy + 0.12, knot.dx, knot.dy)
      ..close();
    canvas.drawPath(loop, fill);
    canvas.drawPath(
      Path()
        ..moveTo(knot.dx + side * 0.06, knot.dy)
        ..quadraticBezierTo(knot.dx + side * 0.26, knot.dy - 0.06,
            knot.dx + side * 0.36, knot.dy + 0.02),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.022
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x55000000),
    );
  }
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: knot, width: 0.14, height: 0.15),
          const Radius.circular(0.04)),
      Paint()..color = _red);
  canvas.drawOval(
      Rect.fromCenter(
          center: knot.translate(-0.02, -0.03), width: 0.06, height: 0.03),
      Paint()..color = const Color(0x88FFFFFF));
}

void _star(Canvas canvas) {
  const c = Offset(0.5, 0.52);
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final r = i.isEven ? 0.46 : 0.2;
    final a = -math.pi / 2 + i * math.pi / 5;
    final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  path.close();
  canvas.drawPath(
    path,
    Paint()
      ..shader = ui.Gradient.radial(const Offset(0.44, 0.4), 0.55,
          const [Color(0xFFFFF1B8), _gold, _goldDeep], const [0, 0.5, 1]),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.025
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xCCFFFFFF),
  );
  // 반짝임
  final spark = Paint()
    ..color = _gold
    ..strokeWidth = 0.02
    ..strokeCap = StrokeCap.round;
  for (final p in const [Offset(0.88, 0.14), Offset(0.12, 0.86)]) {
    canvas.drawLine(p.translate(-0.05, 0), p.translate(0.05, 0), spark);
    canvas.drawLine(p.translate(0, -0.05), p.translate(0, 0.05), spark);
  }
}

/// 작은 눈사람(폭 1, 높이 1.4). 당근 코와 빨간 목도리.
void _snowmanSticker(Canvas canvas) {
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.025
    ..color = const Color(0xFF9FB8D0);
  for (final (c, r) in const [
    (Offset(0.5, 1.06), 0.32),
    (Offset(0.5, 0.6), 0.24),
  ]) {
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c.translate(-r * 0.3, -r * 0.35),
              r * 1.4, const [Color(0xFFFFFFFF), _snowShade]));
    canvas.drawCircle(c, r, edge);
  }
  const coal = Color(0xFF262A33);
  for (final p in const [Offset(0.42, 0.54), Offset(0.58, 0.54)]) {
    canvas.drawCircle(p, 0.032, Paint()..color = coal);
  }
  for (var i = 0; i < 4; i++) {
    final a = math.pi * (0.3 + i * 0.13);
    canvas.drawCircle(
        Offset(0.5 + math.cos(a) * 0.1, 0.62 + math.sin(a) * 0.08),
        0.016,
        Paint()..color = coal);
  }
  canvas.drawPath(
      Path()
        ..moveTo(0.5, 0.58)
        ..lineTo(0.72, 0.62)
        ..lineTo(0.5, 0.64)
        ..close(),
      Paint()..color = const Color(0xFFF28C28));
  for (final y in const [0.98, 1.12]) {
    canvas.drawCircle(Offset(0.5, y), 0.03, Paint()..color = coal);
  }
  final scarf = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0.24, 0.78, 0.52, 0.1), const Radius.circular(0.05));
  canvas.drawRRect(scarf, Paint()..color = _red);
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.56, 0.82, 0.1, 0.22),
          const Radius.circular(0.03)),
      Paint()..color = _redDeep);
  // 털모자
  canvas.drawArc(const Rect.fromLTWH(0.3, 0.3, 0.4, 0.3), math.pi, math.pi,
      true, Paint()..color = const Color(0xFF2F7D55));
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.27, 0.42, 0.46, 0.08),
          const Radius.circular(0.04)),
      Paint()..color = _snow);
  canvas.drawCircle(const Offset(0.5, 0.27), 0.055, Paint()..color = _red);
}

/// 하트(폭 1, 높이 0.9). 흰 테두리라 어느 사진 위에서도 보인다.
void _heartSticker(Canvas canvas) {
  final path = Path()
    ..moveTo(0.5, 0.86)
    ..cubicTo(0.2, 0.66, 0.04, 0.46, 0.04, 0.3)
    ..cubicTo(0.04, 0.13, 0.17, 0.04, 0.3, 0.04)
    ..cubicTo(0.4, 0.04, 0.47, 0.1, 0.5, 0.18)
    ..cubicTo(0.53, 0.1, 0.6, 0.04, 0.7, 0.04)
    ..cubicTo(0.83, 0.04, 0.96, 0.13, 0.96, 0.3)
    ..cubicTo(0.96, 0.46, 0.8, 0.66, 0.5, 0.86)
    ..close();
  canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.06
        ..strokeJoin = StrokeJoin.round
        ..color = _snow);
  canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.radial(
            const Offset(0.35, 0.3),
            0.7,
            const [Color(0xFFFF7A90), Color(0xFFE23E5C), Color(0xFFB01E3E)],
            const [0, 0.55, 1]));
  canvas.drawOval(const Rect.fromLTWH(0.2, 0.16, 0.18, 0.1),
      Paint()..color = const Color(0xB3FFFFFF));
}

/// 선물상자(폭 1, 높이 1). 초록 상자에 금색 리본.
void _giftSticker(Canvas canvas) {
  const box = Color(0xFF2F7D55);
  const boxDeep = Color(0xFF1F5A3C);
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.1, 0.42, 0.8, 0.54),
          const Radius.circular(0.04)),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, 0.42),
            const Offset(0, 0.96), const [box, boxDeep]));
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.04, 0.3, 0.92, 0.16),
          const Radius.circular(0.04)),
      Paint()..color = const Color(0xFF3C9A5F));
  final ribbon = Paint()
    ..shader = ui.Gradient.linear(const Offset(0.4, 0), const Offset(0.6, 0),
        const [_goldDeep, _gold, _goldDeep], const [0, 0.5, 1]);
  canvas.drawRect(const Rect.fromLTWH(0.42, 0.3, 0.16, 0.66), ribbon);
  canvas.drawRect(const Rect.fromLTWH(0.1, 0.6, 0.8, 0.1),
      Paint()..color = _gold.withValues(alpha: 0.9));
  for (final side in const [-1.0, 1.0]) {
    canvas.drawPath(
        Path()
          ..moveTo(0.5, 0.3)
          ..cubicTo(0.5 + side * 0.1, 0.06, 0.5 + side * 0.36, 0.08,
              0.5 + side * 0.3, 0.24)
          ..cubicTo(0.5 + side * 0.26, 0.32, 0.5 + side * 0.1, 0.32, 0.5, 0.3)
          ..close(),
        Paint()..color = _gold);
  }
  canvas.drawCircle(const Offset(0.5, 0.29), 0.05, Paint()..color = _goldDeep);
  canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0.1, 0.42, 0.8, 0.54),
          const Radius.circular(0.04)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.025
        ..color = const Color(0xCCFFFFFF));
}

/// "2027" 금빛 배지(폭 1, 높이 0.5). 흰 테두리라 어느 사진 위에서도 보인다.
void _badge2027(Canvas canvas) {
  final pill = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0.03, 0.05, 0.94, 0.4), const Radius.circular(0.2));
  canvas.drawRRect(
      pill.shift(const Offset(0, 0.02)), Paint()..color = const Color(0x33000000));
  canvas.drawRRect(
      pill,
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(0, 0.05),
            const Offset(0, 0.45),
            const [Color(0xFFFFE08A), _gold, _goldDeep],
            const [0, 0.55, 1]));
  canvas.drawRRect(
      pill,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.03
        ..color = _whiteEdge);
  const h = 0.2;
  final w = digitsWidth('2027', h);
  paintDigits(canvas, '2027', Offset(0.5 - w / 2, 0.15), h, _redDeep,
      stroke: 0.18);
  canvas.drawPath(
      sparklePath(const Offset(0.9, 0.08), 0.07), Paint()..color = _ivory);
}

/// 금빛 불꽃 한 송이 안에 홍색 불꽃(폭 1, 높이 1).
void _fireworkSticker(Canvas canvas) {
  const c = Offset(0.5, 0.5);
  // 사진 위에서도 보이게 흰 불꽃을 조금 굵게 깔고 위에 색 불꽃을 그린다.
  paintBurst(canvas, c, 0.44, _whiteEdge, rays: 16, width: 0.13);
  paintBurst(canvas, c, 0.44, _gold, rays: 16, width: 0.07);
  paintBurst(canvas, c, 0.24, _redLight, rays: 10, turn: 0.5, width: 0.11);
  canvas.drawPath(
      sparklePath(const Offset(0.86, 0.12), 0.08), Paint()..color = _gold);
  canvas.drawPath(
      sparklePath(const Offset(0.12, 0.84), 0.06), Paint()..color = _gold);
}

/// 줄무늬 고깔 파티 모자(폭 1, 높이 1.25). 아래 가장자리가 머리에 얹힌다.
void _partyHat(Canvas canvas) {
  final cone = Path()
    ..moveTo(0.5, 0.14)
    ..lineTo(0.9, 1.08)
    ..quadraticBezierTo(0.5, 1.2, 0.1, 1.08)
    ..close();
  canvas.drawPath(cone, Paint()..color = _pouchRed);
  canvas.save();
  canvas.clipPath(cone);
  final stripe = Paint()..color = _gold;
  for (var i = 0; i < 5; i++) {
    final y = 0.3 + i * 0.2;
    canvas.drawPath(
        Path()
          ..moveTo(0, y)
          ..lineTo(1, y - 0.18)
          ..lineTo(1, y - 0.1)
          ..lineTo(0, y + 0.08)
          ..close(),
        stripe);
  }
  final dot = Paint()..color = _ivory;
  for (final p in const [
    Offset(0.42, 0.5),
    Offset(0.6, 0.78),
    Offset(0.36, 0.96)
  ]) {
    canvas.drawCircle(p, 0.035, dot);
  }
  canvas.restore();
  canvas.drawPath(
      cone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.03
        ..strokeJoin = StrokeJoin.round
        ..color = _whiteEdge);
  // 꼭대기 방울과 아래 띠.
  canvas.drawCircle(const Offset(0.5, 0.11), 0.09, Paint()..color = _gold);
  canvas.drawCircle(const Offset(0.47, 0.08), 0.03, Paint()..color = _ivory);
  canvas.drawPath(
      Path()
        ..moveTo(0.1, 1.08)
        ..quadraticBezierTo(0.5, 1.2, 0.9, 1.08),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.07
        ..strokeCap = StrokeCap.round
        ..color = _gold);
}

/// 터뜨린 파티 크래커(폭 1, 높이 0.8). 왼쪽 아래 고깔에서 오른쪽 위로 종이꽃가루가 터진다.
void _cracker(Canvas canvas) {
  const tip = Offset(0.06, 0.74);
  const lip1 = Offset(0.28, 0.36);
  const lip2 = Offset(0.44, 0.52);
  final cone = Path()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(lip1.dx, lip1.dy)
    ..lineTo(lip2.dx, lip2.dy)
    ..close();
  canvas.drawPath(cone, Paint()..color = _gold);
  final band = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.05
    ..color = _pouchRed;
  canvas.save();
  canvas.clipPath(cone);
  for (final t in const [0.3, 0.55, 0.8]) {
    canvas.drawLine(
        Offset.lerp(tip, lip1, t)!, Offset.lerp(tip, lip2, t)!, band);
  }
  canvas.restore();
  canvas.drawPath(
      cone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.025
        ..strokeJoin = StrokeJoin.round
        ..color = _whiteEdge);
  // 꼬불꼬불 날아가는 띠 두 줄.
  Paint ribbon(Color c) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.04
    ..strokeCap = StrokeCap.round
    ..color = c;
  canvas.drawPath(
      Path()
        ..moveTo(0.38, 0.4)
        ..cubicTo(0.46, 0.2, 0.56, 0.36, 0.62, 0.16)
        ..cubicTo(0.66, 0.04, 0.76, 0.1, 0.8, 0.05),
      ribbon(_redLight));
  canvas.drawPath(
      Path()
        ..moveTo(0.42, 0.46)
        ..cubicTo(0.58, 0.4, 0.62, 0.54, 0.78, 0.44)
        ..cubicTo(0.86, 0.4, 0.9, 0.5, 0.95, 0.42),
      ribbon(_gold));
  const bits = [
    (Offset(0.56, 0.07), _gold),
    (Offset(0.7, 0.26), _pouchRed),
    (Offset(0.86, 0.2), _ivory),
    (Offset(0.9, 0.62), _gold),
    (Offset(0.66, 0.62), _redLight),
    (Offset(0.5, 0.26), _ivory),
  ];
  for (final (p, c) in bits) {
    canvas.drawCircle(p, 0.042, Paint()..color = _whiteEdge);
    canvas.drawCircle(p, 0.03, Paint()..color = c);
  }
  canvas.drawPath(
      sparklePath(const Offset(0.93, 0.08), 0.05), Paint()..color = _gold);
}

/// 둥근 해(폭 1, 높이 1). 금빛 햇살과 붉은 해.
void _sunSticker(Canvas canvas) {
  const c = Offset(0.5, 0.5);
  final rays = Path();
  for (var i = 0; i < 12; i++) {
    final a = i / 12 * math.pi * 2;
    final d = Offset(math.cos(a), math.sin(a));
    final n = Offset(-d.dy, d.dx);
    final base = c + d * 0.3;
    final len = i.isEven ? 0.47 : 0.41;
    rays
      ..moveTo(base.dx + n.dx * 0.07, base.dy + n.dy * 0.07)
      ..lineTo(c.dx + d.dx * len, c.dy + d.dy * len)
      ..lineTo(base.dx - n.dx * 0.07, base.dy - n.dy * 0.07)
      ..close();
  }
  canvas.drawPath(
      rays,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.04
        ..strokeJoin = StrokeJoin.round
        ..color = _whiteEdge);
  canvas.drawPath(rays, Paint()..color = _gold);
  canvas.drawCircle(c, 0.3, Paint()..color = _whiteEdge);
  canvas.drawCircle(
      c,
      0.27,
      Paint()
        ..shader = ui.Gradient.radial(
            const Offset(0.42, 0.4),
            0.36,
            const [Color(0xFFFFC266), Color(0xFFF2703A), Color(0xFFD5412C)],
            const [0, 0.6, 1]));
  canvas.drawOval(
      Rect.fromCenter(
          center: const Offset(0.4, 0.38), width: 0.14, height: 0.08),
      Paint()..color = const Color(0x8CFFFFFF));
}

/// 칸 정규 좌표의 얼굴([face])에 맞춰 스티커를 놓는다. 칸이 4:3이라 계산은 칸 폭 단위로 한다.
PlacedSticker placeOnFace(StickerKind kind, int cell, Rect face,
    {required int id, ui.Image? image}) {
  const yScale = 1 / StripLayout.cellAspect; // 칸 높이 / 칸 폭
  final fx = face.left, fw = face.width;
  final fy = face.top * yScale, fh = face.height * yScale;
  late double w, cx, cy;
  var rotation = 0.0;
  switch (kind) {
    case StickerKind.luckyPouch:
      // 얼굴 왼쪽 아래, 들고 있는 듯이.
      w = fw * 0.55;
      cx = fx - w * 0.45;
      cy = fy + fh * 1.0;
      rotation = -0.12;
    case StickerKind.badge2027:
      w = fw * 1.1;
      cx = fx + fw / 2;
      cy = fy - fh * 0.2 - 0.5 * w * kind.aspect;
    case StickerKind.firework:
      // 머리 오른쪽 위.
      w = fw * 0.7;
      cx = fx + fw + w * 0.15;
      cy = fy - fh * 0.1;
    case StickerKind.partyHat:
      // 모자 아래 가장자리(그림 높이의 90%)가 머리선에 걸치게, 살짝 기울여.
      w = fw * 0.62;
      cx = fx + fw * 0.6;
      cy = fy - fh * 0.15 - (0.9 - 0.5) * w * kind.aspect;
      rotation = 0.22;
    case StickerKind.cracker:
      // 얼굴 오른쪽 아래.
      w = fw * 0.6;
      cx = fx + fw + w * 0.3;
      cy = fy + fh * 0.95;
      rotation = -0.1;
    case StickerKind.sun:
      // 머리 왼쪽 위.
      w = fw * 0.6;
      cx = fx - w * 0.35;
      cy = fy - fh * 0.05;
    case StickerKind.rudolphNose:
      w = fw * 0.28;
      cx = fx + fw / 2;
      cy = fy + fh * 0.60;
    case StickerKind.santaHat:
      w = fw * 1.35;
      cx = fx + fw * 0.55;
      // 털 챙(그림 높이의 82% 지점)이 머리선에 걸치게. 얼굴 상자 위쪽은 눈썹 근처라 더 올린다.
      cy = fy - fh * 0.2 - (0.82 - 0.5) * w * kind.aspect;
    case StickerKind.antlers:
      w = fw * 1.6;
      cx = fx + fw / 2;
      cy = fy - fh * 0.15 - 0.47 * w * kind.aspect;
    case StickerKind.ribbon:
      w = fw * 0.55;
      cx = fx + fw * 0.85;
      cy = fy - fh * 0.1;
      rotation = 0.35;
    case StickerKind.star:
      w = fw * 0.5;
      cx = fx + fw / 2;
      cy = fy - fw * 0.35;
    case StickerKind.heart:
      // 볼
      w = fw * 0.3;
      cx = fx + fw * 0.8;
      cy = fy + fh * 0.66;
      rotation = 0.25;
    case StickerKind.snowman:
      // 얼굴 오른쪽 옆에 서 있게.
      w = fw * 0.55;
      cx = fx + fw + w * 0.6;
      cy = fy + fh * 0.7;
    case StickerKind.gift:
      // 얼굴 왼쪽 아래, 안고 있는 듯이.
      w = fw * 0.6;
      cx = fx - w * 0.45;
      cy = fy + fh * 1.05;
      rotation = -0.15;
    case StickerKind.myImage:
      // 얼굴만 한 크기로 얼굴 바깥쪽 옆에 같이 서 있게(둘이 나란히 서면 가운데서 겹치지 않게).
      // 바깥 여백이 모자라 칸 밖으로 많이 잘리면 안쪽에 놓는다.
      w = fw * 0.9;
      final outerLeft = fx + fw / 2 < 0.5;
      final outerRoom = outerLeft ? fx : 1 - (fx + fw);
      final left = outerRoom >= w * 0.6 ? outerLeft : !outerLeft;
      cx = left ? fx - w * 0.55 : fx + fw + w * 0.55;
      cy = fy + fh * 0.55;
  }
  return PlacedSticker(
    id: id,
    kind: kind,
    cell: cell,
    center: Offset(cx.clamp(0.0, 1.0), (cy / yScale).clamp(0.0, 1.0)),
    width: w.clamp(PlacedSticker.minWidth, PlacedSticker.maxWidth),
    rotation: rotation,
    image: image,
  );
}
