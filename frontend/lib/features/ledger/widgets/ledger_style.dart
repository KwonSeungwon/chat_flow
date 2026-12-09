import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// 장부 색. 자리마다 색을 고정해 두 사람이 같은 사람을 같은 색으로 본다.
/// 납부 도장은 인주색이다.
class LedgerColors {
  static bool _dark(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark;

  static Color seat(BuildContext c, int? seat) {
    if (seat == null) return ChatPalette.of(c).meta;
    if (seat == 1) {
      return _dark(c) ? const Color(0xFF8EA4FF) : const Color(0xFF4F6EE6);
    }
    return _dark(c) ? const Color(0xFFF2B45A) : const Color(0xFFB86E0B);
  }

  static Color seal(BuildContext c) =>
      _dark(c) ? const Color(0xFFFF7A6E) : const Color(0xFFC8372D);

  static Color rule(BuildContext c) => Theme.of(c).dividerColor;

  static Color muted(BuildContext c) => ChatPalette.of(c).meta;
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
