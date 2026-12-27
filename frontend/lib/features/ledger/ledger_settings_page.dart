import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'state/ledger_api.dart';
import 'state/ledger_models.dart';
import 'state/ledger_provider.dart';
import 'widgets/ledger_style.dart';

/// 장부 설정: 초대 코드, 구성원, 항목 관리, 장부 나가기.
class LedgerSettingsPage extends ConsumerWidget {
  const LedgerSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ledgerMonthProvider);
    return LedgerTheme(
      child: Scaffold(
        appBar: AppBar(title: const Text('장부 설정')),
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child:
                Text(e is LedgerApiException ? e.userMessage : '장부를 불러오지 못했다.'),
          ),
          data: (view) => view == null
              ? const Center(child: Text('들어가 있는 장부가 없다.'))
              : LedgerWidth(child: _Settings(view: view)),
        ),
      ),
    );
  }
}

/// 카드 머리 제목.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text,
          style: TextStyle(
              color: LedgerColors.ink(context),
              fontSize: 16,
              fontWeight: FontWeight.w700)),
    );
  }
}

class _Settings extends ConsumerWidget {
  const _Settings({required this.view});

  final MonthView view;

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('장부에서 나갈까?'),
        content: const Text('나가면 이 장부를 더 볼 수 없다. 기록은 지워지지 않고 남은 사람이 계속 쓴다.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('취소')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('나가기'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(ledgerApiProvider).leave();
    } on LedgerApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
      return;
    }
    refreshLedger(container);
    if (!context.mounted) return;
    // 장부 첫 화면(이제 시작 화면)으로 돌아간다.
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/ledger');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = LedgerColors.muted(context);
    final ink = LedgerColors.ink(context);
    final scheme = Theme.of(context).colorScheme;
    final rule = LedgerColors.rule(context);
    final itemsAsync = ref.watch(ledgerItemsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        LedgerCard(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: _SectionTitle('초대 코드'),
              ),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      view.inviteCode,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                        fontFeatures: ledgerFigures,
                        color: ink,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded),
                    tooltip: '초대 코드 복사',
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: view.inviteCode));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('초대 코드를 복사했다')));
                      }
                    },
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text('상대가 공동 장부 시작 화면에서 이 코드를 넣으면 합류한다.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.4)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LedgerCard(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle('구성원'),
              for (final m in view.members)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: SeatTag(
                          seat: m.seat,
                          name: m.name,
                          suffix: m.seat == view.mySeat ? '(나)' : null,
                        ),
                      ),
                      Text(m.joined ? '합류함' : '합류 전',
                          style: TextStyle(color: muted, fontSize: 13)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LedgerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: _SectionTitle('항목'),
              ),
              // 이전 목록도 없이 실패했을 때만 알린다(다시 시도 중에는 숨긴다).
              if (itemsAsync
                  case AsyncValue(
                    hasError: true,
                    hasValue: false,
                    isLoading: false
                  ))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('보관한 항목을 불러오지 못했다. 이번 달 항목만 보인다.',
                            style:
                                TextStyle(color: scheme.error, fontSize: 13)),
                      ),
                      TextButton(
                        onPressed: () => ref.invalidate(ledgerItemsProvider),
                        child: const Text('다시 시도'),
                      ),
                    ],
                  ),
                ),
              for (final (i, item)
                  in (itemsAsync.valueOrNull ?? view.items).indexed) ...[
                if (i > 0)
                  Divider(height: 1, indent: 20, endIndent: 20, color: rule),
                InkWell(
                  onTap: () => showItemDialog(context, view: view, item: item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.name,
                                  style: TextStyle(
                                      color: item.archived ? muted : ink,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(_describe(item),
                                  style: TextStyle(
                                      color: muted,
                                      fontSize: 13,
                                      fontFeatures: ledgerFigures)),
                            ],
                          ),
                        ),
                        if (item.ownerSeat != null)
                          SeatTag(
                              seat: item.ownerSeat,
                              name: view.memberName(item.ownerSeat!)),
                      ],
                    ),
                  ),
                ),
              ],
              Divider(height: 1, color: rule),
              TextButton.icon(
                onPressed: () => showItemDialog(context, view: view),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: LedgerColors.accent(context),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('항목 추가'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        OutlinedButton(
          onPressed: () => _leave(context, ref),
          style: OutlinedButton.styleFrom(
            foregroundColor: scheme.error,
            side: BorderSide(color: scheme.error.withAlpha(140)),
            minimumSize: const Size.fromHeight(50),
          ),
          child: const Text('장부 나가기'),
        ),
      ],
    );
  }

  static String _describe(ItemView item) {
    if (item.other) return '담당 없이 아무나 쓰는 항목';
    if (item.archived) return '보관됨, 이번 달 기록만 남아 있다';
    if (!item.isFixed) return '변동비, 쓸 때마다 적기';
    final amount =
        item.fixedAmount == null ? '금액은 그때그때' : won(item.fixedAmount!);
    final due = item.dueDay == null ? '' : ', 매달 ${item.dueDay}일';
    return '고정비, $amount$due';
  }
}

/// 항목 추가([item]이 null)·수정 창.
Future<void> showItemDialog(BuildContext context,
    {required MonthView view, ItemView? item}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ItemDialog(view: view, item: item),
  );
}

class _ItemDialog extends ConsumerStatefulWidget {
  const _ItemDialog({required this.view, this.item});

  final MonthView view;
  final ItemView? item;

  @override
  ConsumerState<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends ConsumerState<_ItemDialog> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _amount =
      TextEditingController(text: widget.item?.fixedAmount?.toString() ?? '');
  late final _due =
      TextEditingController(text: widget.item?.dueDay?.toString() ?? '');
  late LedgerItemKind _kind = widget.item?.kind ?? LedgerItemKind.variable;
  late int _owner = widget.item?.ownerSeat ?? widget.view.mySeat;
  bool _busy = false;
  String? _error;

  bool get _isOther => widget.item?.other ?? false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _due.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(LedgerApi api) call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await call(ref.read(ledgerApiProvider));
    } on LedgerApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.userMessage;
        });
      }
      return;
    }
    refreshLedger(container);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() {
    final name = _name.text.trim();
    final fixed = _kind == LedgerItemKind.fixed;
    final amount = fixed ? int.tryParse(_amount.text) : null;
    final due = fixed ? int.tryParse(_due.text) : null;
    final item = widget.item;
    if (item == null) {
      return _run((api) => api.addItem(ItemInput(
          name: name,
          ownerSeat: _owner,
          kind: _kind,
          fixedAmount: amount,
          dueDay: due)));
    }
    // 바뀐 필드만 보낸다. null은 서버에서 "그대로"로 읽는다.
    final patch = <String, dynamic>{
      if (name != item.name) 'name': name,
      if (!_isOther && _kind != item.kind) 'kind': _kind.wire,
      if (!_isOther && _owner != item.ownerSeat) 'ownerSeat': _owner,
      if (amount != null && amount != item.fixedAmount) 'fixedAmount': amount,
      if (amount == null && item.fixedAmount != null) 'clearFixedAmount': true,
      if (fixed && due != null && due != item.dueDay) 'dueDay': due,
      // 비우거나 변동비로 바꾸면 납부일을 지운다(다시 고정비로 바꿔도 옛 날이 살아나지 않게).
      if (due == null && item.dueDay != null) 'clearDueDay': true,
    };
    if (patch.isEmpty) {
      Navigator.of(context).pop();
      return Future.value();
    }
    return _run((api) => api.patchItem(item.id, patch));
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final m in widget.view.members) m.seat: m.name};
    // 고정 금액은 비워 두거나 1원 이상이어야 한다.
    // 납부일은 비워 두거나 1~31일이다.
    final fixedAmount = int.tryParse(_amount.text);
    final dueDay = int.tryParse(_due.text);
    final valid = _name.text.trim().isNotEmpty &&
        (_kind != LedgerItemKind.fixed ||
            ((_amount.text.isEmpty ||
                    (fixedAmount != null && fixedAmount > 0)) &&
                (_due.text.isEmpty ||
                    (dueDay != null && dueDay >= 1 && dueDay <= 31))));
    return AlertDialog(
      title: Text(widget.item == null ? '항목 추가' : '항목 고치기'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 16),
              decoration:
                  const InputDecoration(labelText: '이름', counterText: ''),
            ),
            if (!_isOther) ...[
              const SizedBox(height: 14),
              SegmentedButton<LedgerItemKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: LedgerItemKind.fixed, label: Text('고정비')),
                  ButtonSegment(
                      value: LedgerItemKind.variable, label: Text('변동비')),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              if (_kind == LedgerItemKind.fixed)
                TextField(
                  controller: _amount,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(9),
                  ],
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: '고정 금액 (선택)',
                    helperText: '적어 두면 첫 화면에서 한 번 눌러 냄 처리한다',
                    suffixText: '원',
                  ),
                ),
              if (_kind == LedgerItemKind.fixed)
                TextField(
                  key: const ValueKey('ledger-due-day'),
                  controller: _due,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    labelText: '납부일 (선택)',
                    helperText: '매달 이 날 기준으로 순서와 지남·곧을 보여 준다',
                    prefixText: '매달 ',
                    suffixText: '일',
                  ),
                ),
            ],
            if (!_isOther) ...[
              const SizedBox(height: 16),
              Text('담당',
                  style: TextStyle(
                      color: LedgerColors.muted(context), fontSize: 13)),
              const SizedBox(height: 6),
              SeatToggle(
                names: names,
                value: _owner,
                onChanged: (s) => setState(() => _owner = s),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.item != null && !_isOther)
          TextButton(
            onPressed: _busy
                ? null
                : () => _run((api) => api.patchItem(
                    widget.item!.id, {'archived': !widget.item!.archived})),
            style: TextButton.styleFrom(
                foregroundColor: widget.item!.archived
                    ? null
                    : Theme.of(context).colorScheme.error),
            child: Text(widget.item!.archived ? '보관 풀기' : '보관'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: valid && !_busy ? _save : null,
          child: const Text('저장'),
        ),
      ],
    );
  }
}
