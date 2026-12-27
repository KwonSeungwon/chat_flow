import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/ledger_api.dart';
import 'state/ledger_models.dart';
import 'state/ledger_provider.dart';
import 'state/ledger_schedule.dart';
import 'widgets/entry_sheet.dart';
import 'widgets/ledger_style.dart';

/// 첫 화면 항목 줄을 누르면 여는 그 달 그 항목의 기록. 눌러서 고치고 밀어서 지운다.
class ItemEntriesPage extends ConsumerStatefulWidget {
  const ItemEntriesPage({super.key, required this.itemId});

  final int itemId;

  @override
  ConsumerState<ItemEntriesPage> createState() => _ItemEntriesPageState();
}

class _ItemEntriesPageState extends ConsumerState<ItemEntriesPage> {
  /// 밀어서 지운 기록. 다시 읽기 전까지 목록에서 바로 뺀다.
  final _hidden = <int>{};

  /// 지웠지만 아직 서버에 보내지 않은 기록. 값은 그 삭제를 확정하는 함수다.
  final _pending = <int, Future<void> Function()>{};

  @override
  void dispose() {
    // 화면을 떠나면 기다리던 삭제를 바로 보낸다. 스낵바는 건드리지 않는다
    // (다른 화면의 스낵바일 수 있다). 다시 들어왔을 때 지운 기록이 되살아나
    // 보이거나, 고치는 사이에 지워지는 일을 막는다.
    for (final commit in _pending.values.toList()) {
      commit();
    }
    super.dispose();
  }

  /// 목록에서 먼저 빼고, 되돌리기 스낵바가 그냥 닫히거나 화면을 떠나면 그때
  /// 서버에서 지운다. 다시 만들지 않으니 담당자 스냅샷과 보관 항목 기록이 남는다.
  void _delete(EntryView e) {
    setState(() => _hidden.add(e.id));
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(ledgerApiProvider);
    var settled = false;

    Future<void> commit() async {
      if (settled) return;
      settled = true;
      _pending.remove(e.id);
      try {
        await api.deleteEntry(e.id);
      } on LedgerApiException catch (err) {
        if (mounted) setState(() => _hidden.remove(e.id));
        messenger.showSnackBar(SnackBar(content: Text(err.userMessage)));
        return;
      }
      refreshLedger(container);
    }

    // 되돌리기는 누르는 순간 처리한다(닫히는 애니메이션을 기다리지 않는다).
    void undo() {
      if (settled) {
        messenger
            .showSnackBar(const SnackBar(content: Text('이미 지운 기록이라 되돌리지 못했다')));
        return;
      }
      settled = true;
      _pending.remove(e.id);
      if (mounted) setState(() => _hidden.remove(e.id));
    }

    _pending[e.id] = commit;
    final controller = messenger.showSnackBar(SnackBar(
      content: Text('${won(e.amount)} 기록을 지웠다'),
      // 액션이 있어도 몇 초 뒤 닫혀야 실제 삭제가 나간다. 스크린리더 사용자는
      // 되돌리기에 닿을 때까지 남긴다(화면을 떠나면 dispose에서 확정).
      persist: MediaQuery.accessibleNavigationOf(context),
      duration: const Duration(seconds: 4),
      action: SnackBarAction(label: '되돌리기', onPressed: undo),
    ));
    controller.closed.then((reason) {
      // 되돌리기를 눌렀으면 이미 settled다. 그 밖에 닫히면 삭제를 확정한다.
      if (reason != SnackBarClosedReason.action) commit();
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(ledgerMonthProvider).valueOrNull;
    final entries = ref.watch(itemEntriesProvider(widget.itemId));
    ItemView? item;
    for (final i in view?.items ?? const <ItemView>[]) {
      if (i.id == widget.itemId) item = i;
    }
    final muted = LedgerColors.muted(context);

    return LedgerTheme(
      child: Scaffold(
        appBar: AppBar(title: Text(item?.name ?? '기록')),
        body: entries.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(e is LedgerApiException ? e.userMessage : '기록을 불러오지 못했다.'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () =>
                      ref.invalidate(itemEntriesProvider(widget.itemId)),
                  child: const Text('다시 시도'),
                ),
              ],
            ),
          ),
          data: (list) {
            final shown = list.where((e) => !_hidden.contains(e.id)).toList();
            final sum = shown.fold(0, (s, e) => s + e.amount);
            final delta = item == null ? null : itemDeltaText(item);
            return LedgerWidth(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  if (view != null)
                    LedgerCard(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${monthTitle(view.month)} 합계',
                              style: TextStyle(
                                  color: muted,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(won(sum),
                                style: TextStyle(
                                    color: LedgerColors.ink(context),
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.6,
                                    fontFeatures: ledgerFigures)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            delta == null
                                ? '${shown.length}건'
                                : '${shown.length}건, 지난달보다 $delta',
                            style: TextStyle(
                                color: muted,
                                fontSize: 13,
                                fontFeatures: ledgerFigures),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text('이 달에는 기록이 없다.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted, fontSize: 15)),
                    )
                  else
                    LedgerCard(
                      child: Column(
                        children: [
                          for (var i = 0; i < shown.length; i++) ...[
                            if (i > 0)
                              Divider(
                                  height: 1,
                                  indent: 20,
                                  endIndent: 20,
                                  color: LedgerColors.rule(context)),
                            _EntryRow(
                              entry: shown[i],
                              view: view,
                              onDelete: _delete,
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        bottomNavigationBar: view == null || item == null || item.archived
            ? null
            : SafeArea(
                child: LedgerWidth(
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      onPressed: () => showEntrySheet(context,
                          view: view, presetItemId: widget.itemId),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52)),
                      child: Text('+ ${item.name} 기록'),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow(
      {required this.entry, required this.view, required this.onDelete});

  final EntryView entry;
  final MonthView? view;
  final ValueChanged<EntryView> onDelete;

  @override
  Widget build(BuildContext context) {
    final muted = LedgerColors.muted(context);
    final ink = LedgerColors.ink(context);
    final scheme = Theme.of(context).colorScheme;
    final payerName = view?.memberName(entry.payerSeat) ?? '';

    return Dismissible(
      key: ValueKey('entry-${entry.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text('삭제',
            style:
                TextStyle(color: scheme.onError, fontWeight: FontWeight.w700)),
      ),
      onDismissed: (_) => onDelete(entry),
      child: InkWell(
        onTap: view == null
            ? null
            : () => showEntrySheet(context, view: view!, edit: entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dayLabel(entry.spentOn),
                        style: TextStyle(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: SeatTag(
                              seat: entry.payerSeat,
                              name: payerName,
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
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFeatures: ledgerFigures,
                      color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}
