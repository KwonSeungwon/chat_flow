import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'state/ledger_api.dart';
import 'state/ledger_models.dart';
import 'state/ledger_provider.dart';
import 'widgets/entry_sheet.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('공동 장부'),
        actions: [
          if (view != null)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: '장부 설정',
              onPressed: () => context.push('/ledger/settings'),
            ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(
          message: e is LedgerApiException ? e.userMessage : '장부를 불러오지 못했다.',
          onRetry: () => ref.invalidate(ledgerMonthProvider),
        ),
        data: (v) => v == null
            ? const LedgerStartView()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: _Home(view: v),
                ),
              ),
      ),
      bottomNavigationBar: view == null
          ? null
          : SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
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
    final isCurrent = view.month == ledgerMonth(today);
    final rule = LedgerColors.rule(context);
    final muted = LedgerColors.muted(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: '이전 달',
              onPressed: () => ref
                  .read(selectedMonthProvider.notifier)
                  .update((m) => shiftMonth(m, -1)),
            ),
            Text(monthTitle(view.month),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: '다음 달',
              onPressed: isCurrent
                  ? null
                  : () => ref
                      .read(selectedMonthProvider.notifier)
                      .update((m) => shiftMonth(m, 1)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _Totals(view: view),
        if (!view.partnerJoined())
          InkWell(
            onTap: () => context.push('/ledger/settings'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '${withSubject(view.memberName(view.partnerSeat))} 아직 합류하지 않았다. 설정에서 초대 코드를 보내 줘.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.4),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Divider(color: rule, height: 1),
        for (final item in view.items) ...[
          _ItemRow(view: view, item: item),
          Divider(color: rule, height: 1),
        ],
        if (view.covers.isNotEmpty) _Covers(view: view),
      ],
    );
  }
}

/// 두 사람이 이번 달 낸 합계와 비율 막대.
class _Totals extends StatelessWidget {
  const _Totals({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context) {
    final seats = [view.mySeat, view.partnerSeat];
    final amounts = [for (final s in seats) view.totalFor(s)];
    final sum = amounts[0] + amounts[1];

    Widget sumOf(int i) {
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
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              won(amounts[i]),
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                fontFeatures: ledgerFigures,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: sumOf(0)),
            const SizedBox(width: 12),
            Expanded(child: sumOf(1)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: sum == 0
                ? ColoredBox(color: LedgerColors.rule(context))
                : Row(
                    children: [
                      for (var i = 0; i < 2; i++)
                        if (amounts[i] > 0)
                          Expanded(
                            flex: (amounts[i] * 1000 ~/ sum).clamp(1, 1000),
                            child: ColoredBox(
                                color: LedgerColors.seat(context, seats[i])),
                          ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.view, required this.item});

  final MonthView view;
  final ItemView item;

  @override
  Widget build(BuildContext context) {
    final muted = LedgerColors.muted(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final amountStyle = TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        fontFeatures: ledgerFigures,
        color: onSurface);
    final metaStyle = TextStyle(color: muted, fontSize: 12.5);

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
        sub = sub == null ? '매달 ${item.dueDay}일' : '$sub, 매달 ${item.dueDay}일';
      }
    }

    return InkWell(
      onTap: () => context.push('/ledger/item/${item.id}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: onSurface)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (item.ownerSeat != null)
                          Flexible(
                            child: SeatTag(
                                seat: item.ownerSeat,
                                name: view.memberName(item.ownerSeat!)),
                          ),
                        if (item.ownerSeat != null && sub != null)
                          const SizedBox(width: 8),
                        if (sub != null)
                          Flexible(
                            child: Text(sub,
                                overflow: TextOverflow.ellipsis,
                                style: metaStyle.copyWith(
                                    fontFeatures: ledgerFigures)),
                          ),
                        if (item.ownerSeat == null && sub == null)
                          Text('담당 없음', style: metaStyle),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (item.isFixed)
                _PaidBadge(
                  item: item,
                  paid: item.paid,
                  onTap: item.paid
                      ? () async {
                          context.push('/ledger/item/${item.id}');
                          return false;
                        }
                      : () => markPaid(context, view, item),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(won(item.monthTotal), style: amountStyle),
                    const SizedBox(height: 2),
                    Text('${item.count}건', style: metaStyle),
                  ],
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
    final muted = LedgerColors.muted(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('대신 낸 돈',
              style: TextStyle(
                  color: muted, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final c in view.covers)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '${withSubject(view.memberName(c.payerSeat))} ${view.memberName(c.ownerSeat)} 몫 ${won(c.amount)} 냄',
                style: TextStyle(
                  fontSize: 14,
                  fontFeatures: ledgerFigures,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
