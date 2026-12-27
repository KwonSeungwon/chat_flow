import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show StringCharacters;

import 'knit_patterns.dart';
import 'photo_filter.dart';
import 'snowfall.dart';
import 'stickers.dart';

/// 결과 화면에서 바꿀 수 있는 꾸미기 값. 바꾸면 같은 원본으로 다시 합성한다.
@immutable
class StripStyle {
  const StripStyle({
    this.pattern = BoothPattern.fireworks,
    this.palette = BoothPalette.midnight,
    this.format = StripFormat.story,
    this.caption = defaultCaption,
    this.memo = '',
    this.filter = PhotoFilter.original,
    this.effectSeed,
    this.effect = BoothEffect.sparkle,
    this.stickers = const [],
    this.backdrop,
  });

  /// 배경지 패턴과 색. [backdrop]이 있으면 그 이미지가 패턴을 대신한다.
  final BoothPattern pattern;
  final BoothPalette palette;

  /// 저장 형식(스토리·한 줄·두 줄).
  final StripFormat format;
  final String caption;

  /// 문구 아래 한 줄 메모. 비면 촬영 날짜.
  final String memo;
  final PhotoFilter filter;

  /// 칸 위에 뿌리는 효과([effect])의 시드. null이면 아무것도 뿌리지 않는다.
  final int? effectSeed;

  /// 칸 위에 뿌리는 효과(반짝이·눈).
  final BoothEffect effect;

  /// 칸 위 스티커(칸 좌표).
  final List<PlacedSticker> stickers;

  /// 내 이미지 배경지. 사용자가 기기에서 고른 이미지를 패턴 대신 캔버스 전체에 cover로 깐다.
  final ui.Image? backdrop;

  StripStyle _copy({List<PlacedSticker>? stickers, ui.Image? backdrop}) =>
      StripStyle(
          pattern: pattern,
          palette: palette,
          format: format,
          caption: caption,
          memo: memo,
          filter: filter,
          effectSeed: effectSeed,
          effect: effect,
          stickers: stickers ?? this.stickers,
          backdrop: backdrop ?? this.backdrop);

  /// 화면 바탕용: 스티커만 뺀 같은 꾸미기.
  StripStyle withoutStickers() => _copy(stickers: const []);

  /// 내 이미지를 clone한 같은 꾸미기. 합성이 끝나기 전에 화면이 원본을 놓아줘도
  /// 합성은 이 핸들로 끝까지 그린다. 다 쓰면 [disposeImages]로 놓아준다.
  /// 도중에 이미 놓인 이미지를 만나면 앞서 만든 clone을 놓아주고 다시 던진다.
  StripStyle withClonedImages() {
    final made = <ui.Image>[];
    ui.Image hold(ui.Image img) {
      final c = img.clone();
      made.add(c);
      return c;
    }

    try {
      return _copy(stickers: [
        for (final s in stickers)
          if (s.image case final img?) s.withImage(hold(img)) else s
      ], backdrop: backdrop == null ? null : hold(backdrop!));
    } catch (_) {
      for (final i in made) {
        i.dispose();
      }
      rethrow;
    }
  }

  void disposeImages() {
    for (final s in stickers) {
      s.image?.dispose();
    }
    backdrop?.dispose();
  }

  @override
  bool operator ==(Object other) =>
      other is StripStyle &&
      other.pattern == pattern &&
      other.palette == palette &&
      other.format == format &&
      other.caption == caption &&
      other.memo == memo &&
      other.filter == filter &&
      other.effectSeed == effectSeed &&
      other.effect == effect &&
      listEquals(other.stickers, stickers) &&
      identical(other.backdrop, backdrop);

  @override
  int get hashCode => Object.hash(pattern, palette, format, caption, memo,
      filter, effectSeed, effect, Object.hashAll(stickers), backdrop);
}

/// 종이 한 장을 출력 캔버스에 놓는 자리: [origin]에 [scale]배로.
@immutable
class PaperPlacement {
  const PaperPlacement(this.origin, this.scale);
  final Offset origin;
  final double scale;

  Offset mapPoint(Offset p) => origin + p * scale;
  Rect map(Rect r) =>
      Rect.fromPoints(mapPoint(r.topLeft), mapPoint(r.bottomRight));
  Rect get paper => map(StripLayout.paper);
}

/// 저장 형식. 배경(패턴 또는 내 이미지) 위에 그림자 진 종이 스트립을 놓는다.
enum StripFormat {
  /// 인스타그램 스토리 9:16. 가운데에 종이 한 장.
  story('스토리 9:16', Size(1080, 1920)),

  /// 세로 1:3 스트립 한 장.
  strip('한 줄', Size(1200, 3600)),

  /// 같은 스트립 두 장을 나란히. 인화해서 가운데를 잘라 나눠 갖는다.
  twin('두 줄', Size(2400, 3600));

  const StripFormat(this.label, this.size);
  final String label;
  final Size size;

  static const double _stripMarginX = 60;

  /// 이 형식에 놓이는 종이들. 첫 장이 손으로 꾸미는 장이다.
  List<PaperPlacement> get papers => switch (this) {
        story => const [
            PaperPlacement(
                Offset((1080 - StripLayout.width * _storyScale) / 2,
                    (1920 - StripLayout.height * _storyScale) / 2),
                _storyScale),
          ],
        strip => const [PaperPlacement(Offset(_stripMarginX, 60), 1)],
        twin => const [
            PaperPlacement(Offset(_stripMarginX, 60), 1),
            PaperPlacement(Offset(1200 + _stripMarginX, 60), 1),
          ],
      };

  static const double _storyScale = 1660 / StripLayout.height;

  /// 첫 장의 [i]번째 칸(출력 좌표).
  Rect cellRect(int i) => papers.first.map(StripLayout.cells[i]);
}

/// 종이 스트립 한 장의 좌표(1080x3480). 칸은 4:3 가로(둘이 나란히 서는 구도) 네 개,
/// 아래에 문구와 한 줄 메모가 들어가는 띠가 있다.
class StripLayout {
  StripLayout._();

  static const double width = 1080;
  static const double height = 3480;
  static const Rect paper = Rect.fromLTWH(0, 0, width, height);
  static const double cellAspect = 4 / 3;
  static const double _side = 46;
  static const double _top = 46;
  static const double _gap = 24;
  static const double _cellW = width - _side * 2;
  static const double _cellH = _cellW / cellAspect;
  static const double cellRadius = 14;
  static const double paperRadius = 10;

  static final List<Rect> cells = List.unmodifiable([
    for (var i = 0; i < 4; i++)
      Rect.fromLTWH(_side, _top + i * (_cellH + _gap), _cellW, _cellH),
  ]);

  /// 마지막 칸 아래, 문구가 들어가는 띠의 위쪽 경계.
  static double get captionTop => cells.last.bottom;

  /// 하단 문구 한 줄의 최대 폭(기울인 글씨가 기울어진 만큼 여유를 둔다).
  static const double captionMaxWidth = 820;
}

const defaultCaption = '새해 복 많이 받으세요';

/// 종이 색과 그 위 메모·로고 색. 문구는 [BoothPalette.ink]로 쓴다.
const paperColor = Color(0xFFFFFDF8);
const memoInk = Color(0xFF6B5B50);
const brandInk = Color(0xFF8C7F74);
const _placeholder = Color(0xFFEFE7DA);

/// 하단 문구 글자 수 상한(grapheme 기준, 이모지 묶음은 한 글자).
const captionMaxChars = 20;

/// 한 줄 메모 글자 수 상한.
const memoMaxChars = 20;

const double captionBaseFontSize = 100;
const double _captionMinFontSize = 36;
const double _captionLetterSpacing = -1;

/// 문구를 손글씨처럼 기울이는 정도(x += skew * y).
const double captionSkew = -0.2;

/// 사용자가 입력한 문구를 다듬는다. 비면 기본 문구, 길면 [captionMaxChars]에서 자른다.
String normalizeCaption(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return defaultCaption;
  return t.characters.take(captionMaxChars).toString();
}

/// 한 줄 메모를 다듬는다. 비면 촬영 날짜(YYYY.MM.DD), 길면 [memoMaxChars]에서 자른다.
String normalizeMemo(String raw, DateTime date) {
  final t = raw.trim();
  if (t.isEmpty) return stripDateLabel(date);
  return t.characters.take(memoMaxChars).toString();
}

/// [text]를 [size]로 한 줄에 그렸을 때의 폭.
double captionWidth(String text, double size, {String? fontFamily}) {
  final p = _line(
      text, const Color(0xFF000000), size, FontWeight.w700, fontFamily,
      letterSpacing: _captionLetterSpacing);
  return p.maxIntrinsicWidth;
}

/// 문구가 [StripLayout.captionMaxWidth]를 넘지 않는 가장 큰 글자 크기.
double captionFontSize(String text, {String? fontFamily}) {
  final base = captionWidth(text, captionBaseFontSize, fontFamily: fontFamily);
  if (base <= StripLayout.captionMaxWidth) return captionBaseFontSize;
  var size = (captionBaseFontSize * StripLayout.captionMaxWidth / base)
      .floorToDouble();
  // 자간은 크기와 무관한 고정값이라 비례 계산이 조금 어긋날 수 있어 맞을 때까지 줄인다.
  while (size > _captionMinFontSize &&
      captionWidth(text, size, fontFamily: fontFamily) >
          StripLayout.captionMaxWidth) {
    size -= 2;
  }
  return size;
}

/// [src] 원본에서 [dst] 비율로 가운데를 잘라낼 영역. 찌그러뜨리지 않고 칸을 꽉 채운다.
Rect coverSrcRect(Size src, Size dst) {
  final srcAspect = src.width / src.height;
  final dstAspect = dst.width / dst.height;
  if (srcAspect > dstAspect) {
    final w = src.height * dstAspect;
    return Rect.fromLTWH((src.width - w) / 2, 0, w, src.height);
  }
  final h = src.width / dstAspect;
  return Rect.fromLTWH(0, (src.height - h) / 2, src.width, h);
}

String stripDateLabel(DateTime d) =>
    '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// 네 장을 [style]로 합성해 [StripFormat.size] 크기 PNG 바이트를 돌려준다.
/// [mirror]면 각 칸 안에서 사진을 좌우로 뒤집는다(셀카 미리보기와 같은 방향).
Future<Uint8List> composeStrip(
  List<ui.Image> shots,
  StripStyle style,
  DateTime date, {
  bool mirror = false,
  String? fontFamily,
}) async {
  if (shots.length != 4) {
    throw ArgumentError.value(shots.length, 'shots', '사진은 네 장이어야 합니다');
  }
  final size = style.format.size;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  paintBooth(canvas, style, date,
      shots: shots, mirror: mirror, fontFamily: fontFamily);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// [StripStyle.format] 크기 캔버스에 배경과 종이 스트립을 그린다. [shots]가 없으면 빈 칸.
void paintBooth(
  Canvas canvas,
  StripStyle style,
  DateTime date, {
  List<ui.Image>? shots,
  bool mirror = false,
  String? fontFamily,
}) {
  final format = style.format;
  final full = Offset.zero & format.size;
  final backdrop = style.backdrop;
  if (backdrop != null) {
    final size = Size(backdrop.width.toDouble(), backdrop.height.toDouble());
    canvas.drawImageRect(backdrop, coverSrcRect(size, full.size), full,
        Paint()..filterQuality = FilterQuality.medium);
  } else {
    paintPattern(canvas, full, style.pattern, style.palette);
  }
  for (final place in format.papers) {
    canvas.save();
    canvas.translate(place.origin.dx, place.origin.dy);
    canvas.scale(place.scale);
    _paintPaper(canvas, style, date, shots, mirror, fontFamily);
    canvas.restore();
  }
  if (format == StripFormat.twin) _paintCutMarks(canvas, format.size);
}

/// 종이 좌표(1080x3480)로 종이 한 장을 그린다: 그림자 → 종이 → 칸 → 스티커 → 문구.
void _paintPaper(Canvas canvas, StripStyle style, DateTime date,
    List<ui.Image>? shots, bool mirror, String? fontFamily) {
  final paper = RRect.fromRectAndRadius(
      StripLayout.paper, const Radius.circular(StripLayout.paperRadius));
  // 배경 위에 놓인 종이처럼: 넓게 퍼진 그림자와 바로 아래 짙은 그림자.
  canvas.drawRRect(
      paper.shift(const Offset(0, 22)),
      Paint()
        ..color = const Color(0x52000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
  canvas.drawRRect(
      paper.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
  canvas.drawRRect(paper, Paint()..color = paperColor);
  _paperGrain(canvas);

  for (var i = 0; i < 4; i++) {
    final cell = StripLayout.cells[i];
    final rrect = RRect.fromRectAndRadius(
        cell, const Radius.circular(StripLayout.cellRadius));
    canvas.save();
    canvas.clipRRect(rrect);
    final shot = shots?[i];
    if (shot == null) {
      canvas.drawRect(cell, Paint()..color = _placeholder);
    } else {
      canvas.save();
      final src = coverSrcRect(
          Size(shot.width.toDouble(), shot.height.toDouble()), cell.size);
      if (mirror) {
        canvas.translate(cell.center.dx, 0);
        canvas.scale(-1, 1);
        canvas.translate(-cell.center.dx, 0);
      }
      canvas.drawImageRect(
          shot,
          src,
          cell,
          Paint()
            ..filterQuality = FilterQuality.high
            ..colorFilter = style.filter.colorFilter);
      canvas.restore();
      // 칸 위 효과는 사진의 좌우 반전과 상관없이 화면에 보이는 방향으로 그린다.
      if (style.effectSeed case final seed?) {
        paintCellEffect(canvas, cell, seed, i, style.effect);
      }
    }
    // 종이에 끼운 사진처럼 위쪽 안쪽에 옅은 그늘을 깐다.
    canvas.drawRect(
        Rect.fromLTWH(cell.left, cell.top, cell.width, 26),
        Paint()
          ..shader = ui.Gradient.linear(
              cell.topLeft, cell.topLeft + const Offset(0, 26), const [
            Color(0x30000000),
            Color(0x00000000),
          ]));
    canvas.restore();
    canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x243A2A24));
  }

  // 스티커는 칸 그늘·테두리보다 위에 칸으로 잘라 그린다. 화면은 바탕 PNG 위에
  // 스티커를 덮어 그리므로 저장본도 같은 순서여야 한다.
  if (shots != null && style.stickers.isNotEmpty) {
    for (var i = 0; i < 4; i++) {
      final cell = StripLayout.cells[i];
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(
          cell, const Radius.circular(StripLayout.cellRadius)));
      for (final s in style.stickers) {
        if (s.cell == i) paintPlacedSticker(canvas, s, cell);
      }
      canvas.restore();
    }
  }
  _paintCaption(canvas, style.palette.ink, normalizeCaption(style.caption),
      normalizeMemo(style.memo, date), fontFamily);
}

/// 종이 결: 시드 고정의 아주 옅은 짧은 섬유(매번 같은 그림).
void _paperGrain(Canvas canvas) {
  final rnd = math.Random(1225);
  final paint = Paint()
    ..color = const Color(0x0F8A7A66)
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 520; i++) {
    final p = Offset(rnd.nextDouble() * StripLayout.width,
        rnd.nextDouble() * StripLayout.height);
    final a = rnd.nextDouble() * math.pi;
    final l = 4 + rnd.nextDouble() * 10;
    canvas.drawLine(p, p + Offset(math.cos(a), math.sin(a)) * l, paint);
  }
}

void _paintCaption(
    Canvas canvas, Color ink, String caption, String memo, String? fontFamily) {
  final top = StripLayout.captionTop;
  final size = captionFontSize(caption, fontFamily: fontFamily);
  final title = _line(caption, ink, size, FontWeight.w700, fontFamily,
      letterSpacing: _captionLetterSpacing);
  final memoLine =
      _line(memo, memoInk, 40, FontWeight.w500, fontFamily, letterSpacing: 3);
  final brand = _line('gossiplog', brandInk, 26, FontWeight.w500, fontFamily,
      letterSpacing: 1);

  const cx = StripLayout.width / 2;
  // 글자를 줄여도 메모·로고 자리는 그대로 두고, 문구는 원래 줄 높이 안에서 가운데에 놓는다.
  final slotHeight = title.height * captionBaseFontSize / size;
  final titleY = top + 52 + (slotHeight - title.height) / 2;
  final w = title.maxIntrinsicWidth;
  // 손글씨처럼 기울이고 끝을 길게 뺀 밑줄을 긋는다(앱에 든 글꼴만 쓴다).
  canvas.save();
  canvas.translate(cx, titleY + title.height / 2);
  canvas.skew(captionSkew, 0);
  canvas.drawParagraph(title, Offset(-w / 2, -title.height / 2));
  canvas.restore();
  final lineY = titleY + title.height * 0.94;
  canvas.drawPath(
      Path()
        ..moveTo(cx - w / 2 - 6, lineY + 6)
        ..cubicTo(cx - w / 6, lineY - 4, cx + w / 4, lineY + 10,
            cx + w / 2 + 40, lineY - 10),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = ink.withValues(alpha: 0.55));
  final memoY = top + 52 + slotHeight + 30;
  canvas.drawParagraph(
      memoLine, Offset(cx - memoLine.maxIntrinsicWidth / 2, memoY));
  canvas.drawParagraph(brand,
      Offset(cx - brand.maxIntrinsicWidth / 2, memoY + memoLine.height + 8));
}

/// 두 줄 형식: 가운데 자르는 자리를 위아래 여백에 짧은 선으로 표시한다.
void _paintCutMarks(Canvas canvas, Size size) {
  final x = size.width / 2;
  for (final (y0, y1) in [(0.0, 42.0), (size.height - 42, size.height)]) {
    canvas.drawLine(
        Offset(x, y0),
        Offset(x, y1),
        Paint()
          ..strokeWidth = 6
          ..color = const Color(0xCCFFFFFF));
    canvas.drawLine(
        Offset(x, y0),
        Offset(x, y1),
        Paint()
          ..strokeWidth = 2
          ..color = const Color(0xFF3A2A24));
  }
}

ui.Paragraph _line(String text, Color color, double size, FontWeight weight,
    String? fontFamily,
    {double letterSpacing = 0}) {
  final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
    textAlign: TextAlign.center,
    maxLines: 1,
  ))
    ..pushStyle(ui.TextStyle(
      color: color,
      fontSize: size,
      fontWeight: weight,
      fontFamily: fontFamily,
      letterSpacing: letterSpacing,
    ))
    ..addText(text);
  final p = builder.build()..layout(const ui.ParagraphConstraints(width: 2400));
  // 가운데 정렬 계산이 쉬도록 글자 폭에 맞춰 다시 배치한다.
  return p..layout(ui.ParagraphConstraints(width: p.maxIntrinsicWidth + 1));
}
