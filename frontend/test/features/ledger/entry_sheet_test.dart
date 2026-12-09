import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_provider.dart';
import 'package:gossiplog/features/ledger/widgets/entry_sheet.dart';

import 'package:gossiplog/features/ledger/state/ledger_models.dart';

import 'fake_ledger_api.dart';

Widget _app(FakeLedgerApi api, {MonthView? view}) => ProviderScope(
      overrides: [
        ledgerApiProvider.overrideWithValue(api),
        ledgerTodayProvider.overrideWithValue(() => DateTime(2026, 12, 9)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showEntrySheet(context, view: view ?? fakeMonth()),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester tester, FakeLedgerApi api,
    {MonthView? view}) async {
  // iPhone 13/14 화면 크기.
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(api, view: view));
  await tester.tap(find.text('OPEN'));
  await tester.pumpAndSettle();
}

Future<void> _keys(WidgetTester tester, List<String> keys) async {
  for (final k in keys) {
    await tester.tap(find.byKey(ValueKey('ledger-key-$k')));
    await tester.pump();
  }
}

String _amount(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('ledger-amount'))).data!;

FilledButton _saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, '저장'));

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('entry sheet saves in three taps', (tester) async {
    final api = FakeLedgerApi();
    await _open(tester, api);

    await _keys(tester, ['6', '8', '000']);
    expect(_amount(tester), '68,000');
    await tester.tap(find.text('장보기·외식'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();

    final e = api.addedEntries.single;
    expect(e.amount, 68000);
    expect(e.itemId, 3);
    expect(e.spentOn, DateTime(2026, 12, 9));
    // 변동비 낸 사람 기본값은 기록하는 사람.
    expect(e.payerSeat, 1);
    expect(e.memo, isNull);
    expect(find.text('OPEN'), findsOneWidget);
    expect(find.byKey(const ValueKey('ledger-key-6')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('save and add another keeps date and item', (tester) async {
    final api = FakeLedgerApi();
    await _open(tester, api);

    await _keys(tester, ['5', '0', '0', '0']);
    await tester.tap(find.text('구독료'));
    await tester.tap(find.text('어제'));
    await tester.enterText(find.byType(TextField), '넷플릭스');
    await tester.pump();
    await tester.tap(find.text('저장하고 하나 더'));
    await tester.pumpAndSettle();

    expect(api.addedEntries.single.amount, 5000);
    expect(api.addedEntries.single.spentOn, DateTime(2026, 12, 8));
    expect(api.addedEntries.single.memo, '넷플릭스');
    expect(find.text('저장됨'), findsOneWidget);
    // 금액·메모만 비우고 시트는 열린 채로 남는다.
    expect(_amount(tester), '0');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);

    await _keys(tester, ['1', '2', '000']);
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();

    expect(api.addedEntries, hasLength(2));
    expect(api.addedEntries[1].amount, 12000);
    expect(api.addedEntries[1].itemId, 4);
    expect(api.addedEntries[1].spentOn, DateTime(2026, 12, 8));
    expect(api.addedEntries[1].memo, isNull);
  });

  testWidgets('zero amount disables save', (tester) async {
    final api = FakeLedgerApi();
    await _open(tester, api);

    await tester.tap(find.text('장보기·외식'));
    await tester.pump();
    expect(_saveButton(tester).onPressed, isNull);

    await _keys(tester, ['0', '000']);
    expect(_saveButton(tester).onPressed, isNull);

    await _keys(tester, ['7']);
    expect(_saveButton(tester).onPressed, isNotNull);
    await _keys(tester, ['back']);
    expect(_saveButton(tester).onPressed, isNull);
    expect(api.addedEntries, isEmpty);
  });

  testWidgets('amount without an item cannot be saved', (tester) async {
    final api = FakeLedgerApi();
    await _open(tester, api);
    await _keys(tester, ['3', '000']);
    expect(_saveButton(tester).onPressed, isNull);
  });

  testWidgets('fixed item defaults payer to its owner', (tester) async {
    final api = FakeLedgerApi();
    await _open(tester, api);
    await _keys(tester, ['9', '000']);
    await tester.tap(find.text('공과금·통신비'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '저장'));
    await tester.pumpAndSettle();
    expect(api.addedEntries.single.payerSeat, 2);
  });

  testWidgets('my items come first and 기타 last', (tester) async {
    await _open(tester, FakeLedgerApi());
    final xs = ['월세·관리비', '구독료', '공과금·통신비', '장보기·외식', '기타']
        .map((t) => tester.getTopLeft(find.text(t)))
        .toList();
    // 칩은 줄바꿈하며 왼쪽→오른쪽, 위→아래로 놓인다.
    for (var i = 1; i < xs.length; i++) {
      final before = xs[i - 1];
      final now = xs[i];
      expect(now.dy > before.dy || (now.dy == before.dy && now.dx > before.dx),
          isTrue,
          reason: 'chip $i out of order');
    }
  });

  testWidgets('archived items are not offered as chips', (tester) async {
    final items = [
      ...fakeItems,
      const ItemView(
          id: 7,
          name: '보관한 적금',
          ownerSeat: 1,
          kind: LedgerItemKind.variable,
          archived: true,
          monthTotal: 1000,
          count: 1),
    ];
    await _open(tester, FakeLedgerApi(), view: fakeMonth(items: items));
    expect(find.text('구독료'), findsOneWidget);
    expect(find.text('보관한 적금'), findsNothing);
  });
}
