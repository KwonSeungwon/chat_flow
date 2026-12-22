import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'plays.dart';

/// 네 놀거리의 작은 그림. 로비 카드와 로그인 광장 그림이 같은 소품을 쓴다.
/// 모든 소품은 120x72 좌표 상자 안에 그린다.
class PlayArt {
  PlayArt._();

  static const box = Size(120, 72);

  static const _ink = Color(0xFF3B4A6B);
  static const _butter = Color(0xFFFFE68A);
  static const _ivory = Color(0xFFF3EBDD);
  static const _knitRed = Color(0xFFB3242D);
  static const _knitRedDeep = Color(0xFF8E1B23);
  static const _gold = Color(0xFFF2C14E);

  static void poly(Canvas canvas, List<double> pts, Color color) {
    final path = Path()..moveTo(pts[0], pts[1]);
    for (var i = 2; i < pts.length; i += 2) {
      path.lineTo(pts[i], pts[i + 1]);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  static void draw(Canvas canvas, Play play, {bool dark = false}) {
    switch (play) {
      case Play.chat:
        bubbles(canvas, dark: dark);
      case Play.dungeon:
        castleScene(canvas);
      case Play.ledger:
        notebook(canvas, dark: dark);
      case Play.photobooth:
        strips(canvas);
    }
  }

  /// 말풍선 두 개: 친구 말(흰색, 점 셋)과 내 말(버터색).
  static void bubbles(Canvas canvas, {bool dark = false}) {
    final other = dark ? const Color(0xFF5A648C) : Colors.white;
    final shadow = Paint()..color = const Color(0x1A1B2440);
    final a = RRect.fromRectAndCorners(const Rect.fromLTWH(14, 10, 60, 26),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(13),
        bottomLeft: const Radius.circular(13),
        bottomRight: const Radius.circular(13));
    canvas.drawRRect(a.shift(const Offset(0, 2)), shadow);
    canvas.drawRRect(a, Paint()..color = other);
    final dot = Paint()..color = Play.chat.accent(dark ? Brightness.dark : Brightness.light);
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(Offset(32 + i * 12.0, 23), 3.2, dot);
    }
    final b = RRect.fromRectAndCorners(const Rect.fromLTWH(46, 40, 60, 24),
        topLeft: const Radius.circular(12),
        topRight: const Radius.circular(4),
        bottomLeft: const Radius.circular(12),
        bottomRight: const Radius.circular(12));
    canvas.drawRRect(b.shift(const Offset(0, 2)), shadow);
    canvas.drawRRect(b, Paint()..color = _butter);
    final line = Paint()..color = _ink.withAlpha(90);
    canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(56, 48, 40, 3.5), const Radius.circular(2)),
        line);
    canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(56, 55, 26, 3.5), const Radius.circular(2)),
        line);
  }

  /// 아이소 성 한 채. 원점 기준 폭 약 52, 높이 약 58(지붕 끝 y=-16 ~ 바닥 y=42).
  static void castle(Canvas canvas, double dx, double dy, double s,
      {Color roofL = const Color(0xFFFF7A6B), Color roofR = const Color(0xFFE85C50)}) {
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s);
    poly(canvas, [0, 10, 22, 0, 44, 10, 22, 20], const Color(0xFFFFF8EE));
    poly(canvas, [0, 10, 22, 20, 22, 42, 0, 32], const Color(0xFFF1E2CF));
    poly(canvas, [22, 20, 44, 10, 44, 32, 22, 42], const Color(0xFFE2CDB4));
    // 문
    poly(canvas, [7, 24, 15, 28, 15, 36, 7, 32], const Color(0xFFB9977A));
    poly(canvas, [-4, 10, 22, -16, 22, -2, 0, 10], roofL);
    poly(canvas, [22, -16, 48, 10, 44, 10, 22, -2], roofR);
    // 깃발
    canvas.drawRect(const Rect.fromLTWH(21.5, -26, 1.2, 11), Paint()..color = _ink);
    poly(canvas, [22.7, -26, 31, -23, 22.7, -20], _gold);
    canvas.restore();
  }

  static void castleScene(Canvas canvas) {
    canvas.drawOval(Rect.fromCenter(center: const Offset(60, 64), width: 72, height: 12),
        Paint()..color = const Color(0x22000000));
    castle(canvas, 39, 28, 0.95);
  }

  /// 장부 공책과 동전 둘. 줄마다 다른 사람 색 점이 붙는다.
  static void notebook(Canvas canvas, {bool dark = false}) {
    final paper = dark ? const Color(0xFFEDE7DA) : Colors.white;
    final green = Play.ledger.color;
    final page = RRect.fromRectAndRadius(const Rect.fromLTWH(26, 8, 60, 58), const Radius.circular(6));
    canvas.drawRRect(page.shift(const Offset(0, 2)), Paint()..color = const Color(0x1A1B2440));
    canvas.drawRRect(page, Paint()..color = paper);
    canvas.drawRRect(
        RRect.fromRectAndCorners(const Rect.fromLTWH(26, 8, 9, 58),
            topLeft: const Radius.circular(6), bottomLeft: const Radius.circular(6)),
        Paint()..color = green);
    const people = [Color(0xFF6C8CFF), Color(0xFFFF8FB1), Color(0xFF6C8CFF)];
    for (var i = 0; i < 3; i++) {
      final y = 20.0 + i * 13;
      canvas.drawCircle(Offset(44, y), 3, Paint()..color = people[i]);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(51, y - 1.8, i == 1 ? 18 : 26, 3.6),
              const Radius.circular(2)),
          Paint()..color = _ink.withAlpha(70));
    }
    void coin(Offset c) {
      canvas.drawCircle(c, 11, Paint()..color = const Color(0xFFE0A93B));
      canvas.drawCircle(c, 8, Paint()..color = _gold);
      canvas.drawRect(Rect.fromCenter(center: c, width: 2.4, height: 9),
          Paint()..color = const Color(0xFFB98222));
    }

    coin(const Offset(88, 54));
    coin(const Offset(100, 44));
  }

  /// 니트 프레임 네컷 스트립 하나. 원점 기준 30x70.
  static void strip(Canvas canvas, double dx, double dy, double angle, double s) {
    canvas.save();
    canvas.translate(dx, dy);
    canvas.rotate(angle);
    canvas.scale(s);
    final frame = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 30, 70), const Radius.circular(3));
    canvas.drawRRect(frame.shift(const Offset(1, 2)), Paint()..color = const Color(0x26000000));
    canvas.drawRRect(frame, Paint()..color = _knitRed);
    for (var i = 0; i < 4; i++) {
      final cell = Rect.fromLTWH(3.5, 3.5 + i * 15.6, 23, 13);
      canvas.drawRect(cell, Paint()..color = _ivory);
      // 얼굴 둘
      canvas.drawCircle(Offset(cell.left + 8, cell.top + 7), 3, Paint()..color = const Color(0xFFFFD9B8));
      canvas.drawCircle(Offset(cell.left + 15.5, cell.top + 7.5), 3, Paint()..color = const Color(0xFFF7C9A3));
    }
    canvas.restore();
  }

  static void strips(Canvas canvas) {
    strip(canvas, 30, 6, -0.12, 0.95);
    strip(canvas, 58, 4, 0.1, 0.95);
    _star(canvas, const Offset(16, 14), 6, _gold);
    final snow = Paint()..color = Colors.white;
    for (final p in const [Offset(22, 30), Offset(104, 44), Offset(14, 56), Offset(96, 62)]) {
      canvas.drawCircle(p, 2.2, snow);
    }
  }

  static void _star(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(c.dx + rr * math.cos(a), c.dy + rr * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  /// 로그인 광장에 세우는 네컷 부스(아이소 상자 + 커튼 + 지붕 위 별).
  static void booth(Canvas canvas, double dx, double dy, double s) {
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(s);
    poly(canvas, [0, 10, 22, 0, 44, 10, 22, 20], const Color(0xFFF7E6E2));
    poly(canvas, [0, 10, 22, 20, 22, 50, 0, 40], _knitRed);
    poly(canvas, [22, 20, 44, 10, 44, 40, 22, 50], _knitRedDeep);
    // 커튼 입구
    poly(canvas, [4, 18, 18, 24, 18, 44, 4, 38], _ivory);
    poly(canvas, [4, 18, 18, 24, 18, 28, 4, 22], const Color(0xFFE4D8C4));
    // 옆면에 붙은 작은 네컷
    poly(canvas, [28, 19, 38, 14.5, 38, 32.5, 28, 37], _ivory);
    for (var i = 0; i < 3; i++) {
      final y = 21.0 + i * 5.2;
      poly(canvas, [29.5, y, 36.5, y - 3.1, 36.5, y + 0.9, 29.5, y + 4], const Color(0xFFE9C9B5));
    }
    _star(canvas, const Offset(22, -6), 6, _gold);
    canvas.restore();
  }
}

/// 놀거리 하나의 그림을 주어진 크기에 맞춰 그린다(비율 유지, 가운데 정렬).
class PlayMotif extends StatelessWidget {
  final Play play;
  const PlayMotif(this.play, {super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(painter: _MotifPainter(play, dark));
  }
}

class _MotifPainter extends CustomPainter {
  final Play play;
  final bool dark;
  const _MotifPainter(this.play, this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / PlayArt.box.width, size.height / PlayArt.box.height);
    canvas.save();
    canvas.translate((size.width - PlayArt.box.width * s) / 2,
        (size.height - PlayArt.box.height * s) / 2);
    canvas.scale(s);
    PlayArt.draw(canvas, play, dark: dark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MotifPainter old) => old.play != play || old.dark != dark;
}

/// 로그인·로비에 쓰는 광장 그림: 떠 있는 섬 위에 던전 성, 네컷 부스, 장부 돗자리, 수다 떠는 두 사람.
class PlazaScene extends StatelessWidget {
  const PlazaScene({super.key});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2,
      // CustomPainter는 DefaultTextStyle을 물려받지 않으므로 앱 폰트를 직접 넘긴다.
      child: CustomPaint(painter: _PlazaPainter(DefaultTextStyle.of(context).style)),
    );
  }
}

class _PlazaPainter extends CustomPainter {
  final TextStyle baseStyle;
  const _PlazaPainter(this.baseStyle);

  @override
  void paint(Canvas canvas, Size size) {
    const poly = PlayArt.poly;
    canvas.save();
    canvas.scale(size.width / 400, size.height / 200);

    // 떠 있는 섬: 잔디 윗면 + 얇은 옆면
    poly(canvas, [40, 128, 200, 188, 200, 198, 40, 138], const Color(0xFF6FB487));
    poly(canvas, [200, 188, 360, 128, 360, 138, 200, 198], const Color(0xFF5A9D74));
    poly(canvas, [200, 60, 360, 128, 200, 188, 40, 128], const Color(0xFF9FD8A8));
    // 가운데 광장
    poly(canvas, [205, 92, 265, 120, 205, 148, 145, 120], const Color(0xFFEEF2F8));

    // 뒤에서 앞으로: 성 → 네컷 부스 → 트리 → 두 사람 → 장부 돗자리
    PlayArt.castle(canvas, 92, 84, 1.0);
    PlayArt.booth(canvas, 282, 88, 1.0);
    const pine = Color(0xFF2F5D44);
    poly(canvas, [342, 104, 352, 122, 332, 122], pine);
    poly(canvas, [342, 112, 354, 132, 330, 132], pine);
    canvas.drawRect(const Rect.fromLTWH(340, 132, 4, 5), Paint()..color = const Color(0xFF7A5236));
    canvas.drawCircle(const Offset(342, 103), 2.5, Paint()..color = PlayArt._gold);

    void person(double x, double y, Color body) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - 5, y, 10, 13), const Radius.circular(5)),
          Paint()..color = body);
      canvas.drawCircle(Offset(x, y - 5), 6, Paint()..color = const Color(0xFFFFD9B8));
    }

    person(212, 112, const Color(0xFF6C8CFF));
    person(232, 118, const Color(0xFFFF8FB1));

    // 장부 돗자리와 공책, 동전
    canvas.save();
    canvas.translate(150, 150);
    canvas.scale(1.35);
    canvas.translate(-150, -150);
    poly(canvas, [116, 150, 150, 135, 184, 150, 150, 165], const Color(0xFFD5EDDC));
    poly(canvas, [132, 150, 150, 142, 168, 150, 150, 158], Colors.white);
    poly(canvas, [132, 150, 136, 148.2, 154, 156.2, 150, 158], Play.ledger.color);
    for (var i = 0; i < 2; i++) {
      final o = i * 4.0;
      poly(canvas, [142 + o, 148 - o * 0.45, 158 + o, 155.2 - o * 0.45,
          158 + o, 156.2 - o * 0.45, 142 + o, 149 - o * 0.45], const Color(0xFFB7C2D6));
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(176, 154), width: 12, height: 7),
        Paint()..color = const Color(0xFFE0A93B));
    canvas.drawOval(Rect.fromCenter(center: const Offset(176, 153), width: 9, height: 5),
        Paint()..color = PlayArt._gold);
    canvas.restore();

    // 말풍선: 글자 폭에 맞춰 늘린다
    final tp = TextPainter(
      text: TextSpan(
        text: '오늘 뭐 하고 놀래?',
        style: baseStyle.copyWith(
            fontSize: 10.5,
            height: 1.0,
            letterSpacing: 0,
            color: PlayArt._ink,
            fontWeight: FontWeight.w500),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    const cx = 222.0;
    final bubbleW = tp.width + 20;
    final bubble = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - bubbleW / 2, 62, bubbleW, 26), const Radius.circular(13));
    canvas.drawRRect(bubble.shift(const Offset(0, 2)), Paint()..color = const Color(0x143B4A6B));
    canvas.drawRRect(bubble, Paint()..color = Colors.white);
    poly(canvas, [212, 86, 222, 87, 214, 97], Colors.white);
    tp.paint(canvas, Offset(cx - tp.width / 2, 75 - tp.height / 2));

    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlazaPainter oldDelegate) => oldDelegate.baseStyle != baseStyle;
}
