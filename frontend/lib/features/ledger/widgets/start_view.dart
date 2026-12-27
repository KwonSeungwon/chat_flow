import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/ledger_api.dart';
import '../state/ledger_models.dart';
import '../state/ledger_provider.dart';
import 'ledger_style.dart';

class _Draft {
  _Draft(this.name, this.kind, this.example);

  final String name;
  final LedgerItemKind kind;

  /// 미리보기에 금액을 안 적었을 때 보여 줄 예시 금액.
  final int example;
  bool on = true;

  /// 만드는 사람이 자리 1, 상대가 자리 2다.
  int owner = 1;
  final amount = TextEditingController();

  bool get fixed => kind == LedgerItemKind.fixed;
  int get shown => int.tryParse(amount.text) ?? example;
}

/// 장부가 없을 때: 추천 항목으로 장부를 만들거나 초대 코드로 합류한다.
/// 고른 항목·담당·금액이 미리보기 장부에 바로 그려진다.
class LedgerStartView extends ConsumerStatefulWidget {
  const LedgerStartView({super.key});

  @override
  ConsumerState<LedgerStartView> createState() => _LedgerStartViewState();
}

class _LedgerStartViewState extends ConsumerState<LedgerStartView> {
  final _drafts = [
    _Draft('월세·관리비', LedgerItemKind.fixed, 650000),
    _Draft('공과금·통신비', LedgerItemKind.fixed, 184000),
    _Draft('장보기·외식', LedgerItemKind.variable, 412000),
    _Draft('구독료', LedgerItemKind.fixed, 27000),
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
            fixedAmount: d.fixed ? int.tryParse(d.amount.text) : null,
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
    final month = ref.watch(ledgerTodayProvider)().month;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 960;
      final intro = [
        _Headline(wide: wide),
        SizedBox(height: wide ? 28 : 20),
        _Preview(month: month, drafts: _drafts),
        SizedBox(height: wide ? 28 : 22),
        const _Points(),
      ];
      final form = [
        _pickCard(),
        const SizedBox(height: 12),
        _joinCard(),
      ];

      if (wide) {
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(32, 24, 32, 40 + bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: intro),
                    ),
                  ),
                  const SizedBox(width: 56),
                  SizedBox(
                    width: 440,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: form),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: LedgerWidth.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...intro, const SizedBox(height: 28), ...form],
            ),
          ),
        ),
      );
    });
  }

  Widget _pickCard() {
    final muted = LedgerColors.muted(context);
    return LedgerCard(
      key: const ValueKey('ledger-start-form'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('무엇을 나눠 낼까',
                style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: LedgerColors.ink(context))),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('고르고 누가 낼지만 정하면 된다. 금액은 비워 둬도 된다.',
                style: TextStyle(color: muted, fontSize: 13.5, height: 1.45)),
          ),
          const SizedBox(height: 14),
          for (final d in _drafts) ...[
            _ItemTile(
              key: ValueKey('ledger-start-item-${d.name}'),
              draft: d,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 8),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Text('기타 항목은 자동으로 생긴다.\n나중에 설정에서 고칠 수 있다.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.4)),
          ),
          if (_createError != null) _errorText(_createError!),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _create,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            child: const Text('장부 만들기'),
          ),
        ],
      ),
    );
  }

  Widget _joinCard() {
    final muted = LedgerColors.muted(context);
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('초대 코드로 합류',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: LedgerColors.ink(context))),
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
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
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
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(72, 52)),
                child: const Text('합류'),
              ),
            ],
          ),
          if (_joinError != null) _errorText(_joinError!),
        ],
      ),
    );
  }

  Widget _errorText(String msg) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(msg,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );
}

class _Headline extends StatelessWidget {
  const _Headline({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        '둘이 같이 보는\n생활비 장부',
        style: TextStyle(
          fontSize: wide ? 44 : 32,
          height: 1.18,
          fontWeight: FontWeight.w800,
          letterSpacing: wide ? -1.4 : -0.9,
          color: LedgerColors.ink(context),
        ),
      ),
    );
  }
}

/// 장부가 해 주는 일 세 가지. 앞의 작은 그림은 미리보기 속 같은 표시를 가리킨다.
class _Points extends StatelessWidget {
  const _Points();

  @override
  Widget build(BuildContext context) {
    final seat1 = LedgerColors.seat(context, 1);
    final seat2 = LedgerColors.seat(context, 2);
    final seal = LedgerColors.seal(context);

    Widget dot(Color c) => Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        );

    final rows = <(Widget, String)>[
      (
        Row(mainAxisSize: MainAxisSize.min, children: [
          dot(seat1),
          const SizedBox(width: 4),
          dot(seat2),
        ]),
        '항목마다 누가 낼지 정해 둔다.',
      ),
      (
        Transform.rotate(
          angle: -0.08,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: seal, width: 1.4),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text('냄',
                style: TextStyle(
                    color: seal,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    height: 1.2)),
          ),
        ),
        '냈으면 눌러서 도장을 찍는다. 낸 것만 적힌다.',
      ),
      (
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            width: 26,
            height: 6,
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 3, child: ColoredBox(color: seat1)),
              Expanded(flex: 2, child: ColoredBox(color: seat2)),
            ]),
          ),
        ),
        '누가 얼마 냈는지 둘이 같은 화면을 본다.',
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (mark, text) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 큰 글자에서도 도장이 잘리지 않게 높이는 최소값만 둔다.
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                        minWidth: 34, maxWidth: 34, minHeight: 22),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        heightFactor: 1,
                        child: mark),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(text,
                        style: TextStyle(
                            color: LedgerColors.ink(context),
                            fontSize: 15,
                            height: 1.45)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 고른 항목으로 그린 장부 첫 화면 축소판. 실제 장부의 합계 카드와 고정비 줄을 닮았다.
/// 고정비는 마지막 하나만 "아직"이고 나머지는 냄 도장이 찍혀 있다.
class _Preview extends StatefulWidget {
  const _Preview({required this.month, required this.drafts});

  final int month;
  final List<_Draft> drafts;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview>
    with SingleTickerProviderStateMixin {
  /// 처음 한 번 도장이 찍히는 움직임. 끝난 뒤 새로 생긴 도장은 그대로 보인다.
  /// 앞 40%는 화면이 자리 잡을 때까지 기다리는 몫이다.
  late final _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 880));
  late final _press =
      CurvedAnimation(parent: _controller, curve: const Interval(0.4, 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isDismissed && !_controller.isAnimating) {
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _press.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final rule = LedgerColors.rule(context);

    final on = [
      for (final d in widget.drafts)
        if (d.on) d
    ];
    final fixed = [
      for (final d in on)
        if (d.fixed) d
    ];
    final unpaid = fixed.length >= 2 ? fixed.last : null;
    // 변동비는 쓴 사람이 적으니 담당이 6, 상대가 4를 쓴 것처럼 나눠 보인다.
    int share(_Draft d, int seat) {
      if (d == unpaid) return 0;
      if (d.fixed) return d.owner == seat ? d.shown : 0;
      final mine = d.shown * 6 ~/ 10;
      return d.owner == seat ? mine : d.shown - mine;
    }

    int sumFor(int seat) => on.fold(0, (s, d) => s + share(d, seat));
    final amounts = [sumFor(1), sumFor(2)];
    final total = amounts[0] + amounts[1];

    Widget seatSum(int seat) => Column(
          crossAxisAlignment:
              seat == 1 ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            SeatTag(seat: seat, name: seat == 1 ? '나' : '상대'),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(won(amounts[seat - 1]),
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: ledgerFigures,
                      color: ink)),
            ),
          ],
        );

    final sheet = LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${widget.month}월 장부 전체',
                    style: TextStyle(
                        color: muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ),
              LedgerPill(text: '미리보기', color: muted),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(won(total),
                style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    height: 1.2,
                    fontFeatures: ledgerFigures,
                    color: ink)),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: total == 0
                  ? ColoredBox(color: LedgerColors.fill(context))
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < 2; i++)
                          if (amounts[i] > 0)
                            Expanded(
                              flex: (amounts[i] * 1000 ~/ total).clamp(1, 1000),
                              child: ColoredBox(
                                  color: LedgerColors.seat(context, i + 1)),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: seatSum(1)),
            const SizedBox(width: 12),
            Expanded(child: seatSum(2)),
          ]),
          const SizedBox(height: 12),
          Divider(height: 1, color: rule),
          if (on.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('항목을 고르면 여기에 그려진다.',
                  style: TextStyle(color: muted, fontSize: 14)),
            ),
          for (final d in on)
            _PreviewRow(
              key: ValueKey(d.name),
              draft: d,
              paid: d.fixed ? d != unpaid : null,
              press: _press,
              last: identical(d, on.last),
            ),
        ],
      ),
    );

    // 뒤에 비스듬히 깔린 한 장은 상대 몫의 장부다. 둘이 같은 장부를 본다는 뜻만 남긴다.
    return Semantics(
      container: true,
      label: '장부 미리보기',
      child: Stack(
        key: const ValueKey('ledger-start-preview'),
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Transform.rotate(
              angle: 0.035,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                      LedgerColors.seat(context, 2).withAlpha(34),
                      LedgerColors.card(context)),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          sheet,
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    super.key,
    required this.draft,
    required this.paid,
    required this.press,
    required this.last,
  });

  final _Draft draft;

  /// 고정비면 냄 여부, 변동비면 null.
  final bool? paid;
  final Animation<double> press;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final seal = LedgerColors.seal(context);
    final amount = Text(won(draft.shown),
        style: TextStyle(
            color: paid == null ? ink : muted,
            fontSize: paid == null ? 15 : 13,
            fontWeight: paid == null ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: ledgerFigures));

    final Widget trailing;
    if (paid == null) {
      trailing = amount;
    } else if (paid!) {
      trailing = AnimatedBuilder(
        animation: press,
        builder: (_, child) {
          final t = Curves.easeOutBack.transform(press.value);
          return Opacity(
            opacity: press.value.clamp(0.0, 1.0),
            child: Transform.scale(scale: 1.6 - 0.6 * t, child: child),
          );
        },
        child: Transform.rotate(
          angle: -0.08,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              border: Border.all(color: seal, width: 1.8),
              borderRadius: BorderRadius.circular(6),
              color: seal.withAlpha(18),
            ),
            child: Text('냄 ✓',
                style: TextStyle(
                    color: seal,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5)),
          ),
        ),
      );
    } else {
      trailing = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: muted.withAlpha(150), width: 1.2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text('아직',
            style: TextStyle(
                color: muted, fontSize: 13, fontWeight: FontWeight.w600)),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: LedgerColors.rule(context))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(draft.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: ink, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SeatTag(
                        seat: draft.owner, name: draft.owner == 1 ? '나' : '상대'),
                    if (paid != null) amount,
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }
}

/// 나눠 낼 항목 하나. 고르면 담당과(고정비는) 금액 칸이 펼쳐진다.
class _ItemTile extends StatelessWidget {
  const _ItemTile({super.key, required this.draft, required this.onChanged});

  final _Draft draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final ink = LedgerColors.ink(context);
    final muted = LedgerColors.muted(context);
    final accent = LedgerColors.accent(context);
    final rule = LedgerColors.rule(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: d.on ? LedgerColors.fill(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: d.on ? Colors.transparent : rule, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            checked: d.on,
            child: InkWell(
              key: const ValueKey('pick'),
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                d.on = !d.on;
                onChanged();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: d.on ? accent : Colors.transparent,
                        border: Border.all(
                            color: d.on ? accent : muted.withAlpha(140),
                            width: 1.8),
                      ),
                      child: d.on
                          ? Icon(Icons.check_rounded,
                              size: 16, color: LedgerColors.onAccent(context))
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(d.name,
                          style: TextStyle(
                              color: d.on ? ink : muted,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                    ),
                    Text(d.fixed ? '매달 한 번' : '쓸 때마다',
                        style: TextStyle(color: muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: !d.on
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SeatToggle(
                          names: const {1: '나', 2: '상대'},
                          value: d.owner,
                          onChanged: (s) {
                            d.owner = s;
                            onChanged();
                          },
                        ),
                        if (d.fixed)
                          SizedBox(
                            width: 168,
                            child: TextField(
                              controller: d.amount,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(9),
                              ],
                              onChanged: (_) => onChanged(),
                              style: const TextStyle(fontSize: 16),
                              decoration: InputDecoration(
                                // 폰 폭에서 잘리지 않게 짧게 쓴다(항목 줄에 이미 '매달 한 번'이 있다).
                                hintText: '금액 (선택)',
                                suffixText: '원',
                                isDense: true,
                                filled: true,
                                fillColor: LedgerColors.card(context),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
