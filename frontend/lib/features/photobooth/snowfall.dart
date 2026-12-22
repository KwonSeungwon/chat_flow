import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'knit_patterns.dart';

/// 눈 입자 하나. 위치는 상자 기준 0..1, 크기는 상자 짧은 변 대비 비율.
class SnowParticle {
  const SnowParticle({
    required this.x,
    required this.y,
    required this.r,
    required this.loops,
    required this.sway,
    required this.phase,
    required this.alpha,
    required this.flake,
  });

  final double x;
  final double y;
  final double r;

  /// 한 주기 동안 위에서 아래로 몇 번 내려오는지(정수라 주기가 끊김 없이 이어진다).
  final int loops;
  final double sway;
  final double phase;
  final double alpha;

  /// 결정 모양(아니면 동그란 눈).
  final bool flake;
}

/// 미리보기에 내리는 입자 수. 원과 선만 그려 모바일에서도 60fps에 여유가 있다.
const previewSnowCount = 64;

/// 결과 합성 때 칸 하나에 뿌리는 입자 수.
const stripSnowCount = 34;

/// [seed]가 같으면 언제나 같은 입자를 돌려준다.
List<SnowParticle> snowParticles(int seed, int count) {
  final rnd = math.Random(seed);
  return [
    for (var i = 0; i < count; i++)
      () {
        final depth = rnd.nextDouble(); // 0 멀리 ~ 1 가까이
        return SnowParticle(
          x: rnd.nextDouble(),
          y: rnd.nextDouble(),
          r: 0.004 + depth * 0.010,
          loops: depth > 0.6 ? 2 : 1,
          sway: 0.008 + rnd.nextDouble() * 0.02,
          phase: rnd.nextDouble(),
          alpha: 0.5 + depth * 0.45,
          flake: rnd.nextDouble() < 0.18,
        );
      }(),
  ];
}

void _paintParticle(Canvas canvas, Offset c, double r, SnowParticle p) {
  final color = Color.fromRGBO(255, 255, 255, p.alpha);
  if (p.flake) {
    snowflake(canvas, c, r * 2.6, color, p.phase);
  } else {
    canvas.drawCircle(c, r, Paint()..color = color);
  }
}

/// 결과 합성: [cell] 안에 시드 고정 눈을 뿌린다. 호출하는 쪽이 칸으로 잘라 둔다.
void paintCellSnow(Canvas canvas, Rect cell, int seed, int index) {
  final particles =
      snowParticles(seed * 7 + index * 104729 + 1, stripSnowCount);
  final unit = cell.shortestSide;
  for (final p in particles) {
    _paintParticle(
        canvas,
        Offset(cell.left + p.x * cell.width, cell.top + p.y * cell.height),
        p.r * unit * 1.5,
        p);
  }
}

/// 촬영 미리보기 위에 내리는 눈. 움직임 줄이기 설정이면 멈춘 눈을 그린다.
class SnowfallOverlay extends StatefulWidget {
  const SnowfallOverlay({super.key, this.seed = 25});

  final int seed;

  /// 한 주기 길이. 입자가 정수 번 내려와 주기 끝과 처음이 이어진다.
  static const cycle = Duration(seconds: 14);

  @override
  State<SnowfallOverlay> createState() => _SnowfallOverlayState();
}

class _SnowfallOverlayState extends State<SnowfallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t =
      AnimationController(vsync: this, duration: SnowfallOverlay.cycle);
  late final List<SnowParticle> _particles =
      snowParticles(widget.seed, previewSnowCount);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _t.stop();
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: const Key('photobooth-snowfall'),
          size: Size.infinite,
          painter: _SnowfallPainter(_particles, _t),
        ),
      ),
    );
  }
}

class _SnowfallPainter extends CustomPainter {
  _SnowfallPainter(this.particles, this.t) : super(repaint: t);

  final List<SnowParticle> particles;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide;
    final v = t.value;
    for (final p in particles) {
      final r = p.r * unit;
      // 위아래로 반지름만큼 여유를 둬서 화면 밖에서 나타나고 사라진다.
      final y = ((p.y + v * p.loops) % 1) * (size.height + 4 * r) - 2 * r;
      final x = (p.x + math.sin((v * 2 + p.phase) * 2 * math.pi) * p.sway) *
          size.width;
      _paintParticle(canvas, Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(_SnowfallPainter old) => old.particles != particles;
}
