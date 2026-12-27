import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ledger_api.dart';
import '../state/ledger_models.dart';
import '../state/ledger_provider.dart';
import 'ledger_style.dart';

const _maxAmount = 100000000;

/// 기록 입력 시트. 금액(화면 키패드) → 항목 칩 → 저장. [edit]이 있으면 그 기록을 고친다.
/// [presetDate]를 주면 그 날짜로 시작한다(달력에서 날짜를 골랐을 때).
Future<void> showEntrySheet(
  BuildContext context, {
  required MonthView view,
  EntryView? edit,
  int? presetItemId,
  DateTime? presetDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => EntrySheet(
        view: view,
        edit: edit,
        presetItemId: presetItemId,
        presetDate: presetDate),
  );
}

class EntrySheet extends ConsumerStatefulWidget {
  const EntrySheet(
      {super.key,
      required this.view,
      this.edit,
      this.presetItemId,
      this.presetDate});

  final MonthView view;
  final EntryView? edit;
  final int? presetItemId;
  final DateTime? presetDate;

  @override
  ConsumerState<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<EntrySheet> {
  final _memo = TextEditingController();
  late DateTime _today;
  late DateTime _date;
  String _digits = '';
  int? _itemId;
  late int _payer;
  bool _payerTouched = false;
  bool _saving = false;
  String? _error;
  String? _savedNote;

  int get _amount => _digits.isEmpty ? 0 : int.parse(_digits);

  bool get _canSave => !_saving && _amount > 0 && _itemId != null;

  /// 칩 순서: 내 담당 → 상대 담당 → 담당 없음 → 기타.
  late final List<ItemView> _chips = () {
    final mine = widget.view.mySeat;
    int rank(ItemView i) {
      if (i.other) return 3;
      if (i.ownerSeat == mine) return 0;
      if (i.ownerSeat != null) return 1;
      return 2;
    }

    // 보관한 항목은 새로 고를 수 없다. 고치는 기록의 원래 항목은 남긴다.
    final list = [
      for (final i in widget.view.items)
        if (!i.archived || i.id == widget.edit?.itemId) i,
    ];
    final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
    list.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : order[a.id]!.compareTo(order[b.id]!);
    });
    return list;
  }();

  @override
  void initState() {
    super.initState();
    _today = ref.read(ledgerTodayProvider)();
    final edit = widget.edit;
    if (edit != null) {
      _digits = edit.amount.toString();
      _itemId = edit.itemId;
      _date = edit.spentOn;
      _payer = edit.payerSeat;
      _payerTouched = true;
      _memo.text = edit.memo ?? '';
    } else {
      final preset = widget.presetDate;
      _date = preset == null || preset.isAfter(_today) ? _today : preset;
      // 보관한 항목은 칩에 없으니 미리 고르지 않는다.
      final presetItem = _item(widget.presetItemId);
      _itemId =
          presetItem == null || presetItem.archived ? null : presetItem.id;
      _payer = _defaultPayer(_itemId);
    }
  }

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  ItemView? _item(int? id) {
    for (final i in widget.view.items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// 고정비이고 담당자가 있으면 담당자, 그 밖에는 기록하는 나.
  int _defaultPayer(int? itemId) {
    final item = _item(itemId);
    if (item != null && item.isFixed && item.ownerSeat != null) {
      return item.ownerSeat!;
    }
    return widget.view.mySeat;
  }

  void _press(String key) {
    setState(() {
      _savedNote = null;
      if (key == 'back') {
        if (_digits.isNotEmpty) {
          _digits = _digits.substring(0, _digits.length - 1);
        }
        return;
      }
      if (_digits.isEmpty && key.startsWith('0')) return;
      final next = _digits + key;
      if (int.parse(next) > _maxAmount) return;
      _digits = next;
    });
  }

  void _pickItem(int id) {
    setState(() {
      _savedNote = null;
      _itemId = id;
      if (!_payerTouched) _payer = _defaultPayer(id);
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(_today) ? _today : _date,
      firstDate: DateTime(2020),
      lastDate: _today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save({required bool another}) async {
    if (!_canSave) return;
    setState(() {
      _saving = true;
      _error = null;
      _savedNote = null;
    });
    final memo = _memo.text.trim();
    final input = EntryInput(
      itemId: _itemId!,
      amount: _amount,
      spentOn: _date,
      memo: memo.isEmpty ? null : memo,
      payerSeat: _payer,
    );
    final api = ref.read(ledgerApiProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      if (widget.edit != null) {
        await api.patchEntry(widget.edit!.id, input);
      } else {
        await api.addEntry(input);
      }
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
    if (!mounted) return;
    if (another) {
      setState(() {
        _saving = false;
        _digits = '';
        _memo.clear();
        _savedNote = '저장됨';
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = LedgerColors.muted(context);
    final yesterday = _today.subtract(const Duration(days: 1));
    final isToday = DateUtils.isSameDay(_date, _today);
    final isYesterday = DateUtils.isSameDay(_date, yesterday);
    final names = {
      for (final m in widget.view.members) m.seat: m.name,
    };
    // 키가 작은 폰(390×664 등)에서도 저장 버튼이 첫 화면에 보이게 줄인다.
    final compact = MediaQuery.sizeOf(context).height < 720;

    return Padding(
      // iOS Safari·Android 키보드가 올라오면 그만큼 시트를 밀어 올린다.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // 저장 버튼은 스크롤 밖 아래에 고정한다. 키 작은 폰이나 항목이 많아도 보인다.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('오늘'),
                        selected: isToday,
                        onSelected: (_) => setState(() => _date = _today),
                      ),
                      ChoiceChip(
                        label: const Text('어제'),
                        selected: isYesterday,
                        onSelected: (_) => setState(() => _date = yesterday),
                      ),
                      ChoiceChip(
                        avatar:
                            const Icon(Icons.calendar_today_outlined, size: 16),
                        label: Text(isToday || isYesterday
                            ? '날짜 선택'
                            : '${_date.month}월 ${_date.day}일'),
                        selected: !isToday && !isYesterday,
                        onSelected: (_) => _pickDate(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            groupDigits(_amount),
                            key: const ValueKey('ledger-amount'),
                            style: TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              fontFeatures: ledgerFigures,
                              color: _amount == 0 ? muted : scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('원',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: muted)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in _chips)
                        ChoiceChip(
                          avatar: item.ownerSeat == null
                              ? null
                              : CircleAvatar(
                                  radius: 4,
                                  backgroundColor: LedgerColors.seat(
                                      context, item.ownerSeat),
                                ),
                          label: Text(item.name),
                          selected: _itemId == item.id,
                          onSelected: (_) => _pickItem(item.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('낸 사람',
                          style: TextStyle(color: muted, fontSize: 14)),
                      const SizedBox(width: 12),
                      Flexible(
                        child: SeatToggle(
                          names: names,
                          value: _payer,
                          onChanged: (s) => setState(() {
                            _payer = s;
                            _payerTouched = true;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _memo,
                    maxLength: 200,
                    textInputAction: TextInputAction.done,
                    // iOS Safari는 16px 미만 입력란에 초점이 가면 화면을 확대한다.
                    style: const TextStyle(fontSize: 16),
                    decoration: const InputDecoration(
                      hintText: '메모 (선택)',
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 12),
                  _Keypad(onKey: _press, keyHeight: compact ? 44 : 50),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null || _savedNote != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error ?? _savedNote!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _error != null ? scheme.error : muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (widget.edit == null) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed:
                              _canSave ? () => _save(another: true) : null,
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52)),
                          child: const Text('저장하고 하나 더'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed:
                            _canSave ? () => _save(another: false) : null,
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52)),
                        child: const Text('저장'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.keyHeight});

  final ValueChanged<String> onKey;
  final double keyHeight;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['000', '0', 'back'],
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Material(
                        color: LedgerColors.fill(context),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: ValueKey('ledger-key-$k'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => onKey(k),
                          child: SizedBox(
                            height: keyHeight,
                            child: Center(
                              child: k == 'back'
                                  ? Icon(Icons.backspace_outlined,
                                      size: 22,
                                      semanticLabel: '지우기',
                                      color: scheme.onSurface)
                                  : Text(
                                      k,
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: ledgerFigures,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
