import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'frame_decor.dart';

/// 크리스마스 프레임 3종. 장식은 [paintStrip]이 캔버스에 직접 그린다.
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
  );

  const XmasFrame({
    required this.label,
    required this.background,
    required this.backgroundLow,
    required this.ink,
    required this.subInk,
    required this.cellLine,
    required this.placeholder,
  });

  final String label;
  final Color background;
  final Color backgroundLow;
  final Color ink;
  final Color subInk;
  final Color cellLine;
  final Color placeholder;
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
      fontFamily: fontFamily);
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

/// 1200x3600 좌표계로 스트립을 그린다. [shots]가 없으면 빈 칸(프레임 고르기 미리보기).
void paintStrip(
  Canvas canvas, {
  required XmasFrame frame,
  required DateTime date,
  List<ui.Image>? shots,
  bool mirror = false,
  String? fontFamily,
}) {
  const full = Rect.fromLTWH(0, 0, StripLayout.width, StripLayout.height);
  canvas.drawRect(
    full,
    Paint()
      ..shader = ui.Gradient.linear(full.topCenter, full.bottomCenter,
          [frame.background, frame.backgroundLow]),
  );
  paintBackdrop(canvas, frame);

  for (var i = 0; i < 4; i++) {
    final cell = StripLayout.cells[i];
    final rrect = RRect.fromRectAndRadius(
        cell, const Radius.circular(StripLayout.cellRadius));
    canvas.save();
    canvas.clipRRect(rrect);
    final shot = shots?[i];
    if (shot == null) {
      canvas.drawRect(cell, Paint()..color = frame.placeholder);
    } else {
      final src = coverSrcRect(
          Size(shot.width.toDouble(), shot.height.toDouble()), cell.size);
      if (mirror) {
        canvas.translate(cell.center.dx, 0);
        canvas.scale(-1, 1);
        canvas.translate(-cell.center.dx, 0);
      }
      canvas.drawImageRect(
          shot, src, cell, Paint()..filterQuality = FilterQuality.high);
    }
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = frame == XmasFrame.snowWhite ? 3 : 8
        ..color = frame.cellLine,
    );
  }

  paintForeground(canvas, frame);
  _paintCaption(canvas, frame, date, fontFamily);
}

void _paintCaption(
    Canvas canvas, XmasFrame frame, DateTime date, String? fontFamily) {
  final top = StripLayout.captionTop;
  final title = _line(
      'Merry Christmas', frame.ink, 104, FontWeight.w700, fontFamily,
      letterSpacing: -2);
  final dateLine = _line(
      stripDateLabel(date), frame.subInk, 42, FontWeight.w500, fontFamily,
      letterSpacing: 4);
  final brand = _line('gossiplog', frame.subInk.withValues(alpha: 0.8), 30,
      FontWeight.w500, fontFamily,
      letterSpacing: 1);

  const cx = StripLayout.width / 2;
  final titleY = top + 30;
  canvas.drawParagraph(title, Offset(cx - title.maxIntrinsicWidth / 2, titleY));
  final dateY = titleY + title.height - 6;
  canvas.drawParagraph(
      dateLine, Offset(cx - dateLine.maxIntrinsicWidth / 2, dateY));
  canvas.drawParagraph(brand,
      Offset(cx - brand.maxIntrinsicWidth / 2, dateY + dateLine.height + 4));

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
