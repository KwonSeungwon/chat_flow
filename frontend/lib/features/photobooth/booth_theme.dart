import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 포토부스 화면 색(새해). 한지 아이보리 바탕에 홍 주 버튼, 금박 장식, 먹색 글자.
class BoothColors {
  BoothColors._();

  static const ivory = Color(0xFFF6EFE2);
  static const fiber = Color(0xFFDCCDB2);
  static const card = Color(0xFFFCF8F1);
  static const line = Color(0xFFE0D1B6);
  static const red = Color(0xFFB51F2E);
  static const redDeep = Color(0xFF84141F);
  static const gold = Color(0xFFE8C56A);
  static const ink = Color(0xFF2D2420);
  static const subInk = Color(0xFF66594F);
  static const onRed = Color(0xFFFFF6E4);
  static const placeholder = Color(0xFFECE1CC);
}

/// 화면 전체에 까는 한지 결: 아이보리 바탕에 옅은 닥나무 섬유와 드문드문 금박 조각.
/// 한 조각을 한 번만 녹화해 두고 그 Picture를 반복해 깐다.
class HanjiBackdrop extends StatelessWidget {
  const HanjiBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _HanjiPainter(),
      child: child,
    );
  }
}

class _HanjiPainter extends CustomPainter {
  const _HanjiPainter();

  static const tileSize = Size(260, 260);

  static ui.Picture? _tile;

  static ui.Picture _picture() => _tile ??= () {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.clipRect(Offset.zero & tileSize);
        final rnd = math.Random(2027);
        // 짧게 휜 섬유. 타일 밖으로 나가지 않게 가장자리를 비운다.
        for (var i = 0; i < 90; i++) {
          final p = Offset(12 + rnd.nextDouble() * (tileSize.width - 24),
              12 + rnd.nextDouble() * (tileSize.height - 24));
          final a = rnd.nextDouble() * math.pi;
          final l = 5 + rnd.nextDouble() * (i < 12 ? 6 : 4) * 2;
          final d = Offset(math.cos(a), math.sin(a)) * l;
          final bend = Offset(-d.dy, d.dx) * (rnd.nextDouble() - 0.5) * 0.5;
          canvas.drawPath(
              Path()
                ..moveTo(p.dx - d.dx / 2, p.dy - d.dy / 2)
                ..quadraticBezierTo(p.dx + bend.dx, p.dy + bend.dy,
                    p.dx + d.dx / 2, p.dy + d.dy / 2),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeWidth = 0.7 + rnd.nextDouble()
                ..color = BoothColors.fiber
                    .withValues(alpha: 0.2 + rnd.nextDouble() * 0.25));
        }
        // 금박 조각.
        for (var i = 0; i < 9; i++) {
          final c = Offset(14 + rnd.nextDouble() * (tileSize.width - 28),
              14 + rnd.nextDouble() * (tileSize.height - 28));
          final r = 1.6 + rnd.nextDouble() * 2.4;
          final path = Path();
          for (var k = 0; k < 5; k++) {
            final a = k / 5 * math.pi * 2 + rnd.nextDouble() * 0.6;
            final rr = r * (0.6 + rnd.nextDouble() * 0.6);
            final q = c + Offset(math.cos(a), math.sin(a)) * rr;
            k == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
          }
          canvas.drawPath(path..close(),
              Paint()..color = BoothColors.gold.withValues(alpha: 0.6));
        }
        return recorder.endRecording();
      }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = BoothColors.ivory);
    final tile = _picture();
    for (var y = 0.0; y < size.height; y += tileSize.height) {
      for (var x = 0.0; x < size.width; x += tileSize.width) {
        canvas.save();
        canvas.translate(x, y);
        canvas.drawPicture(tile);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_HanjiPainter old) => false;
}

/// 바느질 점선. 둥근 사각형 안쪽에 [inset]만큼 들어가 [color] 점선을 긋는다.
class StitchPainter extends CustomPainter {
  const StitchPainter(
      {required this.color,
      this.radius = 14,
      this.inset = 4,
      this.width = 1.6});

  final Color color;
  final double radius;
  final double inset;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(inset),
        Radius.circular((radius - inset).clamp(0, radius)));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (final metric in (Path()..addRRect(r)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(StitchPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.inset != inset ||
      old.width != width;
}

/// 홍 주 버튼. 안쪽에 금박 점선이 있다.
class BoothPrimaryButton extends StatelessWidget {
  const BoothPrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.height = 54,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color:
            enabled ? BoothColors.red : BoothColors.red.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(height / 2),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(height / 2),
          child: CustomPaint(
            painter: StitchPainter(
                color: BoothColors.gold.withValues(alpha: enabled ? 0.9 : 0.4),
                radius: height / 2,
                inset: 5),
            child: SizedBox(
              height: height,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: BoothColors.onRed, size: 21),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: BoothColors.onRed,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 보조 버튼(다시 찍기·다시 고르기). 카드 바탕 위 둥근 외곽선.
class BoothSecondaryButton extends StatelessWidget {
  const BoothSecondaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: BoothColors.ink,
        backgroundColor: BoothColors.card,
        side: const BorderSide(color: BoothColors.line, width: 1.4),
        minimumSize: const Size.fromHeight(46),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// 패널 안 소제목. 오른쪽에 지금 고른 값을 홍색으로 붙인다.
class BoothSectionTitle extends StatelessWidget {
  const BoothSectionTitle(this.title, {super.key, this.value});

  final String title;
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(title,
              style: const TextStyle(
                  color: BoothColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800)),
          if (value != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: BoothColors.red,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

/// 지난 시즌 묶음 펴기/접기. [onTap]이 null이면 지금은 접을 수 없다(고른 값이 그 안에 있다).
class PastSeasonToggle extends StatelessWidget {
  const PastSeasonToggle({
    super.key,
    required this.label,
    required this.detail,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final String detail;
  final bool expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      expanded: expanded,
      enabled: enabled,
      label: '$label, $detail',
      hint: enabled ? null : '고른 것이 이 안에 있어 접을 수 없어요',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: StitchPainter(
              color: BoothColors.subInk.withValues(alpha: 0.45),
              radius: 22,
              inset: 1,
              width: 1.2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: label,
                            style: const TextStyle(
                                color: BoothColors.ink,
                                fontWeight: FontWeight.w700)),
                        TextSpan(
                            text: '  $detail',
                            style: const TextStyle(color: BoothColors.subInk)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(Icons.expand_more_rounded,
                        size: 22,
                        color: enabled
                            ? BoothColors.ink
                            : BoothColors.subInk.withValues(alpha: 0.5)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 입력칸 모양. 글자는 16px 이상(iOS Safari가 작은 입력칸을 확대한다).
InputDecoration boothInputDecoration(
    {required String label, required String hint}) {
  OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    labelText: label,
    hintText: hint,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    hoverColor: const Color(0xFFFFF8EC),
    labelStyle: const TextStyle(color: BoothColors.subInk, fontSize: 14),
    floatingLabelStyle: const TextStyle(
        color: BoothColors.ink, fontSize: 14, fontWeight: FontWeight.w700),
    hintStyle: const TextStyle(color: Color(0xFF9C8F84)),
    counterStyle: const TextStyle(color: BoothColors.subInk, fontSize: 12),
    contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
    enabledBorder: border(BoothColors.line, 1.4),
    focusedBorder: border(BoothColors.red, 2),
    border: border(BoothColors.line, 1.4),
  );
}
