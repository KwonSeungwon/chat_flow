import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show StringCharacters;

import 'frame_decor.dart';
import 'photo_filter.dart';
import 'snowfall.dart';
import 'stickers.dart';

/// 크리스마스 배경지 7종. 장식은 [paintStrip]이 캔버스에 직접 그린다.
/// 특정 캐릭터·브랜드를 흉내 내지 않은 자체 디자인이다(동물·낙서도 모두 오리지널).
enum XmasFrame {
  snowNight(
    label: '눈 오는 밤',
    background: Color(0xFF17243F),
    backgroundLow: Color(0xFF26396A),
    ink: Color(0xFFF6F8FF),
    subInk: Color(0xFFA9B8DA),
    cellLine: Color(0xFFF6F8FF),
    placeholder: Color(0xFF2E4270),
  ),
  santaRed(
    label: '산타 레드',
    background: Color(0xFFB4232C),
    backgroundLow: Color(0xFF8F1820),
    ink: Color(0xFFFFFFFF),
    subInk: Color(0xFFF7C9C6),
    cellLine: Color(0xFFFFFFFF),
    placeholder: Color(0xFFC94A50),
  ),
  snowWhite(
    label: '스노우 화이트',
    background: Color(0xFFF5F8FC),
    backgroundLow: Color(0xFFE4ECF6),
    ink: Color(0xFF1E5B3F),
    subInk: Color(0xFF7A88A6),
    cellLine: Color(0xFFD3DDEB),
    placeholder: Color(0xFFDCE5F1),
    cellLineWidth: 3,
  ),
  snowman(
    label: '눈사람',
    background: Color(0xFF9CC3E6),
    backgroundLow: Color(0xFFCFE3F4),
    ink: Color(0xFF1D3A5F),
    subInk: Color(0xFF4F6E91),
    cellLine: Color(0xFFFFFFFF),
    placeholder: Color(0xFFB7D3EC),
  ),
  heart(
    label: '하트',
    background: Color(0xFFF9C9D6),
    backgroundLow: Color(0xFFF4AFC3),
    ink: Color(0xFF8A1538),
    subInk: Color(0xFF9B2F50),
    cellLine: Color(0xFFFFFFFF),
    placeholder: Color(0xFFF7D7E0),
  ),
  mongle(
    label: '몽글 친구들',
    background: Color(0xFFDCD3F2),
    backgroundLow: Color(0xFFEEE8FA),
    ink: Color(0xFF4B3B78),
    subInk: Color(0xFF6E5E9C),
    cellLine: Color(0xFFFFFFFF),
    placeholder: Color(0xFFE6DFF6),
    cellLineWidth: 10,
  ),
  crayon(
    label: '크레용 낙서',
    background: Color(0xFFFFF3C4),
    backgroundLow: Color(0xFFFFEBA6),
    ink: Color(0xFF1E3F8F),
    subInk: Color(0xFF7B5317),
    cellLine: Color(0xFF1E3F8F),
    placeholder: Color(0xFFFBE7A1),
    // 칸 테두리는 크레용 선으로 장식에서 따로 그린다.
    cellLineWidth: 0,
  );

  const XmasFrame({
    required this.label,
    required this.background,
    required this.backgroundLow,
    required this.ink,
    required this.subInk,
    required this.cellLine,
    required this.placeholder,
    this.cellLineWidth = 8,
  });

  final String label;
  final Color background;
  final Color backgroundLow;
  final Color ink;
  final Color subInk;
  final Color cellLine;
  final Color placeholder;

  /// 칸 테두리 굵기. 0이면 테두리를 그리지 않는다.
  final double cellLineWidth;
}

/// 결과 화면에서 바꿀 수 있는 꾸미기 값. 바꾸면 같은 원본으로 다시 합성한다.
@immutable
class StripStyle {
  const StripStyle({
    this.frame = XmasFrame.snowNight,
    this.caption = defaultCaption,
    this.filter = PhotoFilter.original,
    this.snowSeed,
    this.stickers = const [],
    this.backdrop,
  });

  /// 배경지. [backdrop]이 있으면 그 이미지가 배경지를 대신한다.
  final XmasFrame frame;
  final String caption;
  final PhotoFilter filter;

  /// 칸 위에 뿌리는 눈의 시드. null이면 눈을 뿌리지 않는다.
  final int? snowSeed;

  /// 칸 위 스티커(칸 좌표).
  final List<PlacedSticker> stickers;

  /// 내 이미지 배경지. 사용자가 기기에서 고른 이미지를 스트립 전체에 cover로 깐다.
  final ui.Image? backdrop;

  /// 화면 바탕용: 스티커만 뺀 같은 꾸미기.
  StripStyle withoutStickers() => StripStyle(
      frame: frame,
      caption: caption,
      filter: filter,
      snowSeed: snowSeed,
      backdrop: backdrop);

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
      return StripStyle(
          frame: frame,
          caption: caption,
          filter: filter,
          snowSeed: snowSeed,
          stickers: [
            for (final s in stickers)
              if (s.image case final img?) s.withImage(hold(img)) else s
          ],
          backdrop: backdrop == null ? null : hold(backdrop!));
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
      other.frame == frame &&
      other.caption == caption &&
      other.filter == filter &&
      other.snowSeed == snowSeed &&
      listEquals(other.stickers, stickers) &&
      identical(other.backdrop, backdrop);

  @override
  int get hashCode => Object.hash(
      frame, caption, filter, snowSeed, Object.hashAll(stickers), backdrop);
}

/// 1200x3600 스트립 안의 칸 배치. 칸은 4:3 가로(둘이 나란히 서는 구도).
class StripLayout {
  StripLayout._();

  static const double width = 1200;
  static const double height = 3600;
  static const double cellAspect = 4 / 3;
  static const double _side = 90;
  static const double _top = 120;
  static const double _gap = 30;
  static const double _cellW = width - _side * 2;
  static const double _cellH = _cellW / cellAspect;
  static const double cellRadius = 18;

  static final List<Rect> cells = List.unmodifiable([
    for (var i = 0; i < 4; i++)
      Rect.fromLTWH(_side, _top + i * (_cellH + _gap), _cellW, _cellH),
  ]);

  /// 마지막 칸 아래, 문구가 들어가는 띠의 위쪽 경계.
  static double get captionTop => cells.last.bottom;

  /// 하단 문구 한 줄의 최대 폭. 양옆 장식(문구 끝에서 86px 밖, 반폭 약 60px)이
  /// 스트립 안에 남도록 1200에서 양쪽 180씩 뺀다.
  static const double captionMaxWidth = 840;
}

const defaultCaption = 'Merry Christmas';

// 내 이미지 배경지. 이미지가 밝든 어둡든 문구가 읽히게 하단에 반투명 남색 판(눈 오는 밤
// 톤)을 깔고 흰 글자를 올린다. 판은 흰 이미지 위에서도 글자 대비 4.5:1을 넘긴다.
const myBackdropPanel = Color(0xBF17243F);
const myBackdropInk = Color(0xFFFFFFFF);
const myBackdropSubInk = Color(0xFFD3DCEF);
const myBackdropCellLine = Color(0xFFFFFFFF);
const _myBackdropPlaceholder = Color(0x59FFFFFF);

/// 하단 문구 글자 수 상한(grapheme 기준, 이모지 묶음은 한 글자).
const captionMaxChars = 20;

const double captionBaseFontSize = 104;
const double _captionMinFontSize = 36;
const double _captionLetterSpacing = -2;

/// 사용자가 입력한 문구를 다듬는다. 비면 기본 문구, 길면 [captionMaxChars]에서 자른다.
String normalizeCaption(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return defaultCaption;
  return t.characters.take(captionMaxChars).toString();
}

/// [text]를 [size]로 한 줄에 그렸을 때의 폭.
double captionWidth(String text, double size, {String? fontFamily}) {
  final p = _line(
      text, const Color(0xFF000000), size, FontWeight.w700, fontFamily,
      letterSpacing: _captionLetterSpacing);
  return p.maxIntrinsicWidth;
}

/// 문구가 [StripLayout.captionMaxWidth]를 넘지 않는 가장 큰 글자 크기(기본 104).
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

/// 네 장을 [frame]으로 합성해 1200x3600 PNG 바이트를 돌려준다.
/// [mirror]면 각 칸 안에서 사진을 좌우로 뒤집는다(셀카 미리보기와 같은 방향).
Future<Uint8List> composeStrip(
  List<ui.Image> shots,
  XmasFrame frame,
  DateTime date, {
  bool mirror = false,
  String? fontFamily,
  String caption = defaultCaption,
  PhotoFilter filter = PhotoFilter.original,
  int? snowSeed,
  List<PlacedSticker> stickers = const [],
  ui.Image? backdrop,
}) async {
  if (shots.length != 4) {
    throw ArgumentError.value(shots.length, 'shots', '사진은 네 장이어야 합니다');
  }
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder,
      const Rect.fromLTWH(0, 0, StripLayout.width, StripLayout.height));
  paintStrip(canvas,
      frame: frame,
      date: date,
      shots: shots,
      mirror: mirror,
      fontFamily: fontFamily,
      caption: caption,
      filter: filter,
      snowSeed: snowSeed,
      stickers: stickers,
      backdrop: backdrop);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
      StripLayout.width.toInt(), StripLayout.height.toInt());
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// 1200x3600 좌표계로 스트립을 그린다. [shots]가 없으면 빈 칸(배경지 썸네일).
/// [backdrop]이 있으면 [frame]의 배경·장식 대신 그 이미지를 깔고 흰 테두리·문구 판을 쓴다.
void paintStrip(
  Canvas canvas, {
  required XmasFrame frame,
  required DateTime date,
  List<ui.Image>? shots,
  bool mirror = false,
  String? fontFamily,
  String caption = defaultCaption,
  PhotoFilter filter = PhotoFilter.original,
  int? snowSeed,
  List<PlacedSticker> stickers = const [],
  ui.Image? backdrop,
}) {
  const full = Rect.fromLTWH(0, 0, StripLayout.width, StripLayout.height);
  if (backdrop != null) {
    final size = Size(backdrop.width.toDouble(), backdrop.height.toDouble());
    canvas.drawImageRect(backdrop, coverSrcRect(size, full.size), full,
        Paint()..filterQuality = FilterQuality.medium);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(110, StripLayout.captionTop + 18,
                StripLayout.width - 110, StripLayout.height - 22),
            const Radius.circular(40)),
        Paint()..color = myBackdropPanel);
  } else {
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.linear(full.topCenter, full.bottomCenter,
            [frame.background, frame.backgroundLow]),
    );
    paintBackdrop(canvas, frame);
  }
  final placeholder =
      backdrop != null ? _myBackdropPlaceholder : frame.placeholder;
  final cellLine = backdrop != null ? myBackdropCellLine : frame.cellLine;
  final cellLineWidth = backdrop != null ? 8.0 : frame.cellLineWidth;

  for (var i = 0; i < 4; i++) {
    final cell = StripLayout.cells[i];
    final rrect = RRect.fromRectAndRadius(
        cell, const Radius.circular(StripLayout.cellRadius));
    canvas.save();
    canvas.clipRRect(rrect);
    final shot = shots?[i];
    if (shot == null) {
      canvas.drawRect(cell, Paint()..color = placeholder);
    } else {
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
            ..colorFilter = filter.colorFilter);
    }
    canvas.restore();
    // 칸 위 눈은 사진의 좌우 반전과 상관없이 화면에 보이는 방향으로 그린다.
    if (shot != null && snowSeed != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      paintCellSnow(canvas, cell, snowSeed, i);
      canvas.restore();
    }
    if (cellLineWidth > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cellLineWidth
          ..color = cellLine,
      );
    }
  }

  if (backdrop == null) paintForeground(canvas, frame);
  // 스티커는 칸 테두리·장식보다 위에 칸으로 잘라 그린다. 화면은 바탕 PNG 위에
  // 스티커를 덮어 그리므로 저장본도 같은 순서여야 한다.
  if (shots != null && stickers.isNotEmpty) {
    for (var i = 0; i < 4; i++) {
      final cell = StripLayout.cells[i];
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(
          cell, const Radius.circular(StripLayout.cellRadius)));
      for (final s in stickers) {
        if (s.cell == i) paintPlacedSticker(canvas, s, cell);
      }
      canvas.restore();
    }
  }
  _paintCaption(canvas, backdrop == null ? frame : null, date, fontFamily,
      normalizeCaption(caption));
}

/// [frame]이 null이면 내 이미지 배경지(판 위 흰 글자, 장식 없음).
void _paintCaption(Canvas canvas, XmasFrame? frame, DateTime date,
    String? fontFamily, String caption) {
  final top = StripLayout.captionTop;
  final ink = frame?.ink ?? myBackdropInk;
  final subInk = frame?.subInk ?? myBackdropSubInk;
  final size = captionFontSize(caption, fontFamily: fontFamily);
  final title = _line(caption, ink, size, FontWeight.w700, fontFamily,
      letterSpacing: _captionLetterSpacing);
  final dateLine = _line(
      stripDateLabel(date), subInk, 42, FontWeight.w500, fontFamily,
      letterSpacing: 4);
  final brand = _line('gossiplog', subInk.withValues(alpha: 0.8), 30,
      FontWeight.w500, fontFamily,
      letterSpacing: 1);

  const cx = StripLayout.width / 2;
  // 글자를 줄여도 날짜·gossiplog 자리는 그대로 두고, 문구는 원래 줄 높이 안에서 가운데에 놓는다.
  final slotHeight = title.height * captionBaseFontSize / size;
  final titleY = top + 30 + (slotHeight - title.height) / 2;
  canvas.drawParagraph(title, Offset(cx - title.maxIntrinsicWidth / 2, titleY));
  final dateY = top + 30 + slotHeight - 6;
  canvas.drawParagraph(
      dateLine, Offset(cx - dateLine.maxIntrinsicWidth / 2, dateY));
  canvas.drawParagraph(brand,
      Offset(cx - brand.maxIntrinsicWidth / 2, dateY + dateLine.height + 4));

  if (frame == null) return;
  paintCaptionAccents(
      canvas,
      frame,
      Rect.fromLTWH(cx - title.maxIntrinsicWidth / 2, titleY,
          title.maxIntrinsicWidth, title.height));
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
  final p = builder.build()
    ..layout(const ui.ParagraphConstraints(width: StripLayout.width));
  // 가운데 정렬 계산이 쉬도록 글자 폭에 맞춰 다시 배치한다.
  return p..layout(ui.ParagraphConstraints(width: p.maxIntrinsicWidth + 1));
}
