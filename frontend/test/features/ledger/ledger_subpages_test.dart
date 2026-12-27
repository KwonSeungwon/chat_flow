import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/ledger/item_entries_page.dart';
import 'package:gossiplog/features/ledger/ledger_settings_page.dart';
import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';
import 'package:gossiplog/features/ledger/state/ledger_provider.dart';

import 'fake_ledger_api.dart';

Widget _app(FakeLedgerApi api, GoRouter router,
        {ThemeMode mode = ThemeMode.light}) =>
    ProviderScope(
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

GoRouter _router() {
  final router = GoRouter(
    initialLocation: '/ledger',
    routes: [
      GoRoute(
        path: '/ledger',
        builder: (_, __) => const Scaffold(body: Text('HOME')),
        routes: [
          GoRoute(
              path: 'settings', builder: (_, __) => const LedgerSettingsPage()),
          GoRoute(
              path: 'item/:id',
              builder: (_, s) =>
                  ItemEntriesPage(itemId: int.parse(s.pathParameters['id']!))),
        ],
      ),
    ],
  );
  return router;
}

Future<void> _pump(WidgetTester tester, FakeLedgerApi api, String initial,
    {Size size = const Size(390, 844),
    ThemeMode mode = ThemeMode.light}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = _router();
  await tester.pumpWidget(_app(api, router, mode: mode));
  // 앱처럼 첫 화면 위에 하위 화면을 push한다.
  router.push(initial);
  await tester.pumpAndSettle();
}

final _entries = [
  EntryView(
      id: 21,
      itemId: 3,
      itemName: '장보기·외식',
      payerSeat: 1,
      ownerSeat: 2,
      cover: true,
      amount: 45000,
      spentOn: DateTime(2026, 12, 7),
      memo: '코스트코'),
  EntryView(
      id: 20,
      itemId: 3,
      itemName: '장보기·외식',
      payerSeat: 2,
      ownerSeat: 2,
      cover: false,
      amount: 23000,
      spentOn: DateTime(2026, 12, 2)),
];

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('item entries list shows cover tag and memo', (tester) async {
    final api =
        FakeLedgerApi(month: fakeMonth(partnerJoined: true, partnerName: '지수'))
          ..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    expect(api.entriesCalls.last, ('2026-12', 3));
    expect(find.text('장보기·외식'), findsOneWidget);
    expect(find.text('45,000원'), findsOneWidget);
    expect(find.text('대신 냄'), findsOneWidget);
    expect(find.text('코스트코'), findsOneWidget);
    expect(find.text('12월 7일 (월)'), findsOneWidget);
  });

  testWidgets('swipe hides an entry and undo cancels the delete',
      (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.drag(find.text('45,000원'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('45,000원'), findsNothing);
    expect(api.deletedEntries, isEmpty);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(api.deletedEntries, isEmpty);
    expect(api.addedEntries, isEmpty);
    expect(find.text('45,000원'), findsOneWidget);
  });

  testWidgets('delete reaches the server once the snackbar closes',
      (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.drag(find.text('45,000원'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(api.deletedEntries, [21]);
  });

  testWidgets('leaving the page commits a pending delete once', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.drag(find.text('45,000원'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(api.deletedEntries, isEmpty);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.deletedEntries, [21]);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(api.deletedEntries, [21]);
  });

  testWidgets('leaving with two pending deletes commits both', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.drag(find.text('45,000원'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    // 하나 남으면 위 합계 카드도 23,000원이라 아래 줄(기록)을 민다.
    await tester.drag(find.text('23,000원').last, const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.deletedEntries, unorderedEquals([21, 20]));

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(api.deletedEntries, hasLength(2));
  });

  testWidgets('screen reader: leaving commits the delete without errors',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.drag(find.text('45,000원'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(api.deletedEntries, [21]);
  });

  testWidgets('settings says so when all items cannot load', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())
      ..itemsError = LedgerApiException('OFFLINE');
    await _pump(tester, api, '/ledger/settings');
    expect(find.textContaining('보관한 항목을 불러오지 못했다'), findsOneWidget);
  });

  testWidgets('archived item hides its add button', (tester) async {
    final items = [
      for (final i in fakeItems)
        i.id == 3
            ? ItemView(
                id: 3,
                name: i.name,
                ownerSeat: i.ownerSeat,
                kind: i.kind,
                archived: true,
                monthTotal: i.monthTotal,
                count: i.count)
            : i,
    ];
    final api = FakeLedgerApi(month: fakeMonth(items: items))
      ..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');
    expect(find.text('+ 장보기·외식 기록'), findsNothing);
  });

  testWidgets('settings lists archived items and can unarchive them',
      (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())
      ..itemsResult = [
        ...fakeItems,
        const ItemView(
            id: 8,
            name: '적금',
            ownerSeat: 1,
            kind: LedgerItemKind.variable,
            archived: true),
      ];
    await _pump(tester, api, '/ledger/settings');

    await tester.ensureVisible(find.text('적금'));
    await tester.tap(find.text('적금'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('보관 풀기'));
    await tester.pumpAndSettle();
    expect(api.patchedItems.single.$1, 8);
    expect(api.patchedItems.single.$2, {'archived': false});
  });

  testWidgets('기타 dialog offers only the name', (tester) async {
    await _pump(tester, FakeLedgerApi(month: fakeMonth()), '/ledger/settings');
    await tester.ensureVisible(find.text('기타'));
    await tester.tap(find.text('기타'));
    await tester.pumpAndSettle();
    expect(find.text('고정 금액 (선택)'), findsNothing);
    expect(find.text('고정비'), findsNothing);
  });

  testWidgets('tap an entry opens the sheet in edit mode', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth())..entriesResult = _entries;
    await _pump(tester, api, '/ledger/item/3');

    await tester.tap(find.text('23,000원'));
    await tester.pumpAndSettle();
    expect(find.text('저장하고 하나 더'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ledger-key-back')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    expect(api.patchedEntries.single.$1, 20);
    expect(api.patchedEntries.single.$2.amount, 2300);
  });

  testWidgets('settings shows invite code and copies it', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await _pump(tester, FakeLedgerApi(month: fakeMonth()), '/ledger/settings');
    expect(find.text('AB3CD4EF'), findsOneWidget);
    expect(find.text('합류 전'), findsOneWidget);
    await tester.tap(find.byTooltip('초대 코드 복사'));
    await tester.pump();
    expect(copied, 'AB3CD4EF');
  });

  testWidgets('settings adds an item', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth());
    await _pump(tester, api, '/ledger/settings');

    await tester.ensureVisible(find.text('항목 추가'));
    await tester.tap(find.text('항목 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(TextField))
            .first,
        '보험료');
    await tester.pump();
    await tester.tap(find.text('고정비'));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    final added = api.addedItems.single;
    expect(added.name, '보험료');
    expect(added.kind, LedgerItemKind.fixed);
    expect(added.ownerSeat, 1);
  });

  testWidgets('settings archives an item', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth());
    await _pump(tester, api, '/ledger/settings');

    await tester.ensureVisible(find.text('구독료'));
    await tester.tap(find.text('구독료'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('보관'));
    await tester.pumpAndSettle();
    expect(api.patchedItems.single.$1, 4);
    expect(api.patchedItems.single.$2, {'archived': true});
  });

  testWidgets('기타 cannot be archived', (tester) async {
    await _pump(tester, FakeLedgerApi(month: fakeMonth()), '/ledger/settings');
    await tester.ensureVisible(find.text('기타'));
    await tester.tap(find.text('기타'));
    await tester.pumpAndSettle();
    expect(find.text('보관'), findsNothing);
  });

  testWidgets('leave asks first, then leaves and goes home', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth());
    await _pump(tester, api, '/ledger/settings');

    await tester.ensureVisible(find.text('장부 나가기'));
    // 카드로 나눠 길어져서 스크롤 범위가 다 잡힐 때까지 기다린다.
    await tester.pumpAndSettle();
    await tester.tap(find.text('장부 나가기'));
    await tester.pumpAndSettle();
    expect(api.leaveCalls, 0);
    await tester.tap(find.text('나가기'));
    await tester.pumpAndSettle();
    expect(api.leaveCalls, 1);
    expect(find.text('HOME'), findsOneWidget);
  });

  Finder dueField() => find.byKey(const ValueKey('ledger-due-day'));

  testWidgets('settings adds a fixed item with a due day', (tester) async {
    final api = FakeLedgerApi(month: fakeMonth());
    await _pump(tester, api, '/ledger/settings');

    await tester.ensureVisible(find.text('항목 추가'));
    await tester.tap(find.text('항목 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(TextField))
            .first,
        '보험료');
    await tester.tap(find.text('고정비'));
    await tester.pump();
    await tester.enterText(dueField(), '25');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(api.addedItems.single.dueDay, 25);
  });

  testWidgets('variable items have no due day field', (tester) async {
    await _pump(tester, FakeLedgerApi(month: fakeMonth()), '/ledger/settings');
    await tester.ensureVisible(find.text('항목 추가'));
    await tester.tap(find.text('항목 추가'));
    await tester.pumpAndSettle();
    expect(dueField(), findsNothing);
  });

  testWidgets('settings changes, clears and validates a due day',
      (tester) async {
    final api = FakeLedgerApi(
        month: fakeMonth(items: const [
      ItemView(
          id: 1,
          name: '월세·관리비',
          ownerSeat: 1,
          kind: LedgerItemKind.fixed,
          dueDay: 25),
    ]));
    await _pump(tester, api, '/ledger/settings');

    Future<void> open() async {
      await tester.tap(find.text('월세·관리비'));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.enterText(dueField(), '32');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
            .onPressed,
        isNull);
    await tester.enterText(dueField(), '27');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(api.patchedItems.last.$2, {'dueDay': 27});

    await open();
    await tester.enterText(dueField(), '');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(api.patchedItems.last.$2, {'clearDueDay': true});
  });

  testWidgets('switching to variable clears the due day', (tester) async {
    final api = FakeLedgerApi(
        month: fakeMonth(items: const [
      ItemView(
          id: 1,
          name: '월세·관리비',
          ownerSeat: 1,
          kind: LedgerItemKind.fixed,
          dueDay: 25),
    ]));
    await _pump(tester, api, '/ledger/settings');
    await tester.tap(find.text('월세·관리비'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('변동비'));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(api.patchedItems.last.$2, {'kind': 'VARIABLE', 'clearDueDay': true});
  });

  group('layout', () {
    const sizes = [Size(390, 844), Size(390, 664), Size(1180, 820)];
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in sizes) {
        testWidgets(
            'item and settings fit ${size.width}x${size.height} ${mode.name}',
            (tester) async {
          final api = FakeLedgerApi(month: fakeMonth(partnerJoined: true))
            ..entriesResult = _entries;
          await _pump(tester, api, '/ledger/item/3', size: size, mode: mode);
          expect(find.text('코스트코'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _pump(tester, api, '/ledger/settings', size: size, mode: mode);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
