import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/features/ledger/ledger_page.dart';
import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';
import 'package:gossiplog/features/ledger/state/ledger_provider.dart';

import 'fake_ledger_api.dart';

Widget _app(FakeLedgerApi api) {
  final router = GoRouter(
    initialLocation: '/ledger',
    routes: [
      GoRoute(
        path: '/ledger',
        builder: (_, __) => const LedgerPage(),
        routes: [
          GoRoute(
              path: 'settings',
              builder: (_, __) => const Scaffold(body: Text('SETTINGS'))),
          GoRoute(
              path: 'item/:id',
              builder: (_, s) =>
                  Scaffold(body: Text('ITEM ${s.pathParameters['id']}'))),
        ],
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      ledgerApiProvider.overrideWithValue(api),
      ledgerTodayProvider.overrideWithValue(() => DateTime(2026, 12, 9)),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _pump(WidgetTester tester, FakeLedgerApi api,
    {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(api));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

final _joined = fakeMonth(
  partnerJoined: true,
  partnerName: '지수',
  myTotal: 695000,
  partnerTotal: 184000,
  covers: const [CoverView(payerSeat: 1, ownerSeat: 2, amount: 45000)],
);

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('home shows paid and unpaid badges and cover line',
      (tester) async {
    await _pump(tester, FakeLedgerApi(month: _joined));

    expect(find.text('2026년 12월'), findsOneWidget);
    expect(find.text('695,000원'), findsOneWidget);
    expect(find.text('184,000원'), findsWidgets);
    expect(find.text('냄 ✓'), findsOneWidget);
    expect(find.text('아직'), findsOneWidget);
    expect(find.text('6건'), findsOneWidget);
    // 카드로 나눠 길어져서 아래로 내려 본다.
    await tester.scrollUntilVisible(find.text('대신 낸 돈'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('대신 낸 돈'), findsOneWidget);
    expect(find.text('민호가 지수 몫 45,000원 냄'), findsOneWidget);
    expect(find.text('+ 기록'), findsOneWidget);
    expect(find.byTooltip('장부 설정'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no cover line when nobody covered', (tester) async {
    await _pump(tester, FakeLedgerApi(month: fakeMonth()));
    expect(find.text('대신 낸 돈'), findsNothing);
  });

  testWidgets('start view amount hints are not cut off on a phone',
      (tester) async {
    await _pump(tester, FakeLedgerApi());
    final hints = find.text('금액 (선택)');
    expect(hints, findsWidgets);
    for (final e in hints.evaluate()) {
      final text = e.widget as Text;
      final painter = TextPainter(
        text: TextSpan(
            text: text.data,
            style: DefaultTextStyle.of(e).style.merge(text.style)),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(e),
      )..layout();
      expect(e.size!.width, greaterThanOrEqualTo(painter.width - 0.5),
          reason: 'hint is truncated');
    }
  });

  testWidgets('start view when no book', (tester) async {
    final api = FakeLedgerApi();
    await _pump(tester, api);

    expect(find.text('장부 만들기'), findsOneWidget);
    expect(find.text('초대 코드로 합류'), findsOneWidget);

    await tester.ensureVisible(find.text('장부 만들기'));
    await tester.tap(find.text('장부 만들기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final items = api.created.single;
    expect(items.map((e) => e.name), ['월세·관리비', '공과금·통신비', '장보기·외식', '구독료']);
    expect(items.first.kind, LedgerItemKind.fixed);
    expect(items[2].kind, LedgerItemKind.variable);
    // 만든 뒤 첫 화면으로 바뀐다.
    expect(find.text('+ 기록'), findsOneWidget);
  });

  testWidgets('join with an invite code', (tester) async {
    final api = FakeLedgerApi()
      ..joinResult =
          LedgerApiException(LedgerApiException.bookFull, statusCode: 409);
    await _pump(tester, api);

    await tester.enterText(find.byType(TextField).last, 'ab3cd4ef');
    await tester.ensureVisible(find.text('합류'));
    await tester.tap(find.text('합류'));
    await tester.pump();
    expect(api.joinCodes.single, 'AB3CD4EF');
    expect(find.text('이 장부에는 이미 두 사람이 있다.'), findsOneWidget);
  });

  testWidgets('empty partner seat shows 상대', (tester) async {
    await _pump(tester, FakeLedgerApi(month: fakeMonth()));
    expect(find.text('상대'), findsWidgets);
    expect(find.textContaining('상대가 아직 합류하지 않았다'), findsOneWidget);
    expect(find.text('0원'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unpaid with fixed amount records at once with undo',
      (tester) async {
    final api = FakeLedgerApi(
        month: fakeMonth(items: const [
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]));
    await _pump(tester, api);

    await tester.tap(find.text('아직'));
    await tester.pump();
    final e = api.addedEntries.single;
    expect(e.itemId, 7);
    expect(e.amount, 17000);
    expect(e.payerSeat, 2);
    expect(e.spentOn, DateTime(2026, 12, 9));

    // 스낵바가 다 올라온 뒤 누른다.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('되돌리기'));
    await tester.pump();
    expect(api.deletedEntries.single, 501);
  });

  testWidgets('double tap on an unpaid badge records once', (tester) async {
    final api = FakeLedgerApi(
        month: fakeMonth(items: const [
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]));
    api.addEntryGate = Completer<void>();
    await _pump(tester, api);

    await tester.tap(find.text('아직'));
    await tester.pump();
    await tester.tap(find.text('아직'));
    await tester.pump();
    api.addEntryGate!.complete();
    await tester.pump();
    await tester.tap(find.text('아직'));
    await tester.pump();
    expect(api.addedEntries, hasLength(1));
  });

  testWidgets('an unrelated refresh during a request keeps the badge locked',
      (tester) async {
    final api = FakeLedgerApi(
        month: fakeMonth(items: const [
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]));
    api.addEntryGate = Completer<void>();
    await _pump(tester, api);

    await tester.tap(find.text('아직'));
    await tester.pump();
    // 다른 기록이 끝나 화면을 다시 읽었다(새 객체).
    api.monthResult = fakeMonth(items: [
      // ignore: prefer_const_constructors
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]);
    ProviderScope.containerOf(tester.element(find.byType(LedgerPage)))
        .invalidate(ledgerMonthProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('아직'));
    await tester.pump();
    api.addEntryGate!.complete();
    await tester.pump();
    expect(api.addedEntries, hasLength(1));
  });

  testWidgets('badge unlocks when fresh data arrives without a paid change',
      (tester) async {
    final unpaid = fakeMonth(items: const [
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]);
    final api = FakeLedgerApi(month: unpaid);
    await _pump(tester, api);
    // 되돌리기 뒤처럼 다시 읽은 화면도 "아직"이다(서버는 새 객체를 준다).
    api.monthResult = fakeMonth(items: [
      // ignore: prefer_const_constructors
      ItemView(
          id: 7,
          name: '넷플릭스',
          ownerSeat: 2,
          kind: LedgerItemKind.fixed,
          fixedAmount: 17000),
    ]);

    await tester.tap(find.text('아직'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.addedEntries, hasLength(1));
    await tester.tap(find.text('아직'));
    await tester.pump();
    expect(api.addedEntries, hasLength(2));
  });

  testWidgets('reopening the ledger starts at this month', (tester) async {
    final api = FakeLedgerApi(month: _joined);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
            path: '/', builder: (_, __) => const Scaffold(body: Text('LOBBY'))),
        GoRoute(path: '/ledger', builder: (_, __) => const LedgerPage()),
      ],
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ledgerApiProvider.overrideWithValue(api),
        ledgerTodayProvider.overrideWithValue(() => DateTime(2026, 12, 9)),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    router.push('/ledger');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('이전 달'));
    await tester.pumpAndSettle();
    expect(api.monthCalls.last, '2026-11');

    router.pop();
    await tester.pumpAndSettle();
    router.push('/ledger');
    await tester.pumpAndSettle();
    expect(api.monthCalls.last, '2026-12');
  });

  testWidgets('unpaid without fixed amount asks with last month amount',
      (tester) async {
    final api = FakeLedgerApi(month: _joined);
    await _pump(tester, api);

    await tester.tap(find.text('아직'));
    await tester.pumpAndSettle();
    expect(find.text('공과금·통신비 냄'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.descendant(
                of: find.byType(AlertDialog), matching: find.byType(TextField)))
            .controller!
            .text,
        '132000');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(api.addedEntries.single.amount, 132000);
    // 고정비 냄의 낸 사람 기본값은 담당자(지수, seat 2).
    expect(api.addedEntries.single.payerSeat, 2);
  });

  testWidgets('month arrows load the previous month', (tester) async {
    final api = FakeLedgerApi(month: _joined);
    await _pump(tester, api);
    await tester.tap(find.byTooltip('이전 달'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.monthCalls.last, '2026-11');
  });

  testWidgets('item row opens its entries, settings icon opens settings',
      (tester) async {
    await _pump(tester, FakeLedgerApi(month: _joined));
    await tester.tap(find.text('장보기·외식'));
    await tester.pumpAndSettle();
    expect(find.text('ITEM 3'), findsOneWidget);
  });

  testWidgets('settings icon opens settings', (tester) async {
    await _pump(tester, FakeLedgerApi(month: _joined));
    await tester.tap(find.byTooltip('장부 설정'));
    await tester.pumpAndSettle();
    expect(find.text('SETTINGS'), findsOneWidget);
  });

  testWidgets('no overflow on a small phone', (tester) async {
    await _pump(tester, FakeLedgerApi(month: _joined),
        size: const Size(320, 568));
    expect(tester.takeException(), isNull);
  });
}
