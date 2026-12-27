import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'illustrated_patterns.dart';
import 'newyear_patterns.dart';

/// 배경지·색·스티커가 속한 시즌. 지금 시즌(새해)이 앞에 오고 지난 시즌(크리스마스)은
/// 화면에서 접힌 묶음 안에 둔다.
enum BoothSeason { newYear, christmas }

/// 배경지 패턴. 모두 캔버스로 직접 그린다(이미지 에셋 없음). 색은 [BoothPalette]로 따로 고른다.
/// 앞의 여섯은 새해 패턴(newyear_patterns.dart), 뒤는 지난 시즌 크리스마스 패턴이다.
/// 크리스마스의 끝 세 가지는 사용자가 요청한 그림 테마를 반복 패턴으로 그린 것이다(illustrated_patterns.dart).
enum BoothPattern {
  fireworks('불꽃놀이', BoothSeason.newYear),
  sunrise('해돋이', BoothSeason.newYear),
  pouch('복주머니', BoothSeason.newYear),
  cloud('구름 물결', BoothSeason.newYear),
  confetti('골드 컨페티', BoothSeason.newYear),
  year('2027', BoothSeason.newYear),
  nordic('노르딕 니트', BoothSeason.christmas),
  dots('도트', BoothSeason.christmas),
  candy('캔디 스트라이프', BoothSeason.christmas),
  tartan('타탄 체크', BoothSeason.christmas),
  snowflake('눈꽃', BoothSeason.christmas),
  trees('트리', BoothSeason.christmas),
  hearts('하트', BoothSeason.christmas),
  snowman('눈사람', BoothSeason.christmas),
  mongle('몽글 친구들', BoothSeason.christmas),
  crayon('크레용 낙서', BoothSeason.christmas);

  const BoothPattern(this.label, this.season);
  final String label;
  final BoothSeason season;

  static final List<BoothPattern> newYear = List.unmodifiable(
      values.where((p) => p.season == BoothSeason.newYear));
  static final List<BoothPattern> christmas = List.unmodifiable(
      values.where((p) => p.season == BoothSeason.christmas));
}

/// 배경지 색 조합. [base]가 바탕, [motif]가 주 무늬, [accent]가 보조 띠·점.
/// [ink]는 흰 종이 위 문구 색(종이 바탕과 4.5:1 이상).
enum BoothPalette {
  midnight(
    label: '밤하늘',
    base: Color(0xFF16213E),
    motif: Color(0xFFE8C468),
    accent: Color(0xFFE0626A),
    ink: Color(0xFF1C2A50),
    season: BoothSeason.newYear,
  ),
  hong(
    label: '홍',
    base: Color(0xFFB3202E),
    motif: Color(0xFFF2D07A),
    accent: Color(0xFFFFF1DA),
    ink: Color(0xFFA11D2A),
    season: BoothSeason.newYear,
  ),
  hanji(
    label: '한지',
    base: Color(0xFFF3E4C8),
    motif: Color(0xFFCB2E3E),
    accent: Color(0xFFC6922C),
    ink: Color(0xFFA11D2A),
    season: BoothSeason.newYear,
  ),
  meok(
    label: '먹',
    base: Color(0xFF27231F),
    motif: Color(0xFFF1E5CB),
    accent: Color(0xFFD6A845),
    ink: Color(0xFF27231F),
    season: BoothSeason.newYear,
  ),
  gold(
    label: '금빛',
    base: Color(0xFFDDB04C),
    motif: Color(0xFF8A1A24),
    accent: Color(0xFFFFF5DE),
    ink: Color(0xFF7A4E0E),
    season: BoothSeason.newYear,
  ),
  red(
    label: '레드',
    base: Color(0xFFB4232C),
    motif: Color(0xFFF4ECDC),
    accent: Color(0xFF2D5A40),
    ink: Color(0xFFA11F29),
    season: BoothSeason.christmas,
  ),
  ivory(
    label: '아이보리',
    base: Color(0xFFF2EADB),
    motif: Color(0xFFB4232C),
    accent: Color(0xFF2D5A40),
    ink: Color(0xFFA11F29),
    season: BoothSeason.christmas,
  ),
  green(
    label: '포레스트 그린',
    base: Color(0xFF2D5A40),
    motif: Color(0xFFF4ECDC),
    accent: Color(0xFFB4232C),
    ink: Color(0xFF24513A),
    season: BoothSeason.christmas,
  ),
  navy(
    label: '네이비',
    base: Color(0xFF1F2B4B),
    motif: Color(0xFFF4ECDC),
    accent: Color(0xFFB4232C),
    ink: Color(0xFF1F2B4B),
    season: BoothSeason.christmas,
  ),
  burgundy(
    label: '버건디',
    base: Color(0xFF6B1D2C),
    motif: Color(0xFFF1E2C6),
    accent: Color(0xFFC9A25A),
    ink: Color(0xFF6B1D2C),
    season: BoothSeason.christmas,
  );

  const BoothPalette({
    required this.label,
    required this.base,
    required this.motif,
    required this.accent,
    required this.ink,
    required this.season,
  });

  final String label;
  final Color base;
  final Color motif;
  final Color accent;
  final Color ink;
  final BoothSeason season;

  static final List<BoothPalette> newYear = List.unmodifiable(
      values.where((p) => p.season == BoothSeason.newYear));
  static final List<BoothPalette> christmas = List.unmodifiable(
      values.where((p) => p.season == BoothSeason.christmas));
}

/// [area]를 [pattern]으로 채운다. [unit]은 무늬 크기 배율(1이면 1200px 폭 스트립 기준).
void paintPattern(
    Canvas canvas, Rect area, BoothPattern pattern, BoothPalette palette,
    {double unit = 1}) {
  canvas.save();
  canvas.clipRect(area);
  switch (pattern) {
    case BoothPattern.fireworks ||
          BoothPattern.sunrise ||
          BoothPattern.pouch ||
          BoothPattern.cloud ||
          BoothPattern.confetti ||
          BoothPattern.year:
      paintNewYearPattern(canvas, area, pattern, palette, unit);
    case BoothPattern.nordic:
      _nordic(canvas, area, palette, unit);
    case BoothPattern.dots:
      _dots(canvas, area, palette, unit);
    case BoothPattern.candy:
      _candy(canvas, area, palette, unit);
    case BoothPattern.tartan:
      _tartan(canvas, area, palette, unit);
    case BoothPattern.snowflake:
      _snowflakes(canvas, area, palette, unit);
    case BoothPattern.trees:
      _trees(canvas, area, palette, unit);
    case BoothPattern.hearts:
      _hearts(canvas, area, palette, unit);
    case BoothPattern.snowman:
      paintSnowmanPattern(canvas, area, palette, unit);
    case BoothPattern.mongle:
      paintMonglePattern(canvas, area, palette, unit);
    case BoothPattern.crayon:
      paintCrayonPattern(canvas, area, palette, unit);
  }
  canvas.restore();
}

Color _shade(Color c, double k) =>
    Color.from(alpha: c.a, red: c.r * k, green: c.g * k, blue: c.b * k);

Color _tint(Color c, double t) => Color.lerp(c, const Color(0xFFFFFFFF), t)!;

double _luminance(Color c) => c.computeLuminance();

double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

// ── 니트

/// 니트 코 하나의 크기(1200px 기준).
const double knitStitchWidth = 26;
const double knitStitchHeight = 22;

/// 니트 코를 색별로 모아 그린다. [colorAt]이 (줄, 코) 위치의 색 번호를 돌려주고
/// [colors]가 그 번호의 색이다. 코 사이 그늘은 바탕색을 어둡게 깔아 낸다.
void paintKnit(Canvas canvas, Rect area, List<Color> colors,
    int Function(int row, int col) colorAt,
    {double unit = 1, Color? gap}) {
  final sw = knitStitchWidth * unit;
  final sh = knitStitchHeight * unit;
  canvas.drawRect(area, Paint()..color = gap ?? _shade(colors.first, 0.72));
  final legs = [for (final _ in colors) Path()];
  final lights = [for (final _ in colors) Path()];
  final rows = (area.height / sh).ceil() + 1;
  final cols = (area.width / sw).ceil() + 1;
  for (var r = -1; r < rows; r++) {
    final y = area.top + r * sh;
    for (var c = 0; c < cols; c++) {
      final x = area.left + c * sw;
      final i = colorAt(r < 0 ? 0 : r, c);
      _stitch(legs[i], lights[i], x, y, sw, sh);
    }
  }
  for (var i = 0; i < colors.length; i++) {
    canvas.drawPath(legs[i], Paint()..color = colors[i]);
    canvas.drawPath(lights[i],
        Paint()..color = _tint(colors[i], 0.22).withValues(alpha: 0.6));
  }
}

/// V자 코 하나: 위 양끝에서 아래 가운데로 모이는 잎 모양 두 가닥.
void _stitch(Path legs, Path lights, double x, double y, double sw, double sh) {
  final bottom = Offset(x + sw / 2, y + sh * 1.18);
  for (final side in const [-1.0, 1.0]) {
    final top = Offset(x + sw / 2 + side * sw * 0.44, y + sh * 0.02);
    _leaf(legs, top, bottom, sw * 0.24);
    // 가닥 위쪽에 가는 하이라이트(실의 결).
    _leaf(lights, Offset.lerp(top, bottom, 0.08)!,
        Offset.lerp(top, bottom, 0.62)!, sw * 0.07);
  }
}

void _leaf(Path p, Offset a, Offset b, double half) {
  final d = b - a;
  final n = Offset(-d.dy, d.dx) / d.distance * half;
  final q1 = a + d * 0.22, q2 = a + d * 0.78;
  p
    ..moveTo(a.dx, a.dy)
    ..cubicTo(
        q1.dx + n.dx, q1.dy + n.dy, q2.dx + n.dx, q2.dy + n.dy, b.dx, b.dy)
    ..cubicTo(
        q2.dx - n.dx, q2.dy - n.dy, q1.dx - n.dx, q1.dy - n.dy, a.dx, a.dy)
    ..close();
}

// 노르딕 무늬(X가 무늬 코). 일반적인 겨울 니트 모티프를 직접 짰다.
const _star = [
  '....X....',
  '.X..X..X.',
  '..X.X.X..',
  '...XXX...',
  'XXXX.XXXX',
  '...XXX...',
  '..X.X.X..',
  '.X..X..X.',
  '....X....',
];
const _tree = [
  '....X....',
  '...XXX...',
  '..XXXXX..',
  '....X....',
  '..XXXXX..',
  '.XXXXXXX.',
  'XXXXXXXXX',
  '....X....',
];
const _diamond = ['.X.', 'XXX', '.X.'];

bool _on(List<String> m, int r, int c) =>
    r >= 0 && r < m.length && c >= 0 && c < m[r].length && m[r][c] == 'X';

/// 노르딕 니트 한 주기(40줄): 지그재그 띠 → 점 → 눈꽃별 → 점 → 지그재그 띠 → 트리.
/// 0 바탕, 1 무늬, 2 보조(띠 바탕), 3 띠 안 지그재그.
int nordicStitch(int row, int col) {
  final r = row % 40;
  int zig(int rr) {
    if (rr == 0 || rr == 5) return 2;
    final k = col % 6;
    final hit = switch (rr) {
      1 => k == 0,
      2 => k == 1 || k == 5,
      3 => k == 2 || k == 4,
      _ => k == 3,
    };
    return hit ? 3 : 2;
  }

  if (r >= 2 && r <= 7) return zig(r - 2);
  if (r >= 23 && r <= 28) return zig(28 - r);
  if (r == 9 || r == 21) return col % 4 == 2 ? 1 : 0;
  if (r >= 11 && r <= 19) {
    final k = col % 16;
    if (_on(_star, r - 11, k - 4)) return 1;
    if (_on(_diamond, r - 14, (k + 1) % 16)) return 1;
    return 0;
  }
  if (r >= 31 && r <= 38) {
    // 트리는 줄마다 반 칸씩 엇갈리지 않고 12코 간격으로 선다.
    return _on(_tree, r - 31, col % 12 - 1) ? 1 : 0;
  }
  return 0;
}

void _nordic(Canvas canvas, Rect area, BoothPalette p, double unit) {
  // 띠 안 지그재그는 띠 바탕(보조색)과 더 잘 구분되는 쪽(바탕/무늬)으로 뜬다.
  final zig = _contrast(p.motif, p.accent) >= _contrast(p.base, p.accent)
      ? p.motif
      : p.base;
  paintKnit(canvas, area, [p.base, p.motif, p.accent, zig], nordicStitch,
      unit: unit);
}

// ── 인쇄 무늬(종이·천 느낌의 평면 무늬)

void _dots(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final gap = 44 * unit;
  final r = 6 * unit;
  final paint = Paint()..color = p.motif;
  var row = 0;
  for (var y = area.top + gap / 2; y < area.bottom + gap; y += gap, row++) {
    final shift = row.isOdd ? gap / 2 : 0;
    for (var x = area.left + gap / 2 - shift; x < area.right + gap; x += gap) {
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }
}

void _candy(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final period = 84 * unit;
  final wide = 30 * unit;
  final thin = 6 * unit;
  final span = area.width + area.height;
  canvas.save();
  canvas.translate(area.left, area.top);
  // 45도 사선: 띠를 세로로 그리고 돌린다.
  canvas.rotate(-math.pi / 4);
  final motif = Paint()..color = p.motif;
  final accent = Paint()..color = p.accent;
  for (var x = -span; x < span; x += period) {
    canvas.drawRect(Rect.fromLTWH(x, -span, wide, span * 2), motif);
    canvas.drawRect(
        Rect.fromLTWH(
            x + wide + (period - wide - thin) / 2, -span, thin, span * 2),
        accent);
  }
  canvas.restore();
}

void _tartan(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final period = 128 * unit;
  final band = 44 * unit;
  final line = 4 * unit;
  final accent = Paint()..color = p.accent.withValues(alpha: 0.55);
  final dark = Paint()..color = const Color(0x24000000);
  final motif = Paint()..color = p.motif;
  for (var x = area.left; x < area.right + period; x += period) {
    canvas.drawRect(Rect.fromLTWH(x, area.top, band, area.height), accent);
    canvas.drawRect(
        Rect.fromLTWH(
            x + band + period * 0.18, area.top, band * 0.4, area.height),
        dark);
  }
  for (var y = area.top; y < area.bottom + period; y += period) {
    canvas.drawRect(Rect.fromLTWH(area.left, y, area.width, band), accent);
    canvas.drawRect(
        Rect.fromLTWH(
            area.left, y + band + period * 0.18, area.width, band * 0.4),
        dark);
  }
  for (var x = area.left; x < area.right + period; x += period) {
    canvas.drawRect(
        Rect.fromLTWH(x + band / 2 - line / 2, area.top, line, area.height),
        motif);
    canvas.drawRect(
        Rect.fromLTWH(
            x + band + period * 0.55, area.top, line / 2, area.height),
        motif);
  }
  for (var y = area.top; y < area.bottom + period; y += period) {
    canvas.drawRect(
        Rect.fromLTWH(area.left, y + band / 2 - line / 2, area.width, line),
        motif);
    canvas.drawRect(
        Rect.fromLTWH(
            area.left, y + band + period * 0.55, area.width, line / 2),
        motif);
  }
}

/// 칸 번호로 정하는 0..1 값(무늬 자리를 조금씩 흔드는 데 쓴다. 매번 같은 값).
double _hash(int a, int b, int salt) {
  var h = a * 374761393 + b * 668265263 + salt * 2147483647;
  h = (h ^ (h >> 13)) * 1274126177;
  h = h ^ (h >> 16);
  return (h & 0xFFFF) / 0xFFFF;
}

void _snowflakes(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final gap = 112 * unit;
  final dot = Paint()..color = p.motif.withValues(alpha: 0.7);
  var row = 0;
  for (var y = area.top + gap / 2; y < area.bottom + gap; y += gap, row++) {
    final shift = row.isOdd ? gap / 2 : 0;
    var col = 0;
    for (var x = area.left + gap / 2 - shift;
        x < area.right + gap;
        x += gap, col++) {
      final jx = (_hash(row, col, 1) - 0.5) * gap * 0.25;
      final jy = (_hash(row, col, 2) - 0.5) * gap * 0.25;
      final r = (18 + 8 * _hash(row, col, 3)) * unit;
      snowflake(canvas, Offset(x + jx, y + jy), r, p.motif, _hash(row, col, 4));
      canvas.drawCircle(Offset(x + gap / 2, y + gap * 0.1), 3.2 * unit, dot);
    }
  }
}

void _trees(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final gx = 104 * unit, gy = 118 * unit;
  final tree = Paint()..color = p.motif;
  final trim = Paint()..color = p.accent;
  var row = 0;
  for (var y = area.top + gy * 0.2; y < area.bottom + gy; y += gy, row++) {
    final shift = row.isOdd ? gx / 2 : 0;
    for (var x = area.left + gx / 2 - shift; x < area.right + gx; x += gx) {
      final w = 46 * unit, h = 70 * unit;
      final path = Path();
      // 3단 전나무.
      for (var t = 0; t < 3; t++) {
        final top = y + t * h * 0.24;
        final half = w * (0.3 + t * 0.2) / 2 * 1.6;
        path
          ..moveTo(x, top)
          ..lineTo(x + half, top + h * 0.36)
          ..lineTo(x - half, top + h * 0.36)
          ..close();
      }
      canvas.drawPath(path, tree);
      canvas.drawRect(
          Rect.fromLTWH(x - w * 0.08, y + h * 0.84, w * 0.16, h * 0.16), tree);
      canvas.drawCircle(Offset(x, y - 3 * unit), 4.5 * unit, trim);
      canvas.drawCircle(Offset(x - w * 0.28, y + h * 0.62), 3.2 * unit, trim);
      canvas.drawCircle(Offset(x + w * 0.24, y + h * 0.42), 3.2 * unit, trim);
    }
  }
}

void _hearts(Canvas canvas, Rect area, BoothPalette p, double unit) {
  canvas.drawRect(area, Paint()..color = p.base);
  final gx = 86 * unit, gy = 78 * unit;
  final heart = Paint()..color = p.motif;
  final dot = Paint()..color = p.accent;
  var row = 0;
  for (var y = area.top + gy / 2; y < area.bottom + gy; y += gy, row++) {
    final shift = row.isOdd ? gx / 2 : 0;
    for (var x = area.left + gx / 2 - shift; x < area.right + gx; x += gx) {
      canvas.drawPath(heartPath(Offset(x, y), 34 * unit), heart);
      canvas.drawCircle(Offset(x + gx / 2, y), 3 * unit, dot);
    }
  }
}

/// 가운데 [c], 폭 [w]인 하트.
Path heartPath(Offset c, double w) {
  final h = w * 0.9;
  final top = c.dy - h * 0.32;
  return Path()
    ..moveTo(c.dx, c.dy + h * 0.5)
    ..cubicTo(c.dx - w * 0.62, c.dy + h * 0.02, c.dx - w * 0.5, top - h * 0.3,
        c.dx, top)
    ..cubicTo(c.dx + w * 0.5, top - h * 0.3, c.dx + w * 0.62, c.dy + h * 0.02,
        c.dx, c.dy + h * 0.5)
    ..close();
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
