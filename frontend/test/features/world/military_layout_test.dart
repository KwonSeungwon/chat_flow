import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/world/admin/admin_game_provider.dart';
import 'package:gossiplog/features/world/battle/battle_overlay.dart';
import 'package:gossiplog/features/world/collection_page.dart';
import 'package:gossiplog/features/world/game/village_game.dart';
import 'package:gossiplog/features/world/state/game_api.dart';
import 'package:gossiplog/features/world/state/game_models.dart';
import 'package:gossiplog/features/world/world_page.dart';
import 'package:gossiplog/features/world/world_theme.dart';

import 'fake_game_api.dart';

/// 밀리터리 테마를 씌운 기지·전투·도감 화면이 폰(390×844)과 태블릿(1180×820),
/// 라이트·다크에서 넘치지 않는다.
const _sizes = {'phone': Size(390, 844), 'tablet': Size(1180, 820)};

const _enc = Encounter(
  seq: 6,
  monster: MonsterInfo(
      name: '아주 긴 이름의 힙 드래곤 대장',
      spriteKey: 'boss_jvm',
      isBoss: true,
      hp: 40,
      maxHp: 100),
  question: BattleQuestion(
    id: 1,
    stem: '컨테이너 메모리 한도 안에서 JVM 힙과 메타스페이스, 스레드 스택, 다이렉트 버퍼가 '
        '어떻게 나뉘는지 생각해 보고 가장 먼저 조정할 옵션을 고른다면 무엇인가?',
    choices: [
      'MaxRAMPercentage를 낮춰 비힙 영역에 여유를 준다',
      '-Xss를 늘려서 스레드 스택을 넉넉하게 잡고 GC 로그를 끈다',
      '로그 레벨을 DEBUG로 올려 원인을 더 자세히 본다',
      'liveness probe 주기를 늘려서 재시작을 늦춘다',
    ],
    topicTitle: 'JVM 힙 비율',
  ),
);

const _wrong = AnswerResult(
  correct: false,
  correctIndex: 0,
  explanation: '비힙 공간이 밀린다. 힙 비율을 줄여 메타스페이스와 스레드 스택이 쓸 자리를 남긴다.',
  topicTitle: 'JVM 힙 비율',
  sourceRef: 'wiki/jvm.md',
  hearts: 2,
  kills: 5,
  bossUnlocked: true,
  cleared: false,
  failed: false,
  hp: 20,
  damage: 25,
  monsterHp: 40,
  monsterMaxHp: 100,
  monsterDefeated: false,
);

FakeGameApi _api() => FakeGameApi()
  ..dungeons = [
    for (final id in VillageGame.names.keys)
      DungeonInfo(
          id: id,
          name: id,
          buildingStyle: id,
          open: id != 'ai',
          clearedByMe: id == 'jvm',
          clearCount: 12),
  ]
  ..meResult = const GameMe(
      clearedCount: 1, total: 8, graduated: true, avatar: StudentLook.girl)
  ..collectionResult = const [
    CollectionEntry(
        topicId: 7,
        dungeonId: 'jvm',
        dungeonName: 'x',
        topicTitle: '아주 긴 주제 제목이라 두 줄을 넘길 수도 있는 JVM 힙 비율',
        monsterName: '이름이 꽤 긴 OOM 슬라임',
        spriteKey: 'monster_jvm',
        caught: true,
        correctCount: 2,
        questionCount: 5,
        dueCount: 12),
    CollectionEntry(
        topicId: 8,
        dungeonId: 'shell',
        dungeonName: 'x',
        topicTitle: 'GC 로그',
        spriteKey: 'monster_shell',
        caught: false,
        correctCount: 0,
        questionCount: 3,
        dueCount: 0),
  ];

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _themed(Widget child, {required bool dark, FakeGameApi? api}) =>
    ProviderScope(
      overrides: [
        gameApiProvider.overrideWithValue(api ?? _api()),
        isGameAdminProvider.overrideWith((ref) async => true),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: WorldTheme(child: child),
      ),
    );

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
    rootBundle.clear();
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets('$name $mode: 기지 화면이 넘치지 않는다', (tester) async {
        await _setSize(tester, size);
        late VillageGame game;
        await tester.pumpWidget(_themed(
            WorldPage(createGame: (look) => game = VillageGame(look: look)),
            dark: dark));
        for (var f = 0; f < 60; f++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 16));
          if (game.isLoaded && game.avatar.isLoaded) break;
        }
        expect(tester.takeException(), isNull);
        expect(find.text('개발 위키던전 기지'), findsOneWidget);
        final bar = tester.getRect(find.byType(AppBar));
        expect(bar.width, size.width);
      });

      testWidgets('$name $mode: 보스전 오답 결과 화면이 넘치지 않는다', (tester) async {
        await _setSize(tester, size);
        await tester.pumpWidget(_themed(
          BattleOverlay(
            dungeonId: 'jvm',
            dungeonName: VillageGame.names['jvm']!,
            encounter: _enc,
            hp: 20,
            maxHp: 100,
            kills: 5,
            killsToBoss: 5,
            selectedIndex: 1,
            result: _wrong,
            onChoice: (_) {},
            onContinue: () {},
          ),
          dark: dark,
        ));
        await tester.pump(const Duration(milliseconds: 700));
        expect(tester.takeException(), isNull);
        // 문제 카드는 화면 폭 안(최대 560)에 있다.
        final choice = tester.getRect(find.byKey(const ValueKey('choice_0')));
        expect(choice.left, greaterThanOrEqualTo(0));
        expect(tester.getRect(find.byKey(const ValueKey('choice_1'))).right,
            lessThanOrEqualTo(size.width));
      });

      testWidgets('$name $mode: 도감 화면이 넘치지 않는다', (tester) async {
        await _setSize(tester, size);
        await tester.pumpWidget(_themed(const CollectionPage(), dark: dark));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(find.text('버그 도감'), findsOneWidget);
        expect(find.text('JVM 정비창'), findsOneWidget);
        expect(find.text('셸 지하벙커'), findsOneWidget);
      });
    }
  }
}
