import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/chat/widgets/create_room_dialog.dart';
import 'package:gossiplog/features/chat/widgets/lobby_placeholder.dart';

void main() {
  Future<void> pumpAt(WidgetTester tester, Size size,
      {ThemeData? theme}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light,
      home: const Scaffold(body: LobbyPlaceholder()),
    ));
  }

  // 진입 타일 하나. 제목 글자를 품은 InkWell의 영역이 곧 타일 영역이다.
  Rect tile(WidgetTester tester, String title) => tester
      .getRect(find.ancestor(of: find.text(title), matching: find.byType(InkWell)));

  const titles = ['새 채팅방 만들기', '위키 던전', '공동 장부'];

  testWidgets('phone 390x844: three entries, no overflow, anchored low',
      (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    for (final t in titles) {
      expect(find.text(t), findsOneWidget);
      final r = tile(tester, t);
      expect(r.width, 390 - 32);
      expect(r.left, 16);
    }
    // 채팅방처럼 엄지 쪽(아래)에 붙는다.
    expect(tile(tester, '공동 장부').bottom, greaterThan(844 - 60));
    // 순서: 만들기 → 위키 던전 → 공동 장부, 간격은 촘촘하게.
    final a = tile(tester, titles[0]);
    final b = tile(tester, titles[1]);
    final c = tile(tester, titles[2]);
    expect(b.top - a.bottom, lessThan(20));
    expect(c.top - b.bottom, lessThan(20));
    expect(b.top, greaterThan(a.bottom));
    expect(c.top, greaterThan(b.bottom));
  });

  testWidgets('phone in dark mode renders without overflow', (tester) async {
    await pumpAt(tester, const Size(390, 844), theme: AppTheme.dark);
    expect(tester.takeException(), isNull);
    for (final t in titles) {
      expect(find.text(t), findsOneWidget);
    }
  });

  testWidgets('short landscape phone scrolls instead of overflowing',
      (tester) async {
    await pumpAt(tester, const Size(844, 300));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -600));
    await tester.pump();
    expect(tile(tester, '공동 장부').bottom, lessThanOrEqualTo(300));
  });

  testWidgets('tablet portrait next to the sidebar centers the tiles',
      (tester) async {
    await pumpAt(tester, const Size(820, 1180));
    final mid = tile(tester, '위키 던전').center.dy;
    expect((mid - 590).abs(), lessThan(120));
  });

  testWidgets('each tile is one tappable button for screen readers',
      (tester) async {
    await pumpAt(tester, const Size(390, 844));
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('위키 던전')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
        label: '위키 던전\n문제를 풀면서 건물 8개를 졸업해요',
      ),
    );
    handle.dispose();
  });

  testWidgets('tiles open the dialog, /world and /ledger', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: LobbyPlaceholder())),
      GoRoute(path: '/world', builder: (_, __) => const Text('WORLD')),
      GoRoute(path: '/ledger', builder: (_, __) => const Text('LEDGER')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router)));

    await tester.tap(find.text('새 채팅방 만들기'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateRoomDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(CreateRoomDialog))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('위키 던전'));
    await tester.pumpAndSettle();
    expect(find.text('WORLD'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('공동 장부'));
    await tester.pumpAndSettle();
    expect(find.text('LEDGER'), findsOneWidget);
  });

  testWidgets('desktop: tiles capped at 440px and centered', (tester) async {
    await pumpAt(tester, const Size(1920, 1080));
    expect(tester.takeException(), isNull);
    for (final t in titles) {
      final r = tile(tester, t);
      expect(r.width, 440);
      expect(r.center.dx, 960);
    }
    // 넓은 화면에서는 세로 가운데에 둔다.
    final top = tile(tester, titles[0]).top;
    final bottom = tile(tester, titles[2]).bottom;
    expect(top, greaterThan(200));
    expect(bottom, lessThan(1080 - 200));
  });
}
