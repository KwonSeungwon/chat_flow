// 장부가 없을 때 시작 화면: 만들기 요청 내용, 미리보기, 참여 영역, 크기별 넘침.
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/ledger/ledger_page.dart';
import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';
import 'package:gossiplog/features/ledger/state/ledger_provider.dart';

import 'fake_ledger_api.dart';

Widget _app(FakeLedgerApi api, ThemeMode mode) {
  final router = GoRouter(
    initialLocation: '/ledger',
    routes: [GoRoute(path: '/ledger', builder: (_, __) => const LedgerPage())],
  );
  return ProviderScope(
    overrides: [
      ledgerApiProvider.overrideWithValue(api),
      ledgerTodayProvider.overrideWithValue(() => DateTime(2026, 12, 9)),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      routerConfig: router,
    ),
  );
}

Future<void> _pump(WidgetTester tester, FakeLedgerApi api,
    {Size size = const Size(390, 844),
    ThemeMode mode = ThemeMode.light}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(api, mode));
  await tester.pumpAndSettle();
}

Finder _tile(String name) => find.byKey(ValueKey('ledger-start-item-$name'));
Finder _preview() => find.byKey(const ValueKey('ledger-start-preview'));

Future<void> _create(WidgetTester tester) async {
  await tester.ensureVisible(find.text('장부 만들기'));
  await tester.tap(find.text('장부 만들기'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('default request is the four suggested items, mine, no amount',
      (tester) async {
    final api = FakeLedgerApi();
    await _pump(tester, api);
    await _create(tester);

    final items = api.created.single;
    expect(items.map((e) => e.name), ['월세·관리비', '공과금·통신비', '장보기·외식', '구독료']);
    expect(items.map((e) => e.kind), [
      LedgerItemKind.fixed,
      LedgerItemKind.fixed,
      LedgerItemKind.variable,
      LedgerItemKind.fixed,
    ]);
    expect(items.every((e) => e.ownerSeat == 1), isTrue);
    expect(items.every((e) => e.fixedAmount == null), isTrue);
    expect(items.every((e) => e.dueDay == null), isTrue);
  });

  testWidgets('owner, amount and deselection go into the request',
      (tester) async {
    final api = FakeLedgerApi();
    await _pump(tester, api);

    // 구독료를 뺀다.
    await tester.ensureVisible(_tile('구독료'));
    await tester.tap(find.descendant(
        of: _tile('구독료'), matching: find.byKey(const ValueKey('pick'))));
    await tester.pump();
    // 공과금은 상대가 낸다.
    await tester.ensureVisible(_tile('공과금·통신비'));
    await tester
        .tap(find.descendant(of: _tile('공과금·통신비'), matching: find.text('상대')));
    await tester.pump();
    // 월세 금액을 적는다.
    await tester.enterText(
        find.descendant(of: _tile('월세·관리비'), matching: find.byType(TextField)),
        '650000');
    await tester.pump();

    await _create(tester);
    final items = api.created.single;
    expect(items.map((e) => e.name), ['월세·관리비', '공과금·통신비', '장보기·외식']);
    expect(items[0].fixedAmount, 650000);
    expect(items[0].ownerSeat, 1);
    expect(items[1].ownerSeat, 2);
    expect(items[1].fixedAmount, isNull);
    expect(items[2].fixedAmount, isNull);
  });

  testWidgets('preview follows what is picked', (tester) async {
    await _pump(tester, FakeLedgerApi());
    final inPreview =
        find.descendant(of: _preview(), matching: find.text('구독료'));
    expect(inPreview, findsOneWidget);
    // 고정비는 마지막 하나만 아직이다.
    expect(find.descendant(of: _preview(), matching: find.text('냄 ✓')),
        findsNWidgets(2));
    expect(find.descendant(of: _preview(), matching: find.text('아직')),
        findsOneWidget);

    await tester.enterText(
        find.descendant(of: _tile('월세·관리비'), matching: find.byType(TextField)),
        '700000');
    await tester.pump();
    expect(find.descendant(of: _preview(), matching: find.text('700,000원')),
        findsOneWidget);

    await tester.ensureVisible(_tile('구독료'));
    await tester.tap(find.descendant(
        of: _tile('구독료'), matching: find.byKey(const ValueKey('pick'))));
    await tester.pump();
    expect(inPreview, findsNothing);
  });

  testWidgets('preview totals split by owner and the unpaid mark moves',
      (tester) async {
    await _pump(tester, FakeLedgerApi());
    Finder inPreview(String t) =>
        find.descendant(of: _preview(), matching: find.text(t));

    // 기본: 월세·공과금 냄, 구독료 아직(합계 제외), 장보기 412,000원은 나 6 : 상대 4.
    expect(inPreview('1,246,000원'), findsOneWidget);
    expect(inPreview('1,081,200원'), findsOneWidget);
    expect(inPreview('164,800원'), findsOneWidget);

    // 공과금을 상대가 내면 상대 몫으로 옮겨 간다.
    await tester.ensureVisible(_tile('공과금·통신비'));
    await tester
        .tap(find.descendant(of: _tile('공과금·통신비'), matching: find.text('상대')));
    await tester.pump();
    expect(inPreview('897,200원'), findsOneWidget);
    expect(inPreview('348,800원'), findsOneWidget);

    // 구독료를 빼면 마지막 고정비인 공과금이 아직이 되고 합계에서 빠진다.
    await tester.ensureVisible(_tile('구독료'));
    await tester.tap(find.descendant(
        of: _tile('구독료'), matching: find.byKey(const ValueKey('pick'))));
    await tester.pump();
    expect(inPreview('냄 ✓'), findsOneWidget);
    expect(inPreview('아직'), findsOneWidget);
    expect(inPreview('1,062,000원'), findsOneWidget);
  });

  testWidgets('stamps are fully shown at once when animations are off',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(FakeLedgerApi(), ThemeMode.light));
    await tester.pump();
    final opacities = tester.widgetList<Opacity>(find.ancestor(
        of: find.descendant(of: _preview(), matching: find.text('냄 ✓')),
        matching: find.byType(Opacity)));
    expect(opacities, isNotEmpty);
    expect(opacities.every((o) => o.opacity == 1), isTrue);
  });

  testWidgets('item tile reads as one checked control', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, FakeLedgerApi());
    final node = tester.getSemantics(find.descendant(
        of: _tile('월세·관리비'), matching: find.byKey(const ValueKey('pick'))));
    expect(node.label, contains('월세·관리비'));
    expect(node.label, contains('매달 한 번'));
    expect(node, isSemantics(hasCheckedState: true, isChecked: true));
    handle.dispose();
  });

  testWidgets('large text on a narrow phone does not overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(FakeLedgerApi(), ThemeMode.light));
    await tester.pumpAndSettle();
    expect(MediaQuery.textScalerOf(tester.element(_preview())).scale(10), 20);
    expect(tester.takeException(), isNull);
  });

  testWidgets('join area and auto 기타 note stay', (tester) async {
    await _pump(tester, FakeLedgerApi());
    expect(find.text('초대 코드로 합류'), findsOneWidget);
    expect(find.text('합류'), findsOneWidget);
    expect(find.textContaining('기타 항목은 자동으로 생긴다'), findsOneWidget);
  });

  testWidgets('desktop puts preview on the left and the form on the right',
      (tester) async {
    await _pump(tester, FakeLedgerApi(), size: const Size(1440, 900));
    final preview = tester.getRect(_preview());
    final form =
        tester.getRect(find.byKey(const ValueKey('ledger-start-form')));
    expect(form.left, greaterThan(preview.right));
  });

  group('fits', () {
    const sizes = [
      Size(390, 844),
      Size(390, 664),
      Size(1180, 820),
      Size(1440, 900),
    ];
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in sizes) {
        testWidgets('${size.width}x${size.height} ${mode.name}',
            (tester) async {
          await _pump(tester, FakeLedgerApi(), size: size, mode: mode);
          expect(_preview(), findsOneWidget);
          expect(find.text('장부 만들기'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // 하나를 빼고 금액을 적어도 넘치지 않는다.
          await tester.ensureVisible(_tile('구독료'));
          await tester.tap(find.descendant(
              of: _tile('구독료'), matching: find.byKey(const ValueKey('pick'))));
          await tester.pumpAndSettle();
          await tester.enterText(
              find.descendant(
                  of: _tile('월세·관리비'), matching: find.byType(TextField)),
              '123456789');
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
