import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ledger_api.dart';
import '../state/ledger_models.dart';
import '../state/ledger_provider.dart';
import 'ledger_style.dart';

/// 고정비 "아직" 배지. 고정 금액이 있으면 담당자 명의로 바로 기록하고 스낵바로
/// 되돌리기를 준다. 없으면 지난달 금액을 채운 확인창을 띄운다.
/// 기록을 남겼으면 true를 돌려준다.
Future<bool> markPaid(
    BuildContext context, MonthView view, ItemView item) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final api = container.read(ledgerApiProvider);
  final date = defaultDateIn(view.month, container.read(ledgerTodayProvider)());
  final payer = item.ownerSeat ?? view.mySeat;
  final messenger = ScaffoldMessenger.of(context);
  final accessible = MediaQuery.accessibleNavigationOf(context);

  if (item.fixedAmount == null) {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _PayConfirmDialog(
          view: view, item: item, date: date, initialPayer: payer),
    );
    return saved ?? false;
  }

  try {
    final created = await api.addEntry(EntryInput(
        itemId: item.id,
        amount: item.fixedAmount!,
        spentOn: date,
        payerSeat: payer));
    refreshLedger(container);
    messenger.showSnackBar(SnackBar(
      content: Text('${item.name} ${won(item.fixedAmount!)} 냄'),
      // 스크린리더 사용자는 되돌리기에 닿을 때까지 남긴다.
      persist: accessible,
      action: SnackBarAction(
        label: '되돌리기',
        onPressed: () async {
          try {
            await api.deleteEntry(created.id);
          } on LedgerApiException catch (e) {
            messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
          }
          refreshLedger(container);
        },
      ),
    ));
  } on LedgerApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
    return false;
  }
  return true;
}

class _PayConfirmDialog extends ConsumerStatefulWidget {
  const _PayConfirmDialog({
    required this.view,
    required this.item,
    required this.date,
    required this.initialPayer,
  });

  final MonthView view;
  final ItemView item;
  final DateTime date;
  final int initialPayer;

  @override
  ConsumerState<_PayConfirmDialog> createState() => _PayConfirmDialogState();
}

class _PayConfirmDialogState extends ConsumerState<_PayConfirmDialog> {
  late final _amount = TextEditingController(
      text: widget.item.lastMonthAmount?.toString() ?? '');
  late int _payer = widget.initialPayer;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => int.tryParse(_amount.text) ?? 0;

  bool get _valid => _value >= 1 && _value <= 100000000;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(ledgerApiProvider).addEntry(EntryInput(
          itemId: widget.item.id,
          amount: _value,
          spentOn: widget.date,
          payerSeat: _payer));
    } on LedgerApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.userMessage;
        });
      }
      return;
    }
    refreshLedger(container);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.item.lastMonthAmount;
    return AlertDialog(
      title: Text('${widget.item.name} 냄'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            last == null ? '이번 달에 낸 금액을 적어 줘.' : '지난달 금액을 채워 뒀다. 다르면 고쳐 줘.',
            style: TextStyle(color: LedgerColors.muted(context), fontSize: 14),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: last == null,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                fontFeatures: ledgerFigures),
            decoration: const InputDecoration(suffixText: '원'),
          ),
          const SizedBox(height: 14),
          SeatToggle(
            names: {for (final m in widget.view.members) m.seat: m.name},
            value: _payer,
            onChanged: (s) => setState(() => _payer = s),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _valid && !_saving ? _save : null,
          child: const Text('저장'),
        ),
      ],
    );
  }
}
