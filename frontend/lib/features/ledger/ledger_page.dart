import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'state/ledger_api.dart';
import 'state/ledger_models.dart';
import 'state/ledger_provider.dart';
import 'state/ledger_schedule.dart';
import 'widgets/entry_sheet.dart';
import 'widgets/ledger_calendar.dart';
import 'widgets/ledger_style.dart';
import 'widgets/pay_confirm.dart';
import 'widgets/start_view.dart';

/// 공동 장부 첫 화면. 장부가 없으면 시작 화면을 보인다.
class LedgerPage extends ConsumerWidget {
  const LedgerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ledgerMonthProvider);
    final view = async.valueOrNull;

    return LedgerTheme(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('공동 장부'),
          actions: [
            if (view != null) const _ViewToggle(),
            if (view != null)
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                tooltip: '장부 설정',
                onPressed: () => context.push('/ledger/settings'),
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _ErrorView(
            message: e is LedgerApiException ? e.userMessage : '장부를 불러오지 못했다.',
            onRetry: () => ref.invalidate(ledgerMonthProvider),
          ),
          // 시작 화면은 넓은 화면에서 두 단으로 펼치려고 폭을 스스로 정한다.
          data: (v) => v == null
              ? const LedgerStartView()
              : LedgerWidth(child: _Home(view: v)),
        ),
        bottomNavigationBar: view == null
            ? null
            : SafeArea(
                child: LedgerWidth(
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      onPressed: () => showEntrySheet(context, view: view),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        textStyle: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      child: const Text('+ 기록'),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 앱바의 [목록 | 달력] 전환.
class _ViewToggle extends ConsumerWidget {
  const _ViewToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(ledgerViewModeProvider);
    Widget seg(LedgerViewMode m, String label) {
      final on = mode == m;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => ref.read(ledgerViewModeProvider.notifier).state = m,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minWidth: 52, minHeight: 34),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: on ? LedgerColors.card(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on
                      ? LedgerColors.ink(context)
                      : LedgerColors.muted(context),
                )),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LedgerColors.rule(context),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(LedgerViewMode.list, '목록'),
          seg(LedgerViewMode.calendar, '달력'),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('다시 시도')),
          ],
        ),
      ),
    );
  }
}

class _Home extends ConsumerWidget {
  const _Home({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(ledgerTodayProvider)();
    final mode = ref.watch(ledgerViewModeProvider);
    final fixed = sortFixedItems([
      for (final i in view.items)
        if (i.isFixed) i
    ], view.month, today);
    final variable = [
      for (final i in view.items)
        if (!i.isFixed) i
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _MonthSwitcher(view: view, today: today),
        const SizedBox(height: 4),
        _Hero(view: view),
        const SizedBox(height: 12),
        if (mode == LedgerViewMode.calendar)
          LedgerCalendarCard(view: view)
        else ...[
          if (fixed.isNotEmpty) ...[
            _ItemsCard(
              title: '고정비',
              trailing:
                  '${fixed.where((i) => i.paid).length}/${fixed.length} 냄',
              view: view,
              items: fixed,
              today: today,
            ),
            const SizedBox(height: 12),
          ],
          if (variable.isNotEmpty) ...[
            _ItemsCard(
              title: '변동비',
              trailing: won(variable.fold(0, (sum, i) => sum + i.monthTotal)),
              view: view,
              items: variable,
              today: today,
            ),
            const SizedBox(height: 12),
          ],
          if (view.covers.isNotEmpty) _Covers(view: view),
        ],
      ],
    );
  }
}

class _MonthSwitcher extends ConsumerWidget {
  const _MonthSwitcher({required this.view, required this.today});

  final MonthView view;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isCurrent = view.month == ledgerMonth(today);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          tooltip: '이전 달',
          onPressed: () => ref
              .read(selectedMonthProvider.notifier)
              .update((m) => shiftMonth(m, -1)),
        ),
        Text(monthTitle(view.month),
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                fontFeatures: ledgerFigures,
                color: LedgerColors.ink(context))),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          tooltip: '다음 달',
          onPressed: isCurrent
              ? null
              : () => ref
                  .read(selectedMonthProvider.notifier)
                  .update((m) => shiftMonth(m, 1)),
        ),
      ],
    );
  }
}

/// 장부 전체 합계와 지난달 대비, 두 사람 비율 막대와 사람별 합계(사람별 증감은 없다).
class _Hero extends StatelessWidget {
  const _Hero({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context) {
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final seats = [view.mySeat, view.partnerSeat];
    final amounts = [for (final s in seats) view.totalFor(s)];
    final sum = view.total;
    final delta = deltaText(sum, view.prevTotal);
    final monthNo = int.parse(view.month.split('-')[1]);

    Widget seatSum(int i) {
      final seat = seats[i];
      return Column(
        crossAxisAlignment:
            i == 0 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          SeatTag(
            seat: seat,
            name: view.memberName(seat),
            suffix: i == 0 ? '(나)' : null,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              won(amounts[i]),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                fontFeatures: ledgerFigures,
                color: ink,
              ),
            ),
          ),
        ],
      );
    }

    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$monthNo월 장부 전체',
              style: TextStyle(
                  color: muted, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              won(sum),
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                height: 1.15,
                fontFeatures: ledgerFigures,
                color: ink,
              ),
            ),
          ),
          if (delta != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: LedgerColors.fill(context),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    delta == '같음' ? '지난달과 같음' : '지난달보다 $delta원',
                    style: TextStyle(
                        color: ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFeatures: ledgerFigures),
                  ),
                ),
                Text('지난달 전체 ${won(view.prevTotal)}',
                    style: TextStyle(
                        color: muted,
                        fontSize: 13,
                        fontFeatures: ledgerFigures)),
              ],
            ),
          ],
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              width: double.infinity,
              child: sum == 0
                  ? ColoredBox(color: LedgerColors.fill(context))
                  // stretch가 없으면 자식 없는 ColoredBox 높이가 0이 되어 막대가 안 보인다.
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < 2; i++)
                          if (amounts[i] > 0)
                            Expanded(
                              flex: (amounts[i] * 1000 ~/ sum).clamp(1, 1000),
                              child: ColoredBox(
                                  key: ValueKey('ledger-ratio-${seats[i]}'),
                                  color: LedgerColors.seat(context, seats[i])),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: seatSum(0)),
              const SizedBox(width: 12),
              Expanded(child: seatSum(1)),
            ],
          ),
          if (!view.partnerJoined()) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: LedgerColors.rule(context)),
            InkWell(
              onTap: () => context.push('/ledger/settings'),
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${withSubject(view.memberName(view.partnerSeat))} 아직 합류하지 않았다. 설정에서 초대 코드를 보내 줘.',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.4),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 고정비·변동비 카드.
class _ItemsCard extends StatelessWidget {
  const _ItemsCard({
    required this.title,
    required this.trailing,
    required this.view,
    required this.items,
    required this.today,
  });

  final String title;
  final String trailing;
  final MonthView view;
  final List<ItemView> items;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final rule = LedgerColors.rule(context);
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgerCardHeader(title: title, trailing: trailing),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 20, endIndent: 20, color: rule),
            _ItemRow(
              // 정렬로 줄이 움직여도 배지 상태(도장, 탭 잠금)가 그 항목을 따라간다.
              key: ValueKey('ledger-item-${items[i].id}'),
              view: view,
              item: items[i],
              status: items[i].isFixed
                  ? dueStatus(items[i], view.month, today)
                  : null,
            ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(
      {super.key, required this.view, required this.item, this.status});

  final MonthView view;
  final ItemView item;
  final DueStatus? status;

  @override
  Widget build(BuildContext context) {
    final muted = LedgerColors.muted(context);
    final ink = LedgerColors.ink(context);
    final metaStyle =
        TextStyle(color: muted, fontSize: 13, fontFeatures: ledgerFigures);
    final delta = itemDeltaText(item);

    String? sub;
    if (item.isFixed) {
      if (item.paid) {
        sub = won(item.monthTotal);
      } else if (item.fixedAmount != null) {
        sub = '${won(item.fixedAmount!)} 예정';
      } else if (item.lastMonthAmount != null) {
        sub = '지난달 ${won(item.lastMonthAmount!)}';
      }
      if (item.dueDay != null) {
        sub = sub == null ? '매달 ${item.dueDay}일' : '매달 ${item.dueDay}일, $sub';
      }
    }

    // 상태만 말한다. 담당자 이름은 붙이지 않는다.
    final Widget? statusPill = switch (status) {
      DueStatus.overdue =>
        LedgerPill(text: '지남', color: LedgerColors.seal(context)),
      DueStatus.soon =>
        LedgerPill(text: '곧', color: LedgerColors.accent(context)),
      _ => null,
    };

    return InkWell(
      onTap: () => context.push('/ledger/item/${item.id}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(item.name,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: ink)),
                        ),
                        if (statusPill != null) ...[
                          const SizedBox(width: 6),
                          statusPill,
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        // 이름은 짧게 묶고 나머지 폭을 금액·납부일에 준다.
                        if (item.ownerSeat != null)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 96),
                            child: SeatTag(
                                seat: item.ownerSeat,
                                name: view.memberName(item.ownerSeat!)),
                          ),
                        if (item.ownerSeat != null && sub != null)
                          const SizedBox(width: 8),
                        if (sub != null)
                          Expanded(
                            child: Text(sub,
                                overflow: TextOverflow.ellipsis,
                                style: metaStyle),
                          ),
                        if (item.ownerSeat == null && sub == null)
                          Text('담당 없음', style: metaStyle),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (item.isFixed)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _PaidBadge(
                      item: item,
                      paid: item.paid,
                      onTap: item.paid
                          ? () async {
                              context.push('/ledger/item/${item.id}');
                              return false;
                            }
                          : () => markPaid(context, view, item),
                    ),
                    if (delta != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(delta, style: metaStyle),
                      ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(won(item.monthTotal),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              fontFeatures: ledgerFigures,
                              color: ink)),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${item.count}건', style: metaStyle),
                          if (delta != null) ...[
                            const SizedBox(width: 6),
                            Text(delta, style: metaStyle),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 고정비 납부 배지. 냈으면 인주색 도장, 아직이면 빈 칸. 따로 누르는 영역이다.
class _PaidBadge extends StatefulWidget {
  const _PaidBadge(
      {required this.item, required this.paid, required this.onTap});

  /// 다시 읽어 새 객체가 오면 진행 중 잠금을 푼다.
  final ItemView item;
  final bool paid;

  /// 기록을 남겼으면 true. 그때는 배지가 "냄"으로 바뀔 때까지 탭을 막는다.
  final Future<bool> Function() onTap;

  @override
  State<_PaidBadge> createState() => _PaidBadgeState();
}

class _PaidBadgeState extends State<_PaidBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;

  /// 요청 중이거나, 기록한 뒤 다시 읽은 데이터를 기다리는 동안에는 다시 누를 수
  /// 없다. 느린 회선에서 두 번 눌러 두 건이 생기는 것을 막는다.
  bool _requesting = false;
  bool _awaitingData = false;

  Future<void> _handleTap() async {
    if (_requesting || _awaitingData) return;
    _requesting = true;
    var recorded = false;
    try {
      recorded = await widget.onTap();
    } finally {
      if (mounted) {
        _requesting = false;
        _awaitingData = recorded;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  }

  @override
  void didUpdateWidget(_PaidBadge old) {
    super.didUpdateWidget(old);
    // 기록을 마친 뒤 새로 읽은 데이터가 오면 풀린다. 요청 중에 온 다른
    // 다시 읽기로는 풀리지 않는다.
    if (_awaitingData && !identical(old.item, widget.item)) {
      _awaitingData = false;
    }
    // 방금 "냄"이 됐을 때만 도장을 찍는다.
    if (!old.paid && widget.paid && !MediaQuery.of(context).disableAnimations) {
      _press.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seal = LedgerColors.seal(context);
    final muted = LedgerColors.muted(context);

    final Widget face = widget.paid
        ? AnimatedBuilder(
            animation: _press,
            builder: (_, child) {
              final t = Curves.easeOutBack.transform(_press.value);
              return Opacity(
                opacity: _press.value.clamp(0.0, 1.0),
                child: Transform.scale(scale: 1.6 - 0.6 * t, child: child),
              );
            },
            child: Transform.rotate(
              angle: -0.08,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: seal, width: 1.8),
                  borderRadius: BorderRadius.circular(6),
                  color: seal.withAlpha(18),
                ),
                child: Text('냄 ✓',
                    style: TextStyle(
                        color: seal,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5)),
              ),
            ),
          )
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              border: Border.all(color: muted.withAlpha(150), width: 1.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('아직',
                style: TextStyle(
                    color: muted, fontSize: 14, fontWeight: FontWeight.w600)),
          );

    return Semantics(
      button: true,
      label: widget.paid ? '냄, 기록 보기' : '아직, 냄으로 표시',
      excludeSemantics: true,
      child: InkWell(
        onTap: _handleTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 44),
          child: Center(widthFactor: 1, child: face),
        ),
      ),
    );
  }
}

/// "대신 낸 돈": 담당이 아닌 사람이 낸 금액. 정보로만 보인다.
class _Covers extends StatelessWidget {
  const _Covers({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LedgerCardHeader(title: '대신 낸 돈'),
          for (final c in view.covers)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(
                '${withSubject(view.memberName(c.payerSeat))} ${view.memberName(c.ownerSeat)} 몫 ${won(c.amount)} 냄',
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.4,
                  fontFeatures: ledgerFigures,
                  color: LedgerColors.ink(context),
                ),
              ),
            ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}
