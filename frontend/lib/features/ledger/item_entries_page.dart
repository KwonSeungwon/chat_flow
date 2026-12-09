import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/ledger_api.dart';
import 'state/ledger_models.dart';
import 'state/ledger_provider.dart';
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

  Future<void> _delete(EntryView e) async {
    setState(() => _hidden.add(e.id));
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final api = ref.read(ledgerApiProvider);
    try {
      await api.deleteEntry(e.id);
    } on LedgerApiException catch (err) {
      if (mounted) setState(() => _hidden.remove(e.id));
      messenger.showSnackBar(SnackBar(content: Text(err.userMessage)));
      return;
    }
    refreshLedger(container);
    messenger.showSnackBar(SnackBar(
      content: Text('${won(e.amount)} 기록을 지웠다'),
      action: SnackBarAction(
        label: '되돌리기',
        onPressed: () async {
          try {
            await api.addEntry(EntryInput(
              itemId: e.itemId,
              amount: e.amount,
              spentOn: e.spentOn,
              memo: e.memo,
              payerSeat: e.payerSeat,
            ));
          } on LedgerApiException catch (err) {
            messenger.showSnackBar(SnackBar(content: Text(err.userMessage)));
          }
          refreshLedger(container);
        },
      ),
    ));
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

    return Scaffold(
      appBar: AppBar(
        title: Text(item?.name ?? '기록'),
        bottom: view == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(22),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(monthTitle(view.month),
                      style: TextStyle(color: muted, fontSize: 13)),
                ),
              ),
      ),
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
          if (shown.isEmpty) {
            return Center(
              child: Text('이 달에는 기록이 없다.',
                  style: TextStyle(color: muted, fontSize: 15)),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: shown.length,
                separatorBuilder: (_, __) =>
                    Divider(color: LedgerColors.rule(context), height: 1),
                itemBuilder: (_, i) => _EntryRow(
                  entry: shown[i],
                  view: view,
                  onDelete: _delete,
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: view == null || item == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: () => showEntrySheet(context,
                      view: view, presetItemId: widget.itemId),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50)),
                  child: Text('+ ${item.name} 기록'),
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dayLabel(entry.spentOn),
                        style: TextStyle(color: muted, fontSize: 13)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: SeatTag(
                              seat: entry.payerSeat,
                              name: payerName,
                              suffix: '냄'),
                        ),
                        if (entry.cover) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              border: Border.all(color: muted.withAlpha(120)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('대신 냄',
                                style: TextStyle(color: muted, fontSize: 11.5)),
                          ),
                        ],
                      ],
                    ),
                    if (entry.memo != null && entry.memo!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(entry.memo!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: scheme.onSurface.withAlpha(200),
                              fontSize: 14)),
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
                      color: scheme.onSurface)),
            ],
          ),
        ),
      ),
    );
  }
}
