// 첫 화면 고정비 순서·납부 배지, 지난달 대비 증감, 달력 묶기. 모두 화면에서
// 계산한다(서버 API는 그대로). "오늘"은 ledgerTodayProvider의 Asia/Seoul 날짜다.

import '../widgets/ledger_style.dart';
import 'ledger_models.dart';

/// 고정비 납부 상태. 지남·곧은 이번 달을 볼 때만 나온다.
enum DueStatus { overdue, soon, upcoming, paid }

/// 곧: 오늘부터 이 날수 뒤까지 납부일이면.
const soonDays = 3;

(int, int) _ym(String month) {
  final p = month.split('-');
  return (int.parse(p[0]), int.parse(p[1]));
}

/// 그 달의 납부일. 그 달에 없는 날(2월 30일 등)은 말일로 옮긴다.
DateTime dueDateIn(String month, int dueDay) {
  final (y, m) = _ym(month);
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, dueDay > last ? last : dueDay);
}

bool isMonthOf(String month, DateTime today) {
  final (y, m) = _ym(month);
  return y == today.year && m == today.month;
}

DueStatus dueStatus(ItemView item, String month, DateTime today) {
  if (item.paid) return DueStatus.paid;
  final day = item.dueDay;
  if (day == null || !isMonthOf(month, today)) return DueStatus.upcoming;
  // 서머타임이 있는 시간대에서도 날수가 어긋나지 않게 UTC 날짜로 센다.
  final d = dueDateIn(month, day);
  final due = DateTime.utc(d.year, d.month, d.day);
  final t = DateTime.utc(today.year, today.month, today.day);
  if (due.isBefore(t)) return DueStatus.overdue;
  return due.difference(t).inDays <= soonDays
      ? DueStatus.soon
      : DueStatus.upcoming;
}

/// 지남 → 곧 → 나머지 아직 → 냄. 묶음 안에서는 납부일 순(없으면 뒤), 같으면 원래 순서.
List<ItemView> sortFixedItems(
    List<ItemView> items, String month, DateTime today) {
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final s = dueStatus(a.$2, month, today)
        .index
        .compareTo(dueStatus(b.$2, month, today).index);
    if (s != 0) return s;
    final d = (a.$2.dueDay ?? 99).compareTo(b.$2.dueDay ?? 99);
    return d != 0 ? d : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// `▲52,000` / `▼52,000` / `같음`. 둘 다 0이면 null.
String? deltaText(int current, int previous) {
  if (current == 0 && previous == 0) return null;
  final diff = current - previous;
  if (diff == 0) return '같음';
  return '${diff > 0 ? '▲' : '▼'}${groupDigits(diff.abs())}';
}

/// 항목 줄 증감. 지난달 기록이 있을 때만, 고정비는 이번 달에 낸 뒤에만 보인다.
String? itemDeltaText(ItemView item) {
  if (item.prevMonthTotal == 0) return null;
  if (item.isFixed && !item.paid) return null;
  return deltaText(item.monthTotal, item.prevMonthTotal);
}

/// 달력 칸. 일요일부터 시작하고 앞뒤 빈칸은 null, 7의 배수 길이.
List<DateTime?> calendarCells(String month) {
  final (y, m) = _ym(month);
  final first = DateTime(y, m);
  final days = DateTime(y, m + 1, 0).day;
  final lead = first.weekday % 7; // 일=0
  final cells = <DateTime?>[
    for (var i = 0; i < lead; i++) null,
    for (var d = 1; d <= days; d++) DateTime(y, m, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

/// 그 달 날짜(일) → 기록 합.
Map<int, int> dayTotals(List<EntryView> entries, String month) {
  final (y, m) = _ym(month);
  final out = <int, int>{};
  for (final e in entries) {
    if (e.spentOn.year != y || e.spentOn.month != m) continue;
    out.update(e.spentOn.day, (v) => v + e.amount, ifAbsent: () => e.amount);
  }
  return out;
}

/// 그 달 날짜(일) → 그날이 납부일인 고정비(말일 보정).
Map<int, List<ItemView>> dueByDay(List<ItemView> items, String month) {
  final out = <int, List<ItemView>>{};
  for (final i in items) {
    if (!i.isFixed || i.dueDay == null) continue;
    out.putIfAbsent(dueDateIn(month, i.dueDay!).day, () => []).add(i);
  }
  return out;
}

/// 달력 칸에 들어가는 짧은 금액. 1만 미만은 그대로, 그 위는 만·억 단위.
String compactWon(int n) {
  String trim(double v) {
    final s = v >= 10 ? v.round().toString() : v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (n < 10000) return groupDigits(n);
  if (n < 100000000) return '${trim(n / 10000)}만';
  return '${trim(n / 100000000)}억';
}
