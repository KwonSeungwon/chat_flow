import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../state/game_models.dart';
import '../world_theme.dart';

// 전술 HUD(장면 위 패널)는 밝기와 상관없이 차콜 바탕에 샌드 글자를 쓴다.
const _hud = Color(0xE6202219);
const _hudText = Color(0xFFEDE6D2);
const _hudMuted = Color(0xFFBDB59A);
const _hudTrack = Color(0xFF14150F);
const _okBorder = Color(0xFF3E8E4F);
const _ngBorder = Mil.alert;
const _okHud = Mil.phosphor;
const _ngHud = Color(0xFFFF9C7A);

const _dungeonIds = {'k8s', 'jvm', 'db', 'net', 'build', 'ops', 'ai', 'shell'};
const _circled = ['①', '②', '③', '④'];

/// 서버가 준 spriteKey가 번들에 있는 SVG면 그 경로, 아니면 건물 기본 몬스터.
String monsterAsset(MonsterInfo m, String dungeonId) {
  final match = RegExp(r'^(monster|boss)_([a-z0-9]+)$').firstMatch(m.spriteKey);
  if (match != null && _dungeonIds.contains(match.group(2))) {
    return 'assets/world/${m.spriteKey}.svg';
  }
  final id = _dungeonIds.contains(dungeonId) ? dungeonId : 'k8s';
  return 'assets/world/${m.isBoss ? 'boss' : 'monster'}_$id.svg';
}

/// 고른 캐릭터의 전투 뒷모습.
String studentBackAsset(StudentLook look) =>
    'assets/world/student_${look.name}_back.svg';

/// 받침 있는 한글로 끝나면 [withFinal], 받침 없으면 [without]. 한글이 아니면 둘 다.
String _josa(String word, String withFinal, String without) {
  if (word.isEmpty) return without;
  final c = word.codeUnitAt(word.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return '$withFinal($without)';
  return (c - 0xAC00) % 28 == 0 ? without : withFinal;
}

/// 몬스터를 만났을 때의 문제 배틀 화면.
/// 위는 전투 장면(적·주인공 뒷모습·HP 상자·대사창), 아래는 문제 카드와 2×2 보기 버튼.
/// 화면 폭과 상관없이 세로로 쌓고 최대 폭 560으로 가운데 정렬한다.
class BattleOverlay extends StatelessWidget {
  const BattleOverlay({
    super.key,
    required this.dungeonId,
    required this.dungeonName,
    required this.encounter,
    required this.hp,
    required this.maxHp,
    required this.kills,
    required this.killsToBoss,
    required this.onChoice,
    required this.onContinue,
    this.review = false,
    this.reviewNumber = 0,
    this.reviewTotal = 0,
    this.selectedIndex,
    this.result,
    this.look = StudentLook.boy,
  });

  final String dungeonId;
  final String dungeonName;
  final Encounter encounter;
  final int hp;
  final int maxHp;
  final int kills;
  final int killsToBoss;

  /// 도감 복습. 처치 수 대신 "복습 [reviewNumber]/[reviewTotal]"을 보인다.
  final bool review;
  final int reviewNumber;
  final int reviewTotal;
  final int? selectedIndex;
  final AnswerResult? result;
  final ValueChanged<int> onChoice;
  final VoidCallback onContinue;
  final StudentLook look;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withAlpha(140),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ScenePanel(
                    dungeonId: dungeonId,
                    encounter: encounter,
                    hp: hp,
                    maxHp: maxHp,
                    progress: review
                        ? '복습 $reviewNumber/$reviewTotal'
                        : encounter.monster.isBoss
                            ? '보스전'
                            : '소탕 $kills/$killsToBoss',
                    result: result,
                    look: look,
                  ),
                  const SizedBox(height: 12),
                  _QuestionCard(
                    dungeonName: dungeonName,
                    encounter: encounter,
                    kills: kills,
                    killsToBoss: killsToBoss,
                    review: review,
                    selectedIndex: selectedIndex,
                    result: result,
                    onChoice: onChoice,
                    onContinue: onContinue,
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

BoxDecoration _panel(MilColors c) => BoxDecoration(
      color: c.card,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: c.line),
      boxShadow: const [
        BoxShadow(
            color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
      ],
    );

/// 장면 좌표계(400×270). FittedBox로 패널 폭에 맞춰 늘리고 줄인다.
const _sceneW = 400.0;
const _sceneH = 270.0;
const _enemyBase = Offset(292, 118);
const _playerBase = Offset(112, 226);

class _ScenePanel extends StatelessWidget {
  const _ScenePanel({
    required this.dungeonId,
    required this.encounter,
    required this.hp,
    required this.maxHp,
    required this.progress,
    required this.result,
    required this.look,
  });

  final String dungeonId;
  final Encounter encounter;
  final int hp, maxHp;
  final String progress;
  final AnswerResult? result;
  final StudentLook look;

  @override
  Widget build(BuildContext context) {
    final m = encounter.monster;
    final r = result;
    final defeated = r?.monsterDefeated == true;
    final monsterRatio =
        r == null ? _ratio(m.hp, m.maxHp) : _ratio(r.monsterHp, r.monsterMaxHp);
    // 보스는 160 viewBox 안에 여백이 거의 없어 상자를 그대로 쓴다(잘리지 않게).
    final mSize = m.isBoss ? 122.0 : 104.0;
    return Container(
      decoration: BoxDecoration(
        color: Mil.charcoal,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Mil.charcoal, width: 3),
        boxShadow: const [
          BoxShadow(
              color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: _sceneW / _sceneH,
        child: FittedBox(
          child: SizedBox(
            width: _sceneW,
            height: _sceneH,
            child: Stack(
              children: [
                Positioned.fill(
                    child: CustomPaint(painter: _ScenePainter(boss: m.isBoss))),
                Positioned(
                  left: _enemyBase.dx - mSize / 2,
                  top: _enemyBase.dy + 4 - mSize,
                  width: mSize,
                  height: mSize,
                  child: AnimatedSlide(
                    offset: defeated ? const Offset(0, -0.25) : Offset.zero,
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOut,
                    child: AnimatedScale(
                      scale: defeated ? 0.3 : 1,
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeIn,
                      child: AnimatedOpacity(
                        key: const ValueKey('monster'),
                        opacity: defeated ? 0 : 1,
                        duration: const Duration(milliseconds: 600),
                        child: SvgPicture.asset(monsterAsset(m, dungeonId)),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _playerBase.dx - 58,
                  top: _playerBase.dy - 120,
                  width: 116,
                  height: 135,
                  child: _Hop(
                    active: defeated,
                    child: SvgPicture.asset(
                      studentBackAsset(look),
                      key: const ValueKey('student_back'),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  width: 184,
                  child: _HpBox(
                    title: m.name,
                    badge: m.isBoss ? '보스' : null,
                    subtitle: '주제 · ${encounter.question.topicTitle}',
                    trailing: _HpBar(
                        key: const ValueKey('monster_hp'), ratio: monsterRatio),
                  ),
                ),
                Positioned(
                  left: 222,
                  top: 136,
                  width: 164,
                  child: _HpBox(
                    title: '나',
                    subtitle: 'HP $hp/$maxHp',
                    subtitleColor: _hpColor(_ratio(hp, maxHp)),
                    trailing: Text(
                      progress,
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Mil.amber),
                    ),
                    bar: _HpBar(
                      key: const ValueKey('player_hp'),
                      ratio: _ratio(hp, maxHp),
                      width: double.infinity,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  height: 54,
                  child: _MessageBox(monster: m, result: result),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HpBox extends StatelessWidget {
  const _HpBox({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.badge,
    this.subtitleColor = _hudMuted,
    this.bar,
  });

  final String title, subtitle;
  final String? badge;
  final Color subtitleColor;
  final Widget trailing;

  /// 아래에 꽉 차게 그리는 HP 바(주인공).
  final Widget? bar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
      decoration: const BoxDecoration(
        color: _hud,
        borderRadius: BorderRadius.all(Radius.circular(3)),
        border: Border(left: BorderSide(color: Mil.amber, width: 3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (badge != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: const BoxDecoration(
                    color: Mil.alert,
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                  ),
                  child: Text(badge!,
                      style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: Colors.white)),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                        color: _hudText)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: subtitleColor)),
              ),
              const SizedBox(width: 6),
              trailing,
            ],
          ),
          if (bar != null) ...[const SizedBox(height: 4), bar!],
        ],
      ),
    );
  }
}

double _ratio(int hp, int maxHp) =>
    maxHp <= 0 ? 0 : (hp / maxHp).clamp(0.0, 1.0);

/// 남은 비율에 따라 녹색 → 앰버 → 빨강.
Color _hpColor(double ratio) => ratio > 0.5
    ? Mil.phosphor
    : ratio > 0.25
        ? Mil.amber
        : const Color(0xFFE5674A);

/// 10칸으로 끊어 보이는 전술 HP 바.
class _HpBar extends StatelessWidget {
  const _HpBar({super.key, required this.ratio, this.width = 56});

  /// 0..1.
  final double ratio;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 8,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(decoration: BoxDecoration(color: _hudTrack)),
          Align(
            alignment: Alignment.centerLeft,
            child: AnimatedFractionallySizedBox(
              duration: const Duration(milliseconds: 500),
              widthFactor: ratio,
              heightFactor: 1,
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  color: _hpColor(ratio)),
            ),
          ),
          const CustomPaint(painter: _SegmentPainter()),
        ],
      ),
    );
  }
}

class _SegmentPainter extends CustomPainter {
  const _SegmentPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final gap = Paint()..color = _hudTrack;
    for (var i = 1; i < 10; i++) {
      final x = size.width * i / 10;
      canvas.drawRect(Rect.fromLTWH(x - 0.75, 0, 1.5, size.height), gap);
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentPainter old) => false;
}

/// 장면 아래 대사창. 등장 문구, 답한 뒤에는 결과 한 줄.
class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.monster, required this.result});
  final MonsterInfo monster;
  final AnswerResult? result;

  @override
  Widget build(BuildContext context) {
    final name = monster.name;
    final boss = monster.isBoss;
    final r = result;
    final (lead, tail, sub, nameColor) = switch (r) {
      null when boss => (
          '보스 ',
          '${_josa(name, '이', '가')} 길을 막았어요!',
          'HP를 0으로 만들면 이겨요.',
          _ngHud,
        ),
      null => (
          '전방에 ',
          '${_josa(name, '이', '가')} 나타났어요!',
          '어떻게 대응할까요?',
          Mil.amber,
        ),
      AnswerResult(correct: true, monsterDefeated: false) => (
          '',
          '에게 공격이 먹혔어요!',
          '정답이에요!',
          _okHud,
        ),
      AnswerResult(correct: true, :final cleared, :final review) => (
          '',
          '${_josa(name, '을', '를')} 소탕했어요!',
          cleared && !review ? '구역을 확보했어요!' : '정답이에요!',
          _okHud,
        ),
      AnswerResult(review: true) => (
          '',
          '${_josa(name, '이', '가')} 버텼어요.',
          '아래 해설을 읽어 보세요.',
          _ngHud,
        ),
      AnswerResult(:final failed, :final damage) => (
          '',
          damage > 0 ? '의 공격! HP -$damage' : '의 반격!',
          failed ? 'HP를 모두 잃었어요.' : '아래 해설을 읽어 보세요.',
          _ngHud,
        ),
    };
    const base = TextStyle(fontSize: 13, height: 1.35, color: _hudText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF0181A14),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
            color: boss ? Mil.alert : const Color(0xFF55603A), width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            key: const ValueKey('battle_message'),
            TextSpan(children: [
              TextSpan(text: lead),
              TextSpan(
                  text: name,
                  style:
                      TextStyle(color: nameColor, fontWeight: FontWeight.w700)),
              TextSpan(text: tail),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: base.copyWith(
                fontWeight: boss ? FontWeight.w700 : FontWeight.w500),
          ),
          Text(sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: base.copyWith(fontSize: 12, color: _hudMuted)),
        ],
      ),
    );
  }
}

/// [active]가 true가 되면 두 번 깡충 뛴다(학생 celebrate).
class _Hop extends StatefulWidget {
  const _Hop({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_Hop> createState() => _HopState();
}

class _HopState extends State<_Hop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didUpdateWidget(covariant _Hop old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        // 0..1 동안 두 번 뜀
        final lift =
            _c.isAnimating ? (t * 2 % 1 * (1 - t * 2 % 1)) * 4 * 16 : 0.0;
        return Transform.translate(offset: Offset(0, -lift), child: child);
      },
      child: widget.child,
    );
  }
}

/// 황혼 하늘·능선·마른 풀밭·참호 발판 위에 전술 HUD(격자, 모서리 꺾쇠, 조준선)를
/// 겹친다. 보스는 붉은 하늘과 빨간 조준선으로 강조한다.
class _ScenePainter extends CustomPainter {
  const _ScenePainter({required this.boss});
  final bool boss;

  static const _horizon = 112.0;

  @override
  void paint(Canvas canvas, Size size) {
    final sky = Rect.fromLTWH(0, 0, size.width, _horizon + 4);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: boss
              ? const [Color(0xFF4A2E26), Color(0xFFB8673F)]
              : const [Color(0xFFB9B794), Color(0xFFE6DCC0)],
        ).createShader(sky),
    );

    // 먼 능선 두 겹.
    Path ridge(double base, List<double> peaks) {
      final path = Path()..moveTo(0, base);
      final step = size.width / (peaks.length - 1);
      for (var i = 0; i < peaks.length; i++) {
        path.lineTo(i * step, base - peaks[i]);
      }
      return path
        ..lineTo(size.width, _horizon + 12)
        ..lineTo(0, _horizon + 12)
        ..close();
    }

    canvas.drawPath(
        ridge(_horizon, const [16, 34, 22, 40, 18, 30, 12, 26, 20]),
        Paint()
          ..color = boss ? const Color(0xFF5A4A36) : const Color(0xFF8E9566));
    canvas.drawPath(
        ridge(_horizon + 8, const [6, 14, 22, 10, 18, 8, 20, 12, 6]),
        Paint()
          ..color = boss ? const Color(0xFF4A4530) : const Color(0xFF6E7A45));

    // 마른 풀밭과 바퀴 자국.
    final field = Rect.fromLTRB(0, _horizon + 8, size.width, size.height);
    canvas.drawRect(
      field,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: boss
              ? const [Color(0xFF7D7A4E), Color(0xFF666840)]
              : const [Color(0xFFA3AD72), Color(0xFF8C9A5B)],
        ).createShader(field),
    );
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Colors.black.withAlpha(22);
    for (final dx in [0.0, 18.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(-20 + dx, size.height)
            ..quadraticBezierTo(170 + dx, 190, 360 + dx, _horizon + 10),
          track);
    }

    if (boss) {
      canvas.drawCircle(
        _enemyBase.translate(0, -56),
        92,
        Paint()
          ..shader = const RadialGradient(colors: [
            Color(0x88FF5A3C),
            Color(0x00FF5A3C),
          ]).createShader(Rect.fromCircle(
              center: _enemyBase.translate(0, -56), radius: 92)),
      );
    }

    _trench(canvas, _enemyBase, 156, 40);
    _pad(canvas, _playerBase, 190, 48);
    _hud(canvas, size);
  }

  /// 적 발판: 흙 구덩이를 두른 모래주머니.
  void _trench(Canvas canvas, Offset c, double w, double h) {
    canvas.drawOval(
        Rect.fromCenter(center: c.translate(0, 5), width: w + 6, height: h),
        Paint()..color = const Color(0x2E000000));
    canvas.drawOval(Rect.fromCenter(center: c, width: w, height: h),
        Paint()..color = const Color(0xFF7A6A4C));
    canvas.drawOval(
        Rect.fromCenter(
            center: c.translate(0, 2), width: w * 0.72, height: h * 0.5),
        Paint()..color = const Color(0xFF5E5139));
    final bag = Paint()..color = Mil.khaki;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Mil.khakiDark;
    for (var i = 0; i < 9; i++) {
      final t = math.pi + i / 8 * math.pi;
      final p = c.translate(math.cos(t) * w * 0.47, math.sin(t) * h * 0.42 + 6);
      final rr = RRect.fromRectAndRadius(
          Rect.fromCenter(center: p, width: 22, height: 10),
          const Radius.circular(5));
      canvas.drawRRect(rr, bag);
      canvas.drawRRect(rr, edge);
    }
  }

  /// 주인공 발판: 콘크리트 판에 앰버 원.
  void _pad(Canvas canvas, Offset c, double w, double h) {
    canvas.drawOval(
        Rect.fromCenter(center: c.translate(0, 5), width: w + 6, height: h),
        Paint()..color = const Color(0x2E000000));
    canvas.drawOval(Rect.fromCenter(center: c, width: w, height: h),
        Paint()..color = const Color(0xFFADA790));
    canvas.drawOval(
        Rect.fromCenter(center: c, width: w * 0.74, height: h * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Mil.amber.withAlpha(200));
  }

  /// 격자, 네 모서리 꺾쇠, 적 조준선.
  void _hud(Canvas canvas, Size size) {
    final grid = Paint()
      ..strokeWidth = 0.6
      ..color = Mil.phosphor.withAlpha(boss ? 22 : 30);
    for (var x = 40.0; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 30.0; y < size.height; y += 30) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final corner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square
      ..color = Mil.amber.withAlpha(220);
    const k = 14.0, m = 6.0;
    for (final (sx, sy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
      final x = sx == 0 ? m : size.width - m;
      final y = sy == 0 ? m : size.height - m;
      final dx = sx == 0 ? k : -k, dy = sy == 0 ? k : -k;
      canvas.drawPath(
          Path()
            ..moveTo(x + dx, y)
            ..lineTo(x, y)
            ..lineTo(x, y + dy),
          corner);
    }
    // 적 조준선: 원과 네 눈금.
    final aim = _enemyBase.translate(0, -50);
    final reticle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = (boss ? const Color(0xFFFF6A4A) : Mil.amber).withAlpha(170);
    canvas.drawCircle(aim, 62, reticle);
    for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      canvas.drawLine(aim.translate(dx * 56.0, dy * 56.0),
          aim.translate(dx * 70.0, dy * 70.0), reticle);
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.boss != boss;
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.dungeonName,
    required this.encounter,
    required this.kills,
    required this.killsToBoss,
    required this.review,
    required this.selectedIndex,
    required this.result,
    required this.onChoice,
    required this.onContinue,
  });

  final String dungeonName;
  final Encounter encounter;
  final int kills, killsToBoss;
  final bool review;
  final int? selectedIndex;
  final AnswerResult? result;
  final ValueChanged<int> onChoice;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final q = encounter.question;
    final r = result;
    final locked = selectedIndex != null || r != null;
    final isBoss = encounter.monster.isBoss;
    final left = (killsToBoss - kills).clamp(0, killsToBoss);
    Widget choice(int i) => _ChoiceButton(
          key: ValueKey('choice_$i'),
          number: i < 4 ? _circled[i] : '${i + 1}.',
          text: q.choices[i],
          palette: _palettes[i % _palettes.length],
          mark: _markFor(i),
          onPressed: locked ? null : () => onChoice(i),
        );
    final c = MilColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // 머리 띠: 평소 올리브, 보스전 경보 빨강. 글자는 샌드/흰색.
    final band = isBoss && !review
        ? Mil.alert
        : dark
            ? const Color(0xFF33382B)
            : Mil.olive;
    const bandText = Mil.sand;
    return Container(
      decoration: _panel(c),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: band,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.flag_outlined, size: 16, color: bandText),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(dungeonName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: bandText)),
                ),
                Text(
                  review
                      ? '도감 복습'
                      : isBoss
                          ? '보스전 · HP를 모두 깎아요'
                          : '보스까지 $left마리',
                  style: const TextStyle(
                      fontSize: 13,
                      color: bandText,
                      fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    color: c.page,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: c.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          border: Border.all(color: c.mark, width: 1.2),
                        ),
                        child: Text(q.topicTitle,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.mark)),
                      ),
                      const SizedBox(height: 8),
                      Text(q.stem,
                          style: TextStyle(
                              fontSize: 16,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: c.ink)),
                    ],
                  ),
                ),
                for (var i = 0; i < q.choices.length; i += 2) ...[
                  const SizedBox(height: 10),
                  // 한 줄 두 버튼 높이 맞춤. main.dart가 runApp 전에 Noto Sans KR
                  // w400·w600을 미리 받는 것에 기대고 있다. 글꼴이 첫 레이아웃 뒤에
                  // 늦게 오면 줄 높이가 다시 계산되지 않아 긴 보기가 잘릴 수 있다.
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: choice(i)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: i + 1 < q.choices.length
                                ? choice(i + 1)
                                : const SizedBox.shrink()),
                      ],
                    ),
                  ),
                ],
                if (r != null) ...[
                  const SizedBox(height: 12),
                  _Feedback(result: r, monsterName: encounter.monster.name),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const ValueKey('battle_continue'),
                      autofocus: true,
                      onPressed: onContinue,
                      child: Text(_continueLabel(r, isBoss || review)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  _Mark _markFor(int i) {
    final r = result;
    if (r == null) {
      return i == selectedIndex ? _Mark.pending : _Mark.none;
    }
    if (i == r.correctIndex) return _Mark.correct;
    if (i == selectedIndex) return _Mark.wrong;
    return _Mark.dim;
  }

  static String _continueLabel(AnswerResult r, bool chained) {
    if (r.cleared) return r.review ? '복습 끝' : '깃발 꽂기';
    if (r.failed) return '기지로 복귀';
    if (chained || !r.monsterDefeated) return '다음 문제';
    return '수색 계속';
  }
}

enum _Mark { none, pending, correct, wrong, dim }

/// 보기 버튼 색: 위·아래 그러데이션, 아래 테두리(입체감), 글자색.
typedef _Palette = ({Color top, Color bottom, Color edge, Color text});

// 올리브·카키·강철·녹 네 가지 군용 도료. 글자는 바탕과 7:1 안팎.
const List<_Palette> _palettes = [
  (
    top: Color(0xFFCAD1A3),
    bottom: Color(0xFFB2BC88),
    edge: Color(0xFF7F8A55),
    text: Color(0xFF1E2410)
  ),
  (
    top: Color(0xFFE6D8B4),
    bottom: Color(0xFFD1BF93),
    edge: Color(0xFF9C8962),
    text: Color(0xFF2E2513)
  ),
  (
    top: Color(0xFFC6D0D5),
    bottom: Color(0xFFA9B6BD),
    edge: Color(0xFF75848C),
    text: Color(0xFF18232A)
  ),
  (
    top: Color(0xFFE8C4A2),
    bottom: Color(0xFFD5A780),
    edge: Color(0xFFA8774F),
    text: Color(0xFF3A1D0B)
  ),
];

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    super.key,
    required this.number,
    required this.text,
    required this.palette,
    required this.mark,
    this.onPressed,
  });

  final String number, text;
  final _Palette palette;
  final _Mark mark;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final (ring, suffix) = switch (mark) {
      _Mark.correct => (_okBorder, ' ✓'),
      _Mark.wrong => (_ngBorder, ' ✗'),
      _Mark.pending => (Mil.charcoal, ''),
      _Mark.none || _Mark.dim => (Colors.transparent, ''),
    };
    final radius = BorderRadius.circular(5);
    return AnimatedOpacity(
      opacity: mark == _Mark.dim ? 0.6 : 1,
      duration: const Duration(milliseconds: 250),
      // 정답·오답·선택 표시는 버튼 위에 겹친 테두리(배경 그러데이션에 가리지 않게).
      child: Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: ring, width: 3),
        ),
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            alignment: Alignment.topLeft,
            foregroundColor: palette.text,
            disabledForegroundColor: palette.text,
            // 아래 4px로 드러나는 진한 테두리(입체감)
            backgroundColor: palette.edge,
            disabledBackgroundColor: palette.edge,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: radius),
            // 테마 글꼴을 이어받아야 CanvasKit에서 한글이 □로 남지 않는다.
            textStyle: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontSize: 14, height: 1.35),
            // 버튼 전체를 채우는 그러데이션 + 안쪽 하이라이트. Ink라 물결이 위에 그려진다.
            backgroundBuilder: (context, states, child) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [palette.top, palette.bottom],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 8,
                      right: 8,
                      top: 4,
                      height: 2,
                      child: ColoredBox(color: Colors.white.withAlpha(90)),
                    ),
                    if (child != null) child,
                  ],
                ),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(number,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: palette.text.withAlpha(200))),
                  const SizedBox(height: 2),
                  Text('$text$suffix',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback({required this.result, required this.monsterName});
  final AnswerResult result;
  final String monsterName;

  @override
  Widget build(BuildContext context) {
    final ok = result.correct;
    final head = !ok
        ? '오답'
        : result.monsterDefeated
            ? '정답! $monsterName 소탕.'
            : '정답!';
    final damage = result.damage;
    final damageLine = damage <= 0
        ? null
        : ok
            ? (result.critical ? '치명타! $damage 데미지!' : '$damage 데미지!')
            : '버그의 반격! $damage 피해';
    final source = result.sourceRef;
    final c = MilColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = switch ((ok, dark)) {
      (true, false) => (const Color(0xFFE1E8CB), const Color(0xFF2F4A12)),
      (true, true) => (const Color(0xFF2C3A22), const Color(0xFFCFE3A8)),
      (false, false) => (const Color(0xFFF2DDD2), const Color(0xFF8A2E1C)),
      (false, true) => (const Color(0xFF3E2620), const Color(0xFFF2B6A3)),
    };
    return Container(
      key: const ValueKey('battle_feedback'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border(
            left: BorderSide(color: ok ? _okBorder : _ngBorder, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (damageLine != null) ...[
            Text(damageLine,
                key: const ValueKey('battle_damage'),
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w800, color: fg)),
            const SizedBox(height: 4),
          ],
          Text('$head ${result.explanation}',
              style: TextStyle(fontSize: 13, height: 1.5, color: fg)),
          const SizedBox(height: 6),
          SelectableText(
            '원문 주제 · ${result.topicTitle}'
            '${source != null && source.isNotEmpty ? ' ($source)' : ''}',
            style: TextStyle(fontSize: 12, color: c.muted),
          ),
        ],
      ),
    );
  }
}
