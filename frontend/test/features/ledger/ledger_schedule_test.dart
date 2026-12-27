import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';
import 'package:gossiplog/features/ledger/state/ledger_schedule.dart';

ItemView _fixed(int id, {int? dueDay, bool paid = false, int prev = 0}) =>
    ItemView(
      id: id,
      name: '고정$id',
      ownerSeat: 1,
      kind: LedgerItemKind.fixed,
      dueDay: dueDay,
      paid: paid,
      monthTotal: paid ? 10000 : 0,
      count: paid ? 1 : 0,
      prevMonthTotal: prev,
    );

EntryView _entry(int id, DateTime d, int amount) => EntryView(
      id: id,
      itemId: 1,
      itemName: '장보기',
      payerSeat: 1,
      ownerSeat: 1,
      cover: false,
      amount: amount,
      spentOn: d,
    );

void main() {
  group('due date', () {
    test('a due day the month does not have falls on its last day', () {
      expect(dueDateIn('2027-02', 30), DateTime(2027, 2, 28));
      expect(dueDateIn('2028-02', 31), DateTime(2028, 2, 29));
      expect(dueDateIn('2026-04', 31), DateTime(2026, 4, 30));
      expect(dueDateIn('2026-12', 25), DateTime(2026, 12, 25));
    });

    test('status boundaries are measured from today', () {
      final today = DateTime(2026, 12, 9);
      DueStatus s(int day) =>
          dueStatus(_fixed(1, dueDay: day), '2026-12', today);
      expect(s(8), DueStatus.overdue);
      expect(s(9), DueStatus.soon); // 오늘이 납부일
      expect(s(12), DueStatus.soon); // 3일 뒤까지 곧
      expect(s(13), DueStatus.upcoming);
    });

    test('paid and no-due-day items never get a badge', () {
      final today = DateTime(2026, 12, 9);
      expect(dueStatus(_fixed(1, dueDay: 1, paid: true), '2026-12', today),
          DueStatus.paid);
      expect(dueStatus(_fixed(1), '2026-12', today), DueStatus.upcoming);
    });

    test('a finished month has no overdue or soon', () {
      final today = DateTime(2026, 12, 9);
      expect(dueStatus(_fixed(1, dueDay: 5), '2026-11', today),
          DueStatus.upcoming);
      expect(dueStatus(_fixed(1, dueDay: 30), '2026-11', today),
          DueStatus.upcoming);
    });

    test('clamped day counts for the badge (Feb 30 is Feb 28)', () {
      expect(dueStatus(_fixed(1, dueDay: 30), '2027-02', DateTime(2027, 2, 27)),
          DueStatus.soon);
      expect(dueStatus(_fixed(1, dueDay: 30), '2027-02', DateTime(2027, 3, 1)),
          DueStatus.upcoming);
    });
  });

  group('fixed sort', () {
    test('overdue, then soon, then other unpaid, then paid; each by due day',
        () {
      final today = DateTime(2026, 12, 9);
      final items = [
        _fixed(1, dueDay: 25, paid: true),
        _fixed(2, dueDay: 20),
        _fixed(3),
        _fixed(4, dueDay: 11),
        _fixed(5, dueDay: 5),
        _fixed(6, dueDay: 2),
        _fixed(7, dueDay: 9),
        _fixed(8, dueDay: 1, paid: true),
      ];
      expect(sortFixedItems(items, '2026-12', today).map((i) => i.id),
          [6, 5, 7, 4, 2, 3, 8, 1]);
    });

    test('a finished month sorts unpaid before paid by due day only', () {
      final today = DateTime(2026, 12, 9);
      final items = [
        _fixed(1, dueDay: 25, paid: true),
        _fixed(2, dueDay: 20),
        _fixed(3, dueDay: 2),
      ];
      expect(
          sortFixedItems(items, '2026-11', today).map((i) => i.id), [3, 2, 1]);
    });
  });

  group('month over month', () {
    test('delta text', () {
      expect(deltaText(852000, 800000), '▲52,000');
      expect(deltaText(700000, 800000), '▼100,000');
      expect(deltaText(800000, 800000), '같음');
      expect(deltaText(0, 0), isNull);
    });

    test('item delta only when last month had records, fixed only once paid',
        () {
      expect(itemDeltaText(_fixed(1, prev: 10000)), isNull); // 아직 안 냄
      expect(itemDeltaText(_fixed(1, paid: true, prev: 8000)), '▲2,000');
      expect(itemDeltaText(_fixed(1, paid: true)), isNull);
      const variable = ItemView(
          id: 2,
          name: '장보기',
          ownerSeat: 2,
          kind: LedgerItemKind.variable,
          monthTotal: 30000,
          prevMonthTotal: 50000);
      expect(itemDeltaText(variable), '▼20,000');
    });
  });

  group('calendar', () {
    test('cells start on Sunday', () {
      final cells = calendarCells('2026-12'); // 12월 1일은 화요일
      expect(cells.take(2), [null, null]);
      expect(cells[2], DateTime(2026, 12, 1));
      expect(cells.whereType<DateTime>().length, 31);
      expect(cells.length % 7, 0);
    });

    test('entries are summed per day of the month', () {
      final days = dayTotals([
        _entry(1, DateTime(2026, 12, 9), 68000),
        _entry(2, DateTime(2026, 12, 9), 12000),
        _entry(3, DateTime(2026, 12, 1), 5000),
        _entry(4, DateTime(2026, 11, 30), 9000),
      ], '2026-12');
      expect(days, {9: 80000, 1: 5000});
    });

    test('due days map fixed items onto the clamped day', () {
      final due = dueByDay([
        _fixed(1, dueDay: 31),
        _fixed(2, dueDay: 5, paid: true),
        _fixed(3),
        const ItemView(
            id: 4,
            name: '장보기',
            ownerSeat: 1,
            kind: LedgerItemKind.variable,
            dueDay: 3),
      ], '2026-11');
      expect(due.keys.toList()..sort(), [5, 30]);
      expect(due[30]!.single.id, 1);
      expect(due[5]!.single.paid, isTrue);
    });

    test('compact amounts fit a calendar cell', () {
      expect(compactWon(9500), '9,500');
      expect(compactWon(68000), '6.8만');
      expect(compactWon(850000), '85만');
      expect(compactWon(1234567), '123만');
      expect(compactWon(100000000), '1억');
      expect(compactWon(160000000), '1.6억');
    });
  });
}
