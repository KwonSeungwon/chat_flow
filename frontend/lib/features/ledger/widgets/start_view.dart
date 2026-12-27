import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ledger_api.dart';
import '../state/ledger_models.dart';
import '../state/ledger_provider.dart';
import 'ledger_style.dart';

class _Draft {
  _Draft(this.name, this.kind);

  final String name;
  final LedgerItemKind kind;
  bool on = true;

  /// 만드는 사람이 자리 1, 상대가 자리 2다.
  int owner = 1;
  final amount = TextEditingController();
}

/// 장부가 없을 때: 추천 항목으로 장부를 만들거나 초대 코드로 합류한다.
class LedgerStartView extends ConsumerStatefulWidget {
  const LedgerStartView({super.key});

  @override
  ConsumerState<LedgerStartView> createState() => _LedgerStartViewState();
}

class _LedgerStartViewState extends ConsumerState<LedgerStartView> {
  final _drafts = [
    _Draft('월세·관리비', LedgerItemKind.fixed),
    _Draft('공과금·통신비', LedgerItemKind.fixed),
    _Draft('장보기·외식', LedgerItemKind.variable),
    _Draft('구독료', LedgerItemKind.fixed),
  ];
  final _code = TextEditingController();
  bool _busy = false;
  String? _createError;
  String? _joinError;

  @override
  void dispose() {
    for (final d in _drafts) {
      d.amount.dispose();
    }
    _code.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _createError = null;
    });
    final items = [
      for (final d in _drafts)
        if (d.on)
          ItemInput(
            name: d.name,
            ownerSeat: d.owner,
            kind: d.kind,
            fixedAmount: d.kind == LedgerItemKind.fixed
                ? int.tryParse(d.amount.text)
                : null,
          ),
    ];
    await _run(() => ref.read(ledgerApiProvider).create(items),
        (msg) => _createError = msg);
  }

  Future<void> _join() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _joinError = null;
    });
    await _run(() => ref.read(ledgerApiProvider).join(code),
        (msg) => _joinError = msg);
  }

  Future<void> _run(
      Future<Object?> Function() call, void Function(String) onError) async {
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await call();
      refreshLedger(container);
    } on LedgerApiException catch (e) {
      if (mounted) setState(() => onError(e.userMessage));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = LedgerColors.muted(context);
    final heading = TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: LedgerColors.ink(context));

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          16, 20, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('둘이 같이 보는 생활비 장부',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: LedgerColors.ink(context))),
                const SizedBox(height: 8),
                Text(
                  '항목마다 누가 낼지 정해 두고, 낸 것만 적는다. 이번 달 누가 무엇을 냈는지 둘이 같은 화면을 본다.',
                  style: TextStyle(color: muted, fontSize: 14, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LedgerCard(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('나눠 내는 항목', style: heading),
                const SizedBox(height: 4),
                Text('기타 항목은 자동으로 생긴다. 나중에 설정에서 고칠 수 있다.',
                    style: TextStyle(color: muted, fontSize: 13)),
                const SizedBox(height: 8),
                for (final d in _drafts) _draftRow(d),
                if (_createError != null) _errorText(_createError!),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                  child: const Text('장부 만들기'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LedgerCard(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('초대 코드로 합류', style: heading),
                const SizedBox(height: 4),
                Text('상대가 장부를 먼저 만들었다면, 설정에 있는 8자리 코드를 받아 넣는다.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.4)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _code,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        enableSuggestions: false,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp('[A-Za-z0-9]')),
                          LengthLimitingTextInputFormatter(8),
                        ],
                        onSubmitted: (_) => _join(),
                        style: const TextStyle(
                            fontSize: 18,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w600,
                            fontFeatures: ledgerFigures),
                        decoration: const InputDecoration(hintText: '초대 코드'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _busy ? null : _join,
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(72, 52)),
                      child: const Text('합류'),
                    ),
                  ],
                ),
                if (_joinError != null) _errorText(_joinError!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorText(String msg) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(msg,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );

  Widget _draftRow(_Draft d) {
    final muted = LedgerColors.muted(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: d.on,
                onChanged: (v) => setState(() => d.on = v ?? false),
              ),
              Expanded(
                child: Text(d.name,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              Text(d.kind == LedgerItemKind.fixed ? '매달 한 번' : '쓸 때마다',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
          ),
          if (d.on)
            Padding(
              padding: const EdgeInsets.only(left: 48),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SeatToggle(
                    names: const {1: '나', 2: '상대'},
                    value: d.owner,
                    onChanged: (s) => setState(() => d.owner = s),
                  ),
                  if (d.kind == LedgerItemKind.fixed)
                    SizedBox(
                      width: 150,
                      child: TextField(
                        controller: d.amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(9),
                        ],
                        style: const TextStyle(fontSize: 16),
                        decoration: const InputDecoration(
                          // 폰 폭에서 잘리지 않게 짧게 쓴다(항목 줄에 이미 '매달 한 번'이 있다).
                          hintText: '금액 (선택)',
                          suffixText: '원',
                          isDense: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
