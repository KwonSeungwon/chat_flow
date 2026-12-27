import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ledger_models.dart';
import '../state/ledger_provider.dart';
import '../state/ledger_schedule.dart';
import 'entry_sheet.dart';
import 'ledger_style.dart';

const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

/// 첫 화면 달력 보기. 날짜마다 기록 합계와 고정비 납부일(아직·냄)을 보이고,
/// 날짜를 누르면 그날 기록 시트를 연다.
class LedgerCalendarCard extends ConsumerWidget {
  const LedgerCalendarCard({super.key, required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(ledgerTodayProvider)();
    final async = ref.watch(monthEntriesProvider);
    final totals = dayTotals(async.valueOrNull ?? const [], view.month);
    final due = dueByDay(view.items, view.month);
    final cells = calendarCells(view.month);
    final muted = LedgerColors.muted(context);

    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final w in _weekdays)
                Expanded(
                  child: Text(w,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < cells.length; r += 7)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final d in cells.sublist(r, r + 7))
                  Expanded(
                    child: d == null
                        ? const SizedBox(height: 62)
                        : _DayCell(
                            view: view,
                            date: d,
                            total: totals[d.day] ?? 0,
                            due: due[d.day] ?? const [],
                            today: today,
                          ),
                  ),
              ],
            ),
          if (async.hasError && !async.hasValue)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text('기록을 불러오지 못했다.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 13)),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(monthEntriesProvider),
                    child: const Text('다시 시도'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _Legend(mark: _DueMark(paid: false), label: '납부일 아직'),
                _Legend(mark: _DueMark(paid: true), label: '납부일 냄'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.mark, required this.label});

  final Widget mark;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 6),
        Text(label,
            style:
                TextStyle(color: LedgerColors.muted(context), fontSize: 12)),
      ],
    );
  }
}

/// 납부일 표시. 아직은 빈 고리, 냄은 인주색 점.
class _DueMark extends StatelessWidget {
  const _DueMark({super.key, required this.paid});

  final bool paid;

  @override
  Widget build(BuildContext context) {
    final seal = LedgerColors.seal(context);
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: paid ? seal : null,
        border: paid
            ? null
            : Border.all(color: LedgerColors.muted(context), width: 1.4),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.view,
    required this.date,
    required this.total,
    required this.due,
    required this.today,
  });

  final MonthView view;
  final DateTime date;
  final int total;
  final List<ItemView> due;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final isToday = DateUtils.isSameDay(date, today);
    final future = date.isAfter(today);
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final label = StringBuffer('${date.month}월 ${date.day}일');
    if (total > 0) label.write(', 기록 ${won(total)}');
    for (final i in due) {
      label.write(', ${i.name} 납부일 ${i.paid ? '냄' : '아직'}');
    }

    return Semantics(
      button: true,
      label: label.toString(),
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('ledger-day-${date.day}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => showDaySheet(context, view: view, date: date),
        child: SizedBox(
          height: 62,
          child: Column(
            children: [
              const SizedBox(height: 4),
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: isToday
                    ? BoxDecoration(
                        color: LedgerColors.accent(context),
                        shape: BoxShape.circle)
                    : null,
                child: Text('${date.day}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                      fontFeatures: ledgerFigures,
                      color: isToday
                          ? LedgerColors.onAccent(context)
                          : future
                              ? muted.withAlpha(150)
                              : ink,
                    )),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 14,
                child: total == 0
                    ? null
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(compactWon(total),
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: ledgerFigures,
                                color: ink)),
                      ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final i in due.take(3))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: _DueMark(
                          key: ValueKey(
                              'ledger-due-${date.day}-${i.id}-${i.paid ? 'paid' : 'unpaid'}'),
                          paid: i.paid),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 그날 기록 시트: 납부일인 고정비, 그날 기록, "+ 이 날짜로 기록".
Future<void> showDaySheet(BuildContext context,
    {required MonthView view, required DateTime date}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _DaySheet(fallback: view, date: date),
  );
}

class _DaySheet extends ConsumerWidget {
  const _DaySheet({required this.fallback, required this.date});

  final MonthView fallback;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 시트를 연 채로 기록하면 새로 읽은 값으로 바뀐다.
    final view = ref.watch(ledgerMonthProvider).valueOrNull ?? fallback;
    final today = ref.watch(ledgerTodayProvider)();
    final entries = [
      for (final e
          in ref.watch(monthEntriesProvider).valueOrNull ?? const <EntryView>[])
        if (DateUtils.isSameDay(e.spentOn, date)) e,
    ];
    final due = dueByDay(view.items, view.month)[date.day] ?? const [];
    final total = entries.fold(0, (sum, e) => sum + e.amount);
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final rule = LedgerColors.rule(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(dayLabel(date),
                    style: TextStyle(
                        color: ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
              ),
              if (total > 0)
                Text(won(total),
                    style: TextStyle(
                        color: ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        fontFeatures: ledgerFigures)),
            ],
          ),
          const SizedBox(height: 12),
          for (final i in due)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: LedgerColors.fill(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${i.name} 납부일',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: ink,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  LedgerPill(
                    text: i.paid ? '냄' : '아직',
                    color: i.paid ? LedgerColors.seal(context) : muted,
                  ),
                ],
              ),
            ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('이 날 적은 기록이 없다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 14)),
            )
          else
            for (var k = 0; k < entries.length; k++) ...[
              if (k > 0) Divider(height: 1, color: rule),
              _DayEntryRow(view: view, entry: entries[k]),
            ],
          if (!date.isAfter(today)) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () =>
                  showEntrySheet(context, view: view, presetDate: date),
              style:
                  FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('+ 이 날짜로 기록'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayEntryRow extends StatelessWidget {
  const _DayEntryRow({required this.view, required this.entry});

  final MonthView view;
  final EntryView entry;

  @override
  Widget build(BuildContext context) {
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.itemName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: ink, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: SeatTag(
                          seat: entry.payerSeat,
                          name: view.memberName(entry.payerSeat),
                          suffix: '냄'),
                    ),
                    if (entry.cover) ...[
                      const SizedBox(width: 6),
                      LedgerPill(text: '대신 냄', color: muted),
                    ],
                  ],
                ),
                if (entry.memo != null && entry.memo!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(entry.memo!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 13.5)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(won(entry.amount),
              style: TextStyle(
                  color: ink,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: ledgerFigures)),
        ],
      ),
    );
  }
}
