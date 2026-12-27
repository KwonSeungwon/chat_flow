// 고정비 납부일 정렬·배지, 지난달 대비 증감, 달력 보기, 화면 크기별 넘침.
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

Widget _app(FakeLedgerApi api, {ThemeMode mode = ThemeMode.light}) {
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
  await tester.pumpWidget(_app(api, mode: mode));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

const _items = [
  ItemView(
      id: 1,
      name: '월세·관리비',
      ownerSeat: 1,
      kind: LedgerItemKind.fixed,
      fixedAmount: 650000,
      dueDay: 25,
      prevMonthTotal: 650000),
  ItemView(
      id: 2,
      name: '공과금·통신비',
      ownerSeat: 2,
      kind: LedgerItemKind.fixed,
      dueDay: 5,
      lastMonthAmount: 132000,
      prevMonthTotal: 132000),
  ItemView(
      id: 3,
      name: '구독료',
      ownerSeat: 1,
      kind: LedgerItemKind.fixed,
      fixedAmount: 17000,
      dueDay: 11),
  ItemView(
      id: 4,
      name: '인터넷',
      ownerSeat: 2,
      kind: LedgerItemKind.fixed,
      dueDay: 1,
      paid: true,
      monthTotal: 33000,
      count: 1,
      prevMonthTotal: 30000),
  ItemView(
      id: 5,
      name: '장보기·외식',
      ownerSeat: 2,
      kind: LedgerItemKind.variable,
      monthTotal: 184000,
      count: 6,
      prevMonthTotal: 150000),
  ItemView(
      id: 9,
      name: '기타',
      ownerSeat: null,
      kind: LedgerItemKind.variable,
      other: true),
];

MonthView _month({String month = '2026-12'}) {
  final v = fakeMonth(
    month: month,
    partnerJoined: true,
    partnerName: '지수',
    myTotal: 100000,
    partnerTotal: 117000,
    prevTotal: 165000,
    items: _items,
    covers: const [CoverView(payerSeat: 2, ownerSeat: 1, amount: 12000)],
  );
  return v;
}

final _entries = [
  EntryView(
      id: 11,
      itemId: 5,
      itemName: '장보기·외식',
      payerSeat: 1,
      ownerSeat: 2,
      cover: true,
      amount: 68000,
      spentOn: DateTime(2026, 12, 3),
      memo: '마트'),
  EntryView(
      id: 12,
      itemId: 9,
      itemName: '기타',
      payerSeat: 2,
      ownerSeat: null,
      cover: false,
      amount: 12000,
      spentOn: DateTime(2026, 12, 3)),
  EntryView(
      id: 13,
      itemId: 4,
      itemName: '인터넷',
      payerSeat: 2,
      ownerSeat: 2,
      cover: false,
      amount: 33000,
      spentOn: DateTime(2026, 12, 1)),
];

FakeLedgerApi _api({String month = '2026-12'}) =>
    FakeLedgerApi(month: _month(month: month))..entriesResult = _entries;

Future<void> _openCalendar(WidgetTester tester) async {
  await tester.tap(find.text('달력'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

List<String> _fixedOrder(WidgetTester tester) {
  const names = ['월세·관리비', '공과금·통신비', '구독료', '인터넷'];
  final found = [
    for (final n in names) (n, tester.getTopLeft(find.text(n)).dy),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final f in found) f.$1];
}

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('fixed costs by due day', () {
    testWidgets('this month: overdue, soon, the rest, then paid',
        (tester) async {
      await _pump(tester, _api());
      expect(_fixedOrder(tester), ['공과금·통신비', '구독료', '월세·관리비', '인터넷']);
      expect(find.text('지남'), findsOneWidget);
      expect(find.text('곧'), findsOneWidget);
      // 배지는 상태만 말한다. 담당자 이름을 붙이지 않는다.
      expect(find.textContaining('지수 지남'), findsNothing);
    });

    testWidgets('a finished month shows no overdue or soon badge',
        (tester) async {
      final api = _api();
      await _pump(tester, api);
      api.monthResult = _month(month: '2026-11');
      await tester.tap(find.byTooltip('이전 달'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('2026년 11월'), findsOneWidget);
      expect(find.text('지남'), findsNothing);
      expect(find.text('곧'), findsNothing);
      expect(_fixedOrder(tester), ['공과금·통신비', '구독료', '월세·관리비', '인터넷']);
    });
  });

  group('month over month', () {
    testWidgets('whole-book delta under the total, per item, never per person',
        (tester) async {
      await _pump(tester, _api());
      expect(find.text('217,000원'), findsOneWidget); // 장부 전체
      expect(find.text('지난달보다 ▲52,000원'), findsOneWidget);
      expect(find.text('지난달 전체 165,000원'), findsOneWidget);
      // 사람별 합계 옆에는 증감이 없다.
      expect(find.textContaining('지난달보다'), findsOneWidget);
      expect(find.text('▲34,000'), findsOneWidget); // 장보기
      expect(find.text('▲3,000'), findsOneWidget); // 인터넷(냄)
      // 아직 안 낸 월세는 증감을 보이지 않는다.
      expect(find.text('▼650,000'), findsNothing);
    });
  });

  testWidgets('a row keeps its badge state when paid moves it down',
      (tester) async {
    final api = _api();
    await _pump(tester, api);
    Finder badgeOf(int id) => find.descendant(
        of: find.byKey(ValueKey('ledger-item-$id')),
        matching: find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == '_PaidBadge'));
    final before = tester.state(badgeOf(2));

    // 공과금(지남)을 냈다: 맨 위에서 냄 묶음으로 내려간다.
    api.monthResult = fakeMonth(
      partnerJoined: true,
      partnerName: '지수',
      items: [
        for (final i in _items)
          i.id == 2
              ? ItemView(
                  id: 2,
                  name: i.name,
                  ownerSeat: i.ownerSeat,
                  kind: i.kind,
                  dueDay: i.dueDay,
                  paid: true,
                  monthTotal: 132000,
                  count: 1)
              : i,
      ],
    );
    ProviderScope.containerOf(tester.element(find.byType(LedgerPage)))
        .invalidate(ledgerMonthProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(); // 다시 읽은 값으로 한 번 더 그린다.
    expect(_fixedOrder(tester), ['구독료', '월세·관리비', '인터넷', '공과금·통신비']);
    expect(identical(tester.state(badgeOf(2)), before), isTrue);
  });

  testWidgets('ratio bar segments are visible', (tester) async {
    await _pump(tester, _api());
    for (final seat in [1, 2]) {
      final size = tester.getSize(find.byKey(ValueKey('ledger-ratio-$seat')));
      expect(size.height, 8);
      expect(size.width, greaterThan(0));
    }
  });

  group('calendar', () {
    testWidgets('shows day totals and due days, paid and unpaid apart',
        (tester) async {
      final api = _api();
      await _pump(tester, api);
      await _openCalendar(tester);

      expect(api.entriesCalls.last, ('2026-12', null));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('ledger-day-3')),
              matching: find.text('8만')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('ledger-day-1')),
              matching: find.text('3.3만')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('ledger-due-25-1-unpaid')), findsOneWidget);
      expect(find.byKey(const ValueKey('ledger-due-1-4-paid')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('ledger-due-5-2-unpaid')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a day opens its records and a prefilled entry',
        (tester) async {
      final api = _api();
      await _pump(tester, api);
      await _openCalendar(tester);

      await tester.tap(find.byKey(const ValueKey('ledger-day-3')));
      await tester.pumpAndSettle();
      expect(find.text('12월 3일 (목)'), findsOneWidget);
      expect(find.text('80,000원'), findsOneWidget);
      expect(find.text('마트'), findsOneWidget);
      expect(find.text('대신 냄'), findsOneWidget);
      expect(find.text('68,000원'), findsOneWidget);

      await tester.tap(find.text('+ 이 날짜로 기록'));
      await tester.pumpAndSettle();
      expect(find.text('12월 3일'), findsOneWidget); // 날짜 칩
      await tester.tap(find.byKey(const ValueKey('ledger-key-5')));
      await tester.tap(find.byKey(const ValueKey('ledger-key-000')));
      await tester.pump();
      await tester.tap(find.widgetWithText(ChoiceChip, '구독료'));
      await tester.pump();
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(api.addedEntries.single.spentOn, DateTime(2026, 12, 3));
      expect(api.addedEntries.single.amount, 5000);
    });

    testWidgets('a day with no records says so and shows its due item',
        (tester) async {
      await _pump(tester, _api());
      await _openCalendar(tester);
      await tester.tap(find.byKey(const ValueKey('ledger-day-5')));
      await tester.pumpAndSettle();
      expect(find.text('이 날 적은 기록이 없다.'), findsOneWidget);
      expect(find.textContaining('무지출'), findsNothing);
      expect(find.text('공과금·통신비 납부일'), findsOneWidget);
      expect(find.text('+ 이 날짜로 기록'), findsOneWidget);
    });

    testWidgets('a future day cannot be recorded', (tester) async {
      await _pump(tester, _api());
      await _openCalendar(tester);
      await tester.tap(find.byKey(const ValueKey('ledger-day-25')));
      await tester.pumpAndSettle();
      expect(find.text('월세·관리비 납부일'), findsOneWidget);
      expect(find.text('+ 이 날짜로 기록'), findsNothing);
    });

    testWidgets('list and calendar switch back', (tester) async {
      await _pump(tester, _api());
      await _openCalendar(tester);
      expect(find.text('고정비'), findsNothing);
      await tester.tap(find.text('목록'));
      await tester.pump();
      expect(find.text('고정비'), findsOneWidget);
    });
  });

  testWidgets('entry save buttons are on screen on a short phone',
      (tester) async {
    await _pump(tester, _api(), size: const Size(390, 664));
    await tester.tap(find.text('+ 기록'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('저장하고 하나 더')).dy,
        lessThanOrEqualTo(664));
  });

  group('layout', () {
    const sizes = [Size(390, 844), Size(390, 664), Size(1180, 820)];
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in sizes) {
        testWidgets('no overflow ${size.width}x${size.height} ${mode.name}',
            (tester) async {
          await _pump(tester, _api(), size: size, mode: mode);
          expect(tester.takeException(), isNull);
          await _openCalendar(tester);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const ValueKey('ledger-day-3')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('+ 이 날짜로 기록'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('start view fits ${size.width}x${size.height} ${mode.name}',
            (tester) async {
          await _pump(tester, FakeLedgerApi(), size: size, mode: mode);
          expect(find.text('장부 만들기'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
