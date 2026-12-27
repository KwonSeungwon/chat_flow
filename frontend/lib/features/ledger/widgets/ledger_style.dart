import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// 장부 색. 옅은 회색 바탕 위에 흰 카드를 올리고, 포인트 색은 앱 잉크 남색 하나다.
/// 자리마다 색을 고정해 두 사람이 같은 사람을 같은 색으로 본다. 납부 도장은 인주색이다.
class LedgerColors {
  static bool _dark(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark;

  static Color seat(BuildContext c, int? seat) {
    if (seat == null) return muted(c);
    if (seat == 1) {
      return _dark(c) ? const Color(0xFF8EA4FF) : const Color(0xFF4F6EE6);
    }
    return _dark(c) ? const Color(0xFFF2B45A) : const Color(0xFFB86E0B);
  }

  static Color seal(BuildContext c) =>
      _dark(c) ? const Color(0xFFFF7A6E) : const Color(0xFFC8372D);

  /// 화면 바탕.
  static Color canvas(BuildContext c) =>
      _dark(c) ? const Color(0xFF0F1217) : const Color(0xFFF2F4F7);

  /// 카드·시트 바탕.
  static Color card(BuildContext c) =>
      _dark(c) ? const Color(0xFF1A1E26) : const Color(0xFFFFFFFF);

  /// 본문 글자.
  static Color ink(BuildContext c) =>
      _dark(c) ? const Color(0xFFECEFF5) : const Color(0xFF1C2433);

  /// 포인트 색(주 버튼, 오늘, 곧 배지).
  static Color accent(BuildContext c) =>
      _dark(c) ? const Color(0xFFB7C4FF) : AppColors.ink;

  static Color onAccent(BuildContext c) =>
      _dark(c) ? const Color(0xFF141A2E) : Colors.white;

  static Color rule(BuildContext c) =>
      _dark(c) ? const Color(0xFF272C36) : const Color(0xFFEDEFF3);

  /// 카드 안 옅은 채움(키패드, 증감 알약, 칩).
  static Color fill(BuildContext c) =>
      _dark(c) ? const Color(0xFF232833) : const Color(0xFFF2F4F7);

  static Color muted(BuildContext c) =>
      _dark(c) ? const Color(0xFF8C95A7) : const Color(0xFF8B94A5);
}

/// 장부 화면에만 씌우는 테마. 시트와 대화상자도 이 테마를 물려받는다.
class LedgerTheme extends StatelessWidget {
  const LedgerTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final canvas = LedgerColors.canvas(context);
    final card = LedgerColors.card(context);
    final ink = LedgerColors.ink(context);
    final accent = LedgerColors.accent(context);
    final onAccent = LedgerColors.onAccent(context);
    final rule = LedgerColors.rule(context);
    final fill = LedgerColors.fill(context);
    final radius = BorderRadius.circular(14);

    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: canvas,
        dividerColor: rule,
        colorScheme: base.colorScheme.copyWith(
          primary: accent,
          onPrimary: onAccent,
          onSurface: ink,
          surfaceContainerLow: card,
          surfaceContainerHigh: card,
          surfaceContainerHighest: fill,
        ),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: canvas,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle:
              TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        bottomSheetTheme: base.bottomSheetTheme.copyWith(
          backgroundColor: card,
          surfaceTintColor: Colors.transparent,
          dragHandleColor: LedgerColors.muted(context).withAlpha(90),
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        ),
        dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: card,
          surfaceTintColor: Colors.transparent,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: onAccent,
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            side: BorderSide(color: rule, width: 1.4),
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        chipTheme: base.chipTheme.copyWith(
          color: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? accent : fill),
          side: BorderSide.none,
          showCheckmark: false,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          labelStyle: TextStyle(
              color: WidgetStateColor.resolveWith(
                  (s) => s.contains(WidgetState.selected) ? onAccent : ink),
              fontSize: 14,
              fontWeight: FontWeight.w600),
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith((s) =>
                s.contains(WidgetState.selected)
                    ? accent.withAlpha(36)
                    : Colors.transparent),
            foregroundColor: WidgetStateProperty.resolveWith((s) =>
                s.contains(WidgetState.selected)
                    ? ink
                    : LedgerColors.muted(context)),
            side: WidgetStatePropertyAll(BorderSide(color: rule, width: 1.4)),
          ),
        ),
        snackBarTheme: base.snackBarTheme.copyWith(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      child: child,
    );
  }
}

/// 장부 화면 내용을 가운데 두고 폭을 묶는다. 태블릿에서도 줄이 너무 길어지지 않는다.
class LedgerWidth extends StatelessWidget {
  const LedgerWidth({super.key, required this.child, this.heightFactor});

  static const maxWidth = 680.0;

  final Widget child;
  final double? heightFactor;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: heightFactor,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// 흰(다크는 짙은 회색) 둥근 카드. 그림자 없이 바탕 대비로만 나눈다.
class LedgerCard extends StatelessWidget {
  const LedgerCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: LedgerColors.card(context),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
  }
}

/// 카드 머리: 왼쪽 제목, 오른쪽 작은 요약.
class LedgerCardHeader extends StatelessWidget {
  const LedgerCardHeader({super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: TextStyle(
                    color: LedgerColors.ink(context),
                    fontSize: 16,
                    fontWeight: FontWeight.w700)),
          ),
          if (trailing != null)
            Text(trailing!,
                style: TextStyle(
                    color: LedgerColors.muted(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: ledgerFigures)),
        ],
      ),
    );
  }
}

/// 작은 상태 배지(지남·곧·대신 냄).
class LedgerPill extends StatelessWidget {
  const LedgerPill({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text,
          style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              height: 1.3)),
    );
  }
}

/// 금액 숫자는 자릿수가 흔들리지 않게 고정폭 숫자로 쓴다.
const ledgerFigures = [FontFeature.tabularFigures()];

String groupDigits(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String won(int n) => '${groupDigits(n)}원';

/// 이름 뒤 주격 조사(받침 있으면 "이", 없으면 "가").
String withSubject(String name) {
  if (name.isEmpty) return name;
  final c = name.codeUnitAt(name.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return '$name가';
  return (c - 0xAC00) % 28 == 0 ? '$name가' : '$name이';
}

/// `2026-12` → `2026년 12월`.
String monthTitle(String month) {
  final p = month.split('-');
  return '${p[0]}년 ${int.parse(p[1])}월';
}

/// `2026-12`에서 [delta]달 옮긴 달.
String shiftMonth(String month, int delta) {
  final p = month.split('-');
  final d = DateTime(int.parse(p[0]), int.parse(p[1]) + delta);
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
}

/// 보고 있는 달에 기록할 기본 날짜. 이번 달이면 오늘, 지난달이면 그 달 마지막 날.
DateTime defaultDateIn(String month, DateTime today) {
  final p = month.split('-');
  final y = int.parse(p[0]);
  final m = int.parse(p[1]);
  if (y == today.year && m == today.month) return today;
  final last = DateTime(y, m + 1, 0);
  return last.isAfter(today) ? today : last;
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// `12월 9일 (수)`.
String dayLabel(DateTime d) =>
    '${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';

/// 담당자 표시: 자리 색 점 + 이름.
class SeatTag extends StatelessWidget {
  const SeatTag(
      {super.key, required this.seat, required this.name, this.suffix});

  final int? seat;
  final String name;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final color = LedgerColors.seat(context, seat);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            suffix == null ? name : '$name $suffix',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: color, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// 두 사람 중 하나를 고르는 토글.
class SeatToggle extends StatelessWidget {
  const SeatToggle({
    super.key,
    required this.names,
    required this.value,
    required this.onChanged,
  });

  /// seat → 이름.
  final Map<int, String> names;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<int>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      segments: [
        for (final e in names.entries)
          ButtonSegment(
            value: e.key,
            label: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}
