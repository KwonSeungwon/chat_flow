import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/chat/widgets/create_room_dialog.dart';
import 'package:gossiplog/features/chat/widgets/lobby_placeholder.dart';
import 'package:gossiplog/shared/playground/play_art.dart';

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

  // 놀거리 카드 하나. 제목 글자를 품은 InkWell의 영역이 곧 카드 영역이다.
  Rect card(WidgetTester tester, String title) => tester
      .getRect(find.ancestor(of: find.text(title), matching: find.byType(InkWell)));

  const titles = ['새 채팅방', '개발 위키던전', '공동 장부', '크리스마스 네컷'];

  for (final size in const [
    Size(390, 844),
    Size(390, 664),
    Size(820, 1180),
    Size(1280, 800),
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
          '${size.width.toInt()}x${size.height.toInt()} '
          '${dark ? 'dark' : 'light'}: four equal cards, no overflow',
          (tester) async {
        await pumpAt(tester, size, theme: dark ? AppTheme.dark : AppTheme.light);
        expect(tester.takeException(), isNull);
        expect(find.text('오늘은 뭐 하고 놀까요?'), findsOneWidget);
        expect(find.text('12월 한정'), findsOneWidget);
        final first = card(tester, titles.first);
        for (final t in titles) {
          final r = card(tester, t);
          // 네 놀거리가 같은 무게: 카드 크기가 모두 같고 화면 안에 다 들어온다.
          expect(r.width, moreOrLessEquals(first.width, epsilon: 0.01));
          expect(r.height, moreOrLessEquals(first.height, epsilon: 0.01));
          expect(r.left, greaterThanOrEqualTo(16));
          expect(r.right, lessThanOrEqualTo(size.width - 16));
          expect(r.top, greaterThanOrEqualTo(0));
          expect(r.bottom, lessThanOrEqualTo(size.height));
        }
      });
    }
  }

  testWidgets('phone: 2x2 grid anchored to the thumb zone', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    // 위쪽 빈자리에는 광장 그림이 들어간다.
    expect(find.byType(PlazaScene), findsOneWidget);
    final r = [for (final t in titles) card(tester, t)];
    // 윗줄: 채팅·던전, 아랫줄: 장부·네컷
    expect(r[0].top, r[1].top);
    expect(r[2].top, r[3].top);
    expect(r[2].top, greaterThan(r[0].bottom));
    expect(r[1].left, greaterThan(r[0].right));
    expect(r[3].bottom, greaterThan(844 - 60));
  });

  testWidgets('short landscape phone scrolls instead of overflowing',
      (tester) async {
    await pumpAt(tester, const Size(844, 300));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -600));
    await tester.pump();
    expect(card(tester, '크리스마스 네컷').bottom, lessThanOrEqualTo(300));
  });

  for (final size in const [Size(820, 1180), Size(1280, 800)]) {
    testWidgets('${size.width.toInt()}x${size.height.toInt()} centers the grid',
        (tester) async {
      await pumpAt(tester, size);
      // 광장 그림이 있으면 그림부터, 없으면 제목부터가 로비 내용이다.
      final scene = find.byType(PlazaScene);
      final top = scene.evaluate().isEmpty
          ? tester.getRect(find.text('오늘은 뭐 하고 놀까요?')).top
          : tester.getRect(scene).top;
      final bottom = card(tester, titles.last).bottom;
      final left = card(tester, titles.first).left;
      final right = card(tester, titles[1]).right;
      expect(((top + bottom) / 2 - size.height / 2).abs(), lessThan(80));
      expect(((left + right) / 2 - size.width / 2).abs(), lessThan(1));
    });
  }

  testWidgets('each card is one tappable button for screen readers',
      (tester) async {
    await pumpAt(tester, const Size(390, 844));
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('개발 위키던전')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
        label: '개발 위키던전\n퀴즈 풀며 작전 구역 8곳을 돌파해요',
      ),
    );
    // 배지는 이름·설명 뒤에 읽힌다.
    expect(
      tester.getSemantics(find.text('크리스마스 네컷')),
      matchesSemantics(
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
        label: '크리스마스 네컷\n8장 찍고 4장 골라 꾸며요\n12월 한정',
      ),
    );
    handle.dispose();
  });

  testWidgets('narrow phone with large text keeps titles whole', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const MediaQuery(
        data: MediaQueryData(size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
        child: Scaffold(body: LobbyPlaceholder()),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final t in titles) {
      // 말줄임 없이 제목 전체가 그려진다(필요하면 FittedBox가 줄인다).
      final text = tester.widget<Text>(find.text(t));
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(tester.getRect(find.text(t)).right,
          lessThanOrEqualTo(card(tester, t).right));
    }
  });

  testWidgets('cards open the dialog, /world, /ledger and /photobooth',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: LobbyPlaceholder())),
      GoRoute(path: '/world', builder: (_, __) => const Text('WORLD')),
      GoRoute(path: '/ledger', builder: (_, __) => const Text('LEDGER')),
      GoRoute(
          path: '/photobooth', builder: (_, __) => const Text('PHOTOBOOTH')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router)));

    await tester.tap(find.text('새 채팅방'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateRoomDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(CreateRoomDialog))).pop();
    await tester.pumpAndSettle();

    for (final (title, page) in const [
      ('개발 위키던전', 'WORLD'),
      ('공동 장부', 'LEDGER'),
      ('크리스마스 네컷', 'PHOTOBOOTH'),
    ]) {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text(page), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }
  });
}
