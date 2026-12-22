import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import 'battle/battle_overlay.dart';
import 'game/village_game.dart';
import 'state/game_models.dart';
import 'state/world_provider.dart';
import 'world_theme.dart';

const uncaughtNotice = '아직 소탕하지 못한 버그예요. 작전 구역에서 정답을 맞혀 잡아 보세요.';

/// `/world/collection`. 작전 구역별로 주제 버그를 도그택 카드로 보여 준다.
/// 소탕한 버그를 누르면 그 주제로 복습 배틀을 연다.
class CollectionPage extends ConsumerWidget {
  const CollectionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(collectionProvider);
    final c = MilColors.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '기지로',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/world'),
        ),
        title: const Text('버그 도감'),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, color: c.muted, size: 40),
              const SizedBox(height: 12),
              const Text('도감을 불러오지 못했어요'),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.invalidate(collectionProvider),
                child: const Text('다시 시도'),
              ),
            ],
          ),
        ),
        data: (rows) => rows.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('아직 도감이 비어 있어요. 작전 구역에서 버그를 만나 보세요.',
                      textAlign: TextAlign.center),
                ),
              )
            : _Sections(rows: rows),
      ),
    );
  }
}

class _Sections extends StatelessWidget {
  const _Sections({required this.rows});
  final List<CollectionEntry> rows;

  @override
  Widget build(BuildContext context) {
    // 서버가 던전 → 주제 순으로 준다. 순서를 지키며 던전별로 묶는다.
    final groups = <String, List<CollectionEntry>>{};
    for (final e in rows) {
      groups.putIfAbsent(e.dungeonId, () => []).add(e);
    }
    final c = MilColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        for (final g in groups.values) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 4, 10),
            child: Row(
              children: [
                Container(width: 4, height: 18, color: Mil.amber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      VillageGame.names[g.first.dungeonId] ??
                          g.first.dungeonName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: c.ink)),
                ),
                Text('소탕 ${g.where((e) => e.caught).length}/${g.length}',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.muted)),
              ],
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              mainAxisExtent: 196,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: g.length,
            itemBuilder: (_, i) => _MonsterCard(entry: g[i]),
          ),
        ],
      ],
    );
  }
}

class _MonsterCard extends StatelessWidget {
  const _MonsterCard({required this.entry});
  final CollectionEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final c = MilColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // 소탕한 버그는 강철 도그택, 못 잡은 버그는 가라앉은 빈 택.
    final steel = dark
        ? const [Color(0xFF4A4D44), Color(0xFF383B33)]
        : const [Color(0xFFE4E1D6), Color(0xFFCAC6B8)];
    final sprite = SvgPicture.asset(
      monsterAsset(MonsterInfo(name: '', spriteKey: e.spriteKey, isBoss: false),
          e.dungeonId),
      width: 72,
      height: 72,
      // 못 잡은 몬스터는 검은 실루엣.
      colorFilter: e.caught
          ? null
          : ColorFilter.mode(
              dark ? const Color(0xFF14150F) : Mil.gunmetal, BlendMode.srcIn),
    );
    const shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)));
    return Card(
      key: ValueKey('collection_${e.topicId}'),
      elevation: e.caught ? 1.5 : 0,
      color: c.cardMuted,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: e.caught
            ? BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: steel),
              )
            : null,
        child: InkWell(
          onTap: () {
            if (e.caught) {
              context.push('/world/review/${e.topicId}');
            } else {
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text(uncaughtNotice)));
            }
          },
          child: Stack(
            children: [
              // 도그택 줄 구멍.
              Positioned(
                top: 7,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c.page,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.line, width: 1.5),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                        child: Opacity(
                            opacity: e.caught ? 1 : 0.55, child: sprite)),
                    const SizedBox(height: 8),
                    Text(e.caught ? (e.monsterName ?? '') : '???',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: e.caught ? c.ink : c.muted)),
                    if (e.caught) ...[
                      const SizedBox(height: 2),
                      Text(e.topicTitle,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.muted)),
                      const Spacer(),
                      Text('정답 ${e.correctCount}/${e.questionCount}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.mark)),
                    ],
                  ],
                ),
              ),
              if (e.caught && e.dueCount > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: const BoxDecoration(
                      color: Mil.amber,
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                    ),
                    child: Text('복습 ${e.dueCount}',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Mil.charcoal)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
