// 공동 장부 DTO. 필드 이름은 서버 record(chat-service `ledger.dto`)와 같다.
// 담당자와 낸 사람은 사용자 ID가 아니라 장부 안의 자리(seat 1·2)다.

enum LedgerItemKind {
  fixed('FIXED'),
  variable('VARIABLE');

  const LedgerItemKind(this.wire);

  final String wire;

  static LedgerItemKind parse(Object? v) =>
      v == 'FIXED' ? LedgerItemKind.fixed : LedgerItemKind.variable;
}

/// 서버 LocalDate 형식(`2026-12-09`).
String ledgerDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// 월 파라미터 형식(`2026-12`).
String ledgerMonth(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}';

String _two(int n) => n.toString().padLeft(2, '0');

DateTime _parseDate(Object? v) {
  final p = (v as String).split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

int? _int(Object? v) => v == null ? null : (v as num).toInt();

class ItemInput {
  final String name;
  final int? ownerSeat;
  final LedgerItemKind kind;
  final int? fixedAmount;
  final int? dueDay;

  const ItemInput({
    required this.name,
    required this.ownerSeat,
    required this.kind,
    this.fixedAmount,
    this.dueDay,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'ownerSeat': ownerSeat,
        'kind': kind.wire,
        'fixedAmount': fixedAmount,
        'dueDay': dueDay,
      };
}

class EntryInput {
  final int itemId;
  final int amount;
  final DateTime spentOn;
  final String? memo;

  /// null이면 서버 기본값(고정비는 담당자, 그 밖에는 기록하는 사람)을 쓴다.
  final int? payerSeat;

  const EntryInput({
    required this.itemId,
    required this.amount,
    required this.spentOn,
    this.memo,
    this.payerSeat,
  });

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'amount': amount,
        'spentOn': ledgerDate(spentOn),
        'memo': memo,
        'payerSeat': payerSeat,
      };
}

class MemberView {
  final int seat;
  final String name;
  final bool joined;

  const MemberView(
      {required this.seat, required this.name, required this.joined});

  factory MemberView.fromJson(Map<String, dynamic> j) => MemberView(
        seat: _int(j['seat'])!,
        name: j['name'] as String? ?? '상대',
        joined: j['joined'] as bool? ?? false,
      );
}

class ItemView {
  final int id;
  final String name;
  final int? ownerSeat;
  final LedgerItemKind kind;
  final int? fixedAmount;
  final int? dueDay;
  final bool other;
  final bool archived;
  final bool paid;
  final int monthTotal;
  final int count;
  final int? lastMonthAmount;

  /// 지난달 이 항목 기록 합(없으면 0).
  final int prevMonthTotal;

  const ItemView({
    required this.id,
    required this.name,
    required this.ownerSeat,
    required this.kind,
    this.fixedAmount,
    this.dueDay,
    this.other = false,
    this.archived = false,
    this.paid = false,
    this.monthTotal = 0,
    this.count = 0,
    this.lastMonthAmount,
    this.prevMonthTotal = 0,
  });

  bool get isFixed => kind == LedgerItemKind.fixed;

  factory ItemView.fromJson(Map<String, dynamic> j) => ItemView(
        id: _int(j['id'])!,
        name: j['name'] as String,
        ownerSeat: _int(j['ownerSeat']),
        kind: LedgerItemKind.parse(j['kind']),
        fixedAmount: _int(j['fixedAmount']),
        dueDay: _int(j['dueDay']),
        other: j['other'] as bool? ?? false,
        archived: j['archived'] as bool? ?? false,
        paid: j['paid'] as bool? ?? false,
        monthTotal: _int(j['monthTotal']) ?? 0,
        count: _int(j['count']) ?? 0,
        lastMonthAmount: _int(j['lastMonthAmount']),
        prevMonthTotal: _int(j['prevMonthTotal']) ?? 0,
      );
}

class SeatTotal {
  final int seat;
  final int amount;

  const SeatTotal({required this.seat, required this.amount});

  factory SeatTotal.fromJson(Map<String, dynamic> j) =>
      SeatTotal(seat: _int(j['seat'])!, amount: _int(j['amount']) ?? 0);
}

class CoverView {
  final int payerSeat;
  final int ownerSeat;
  final int amount;

  const CoverView(
      {required this.payerSeat, required this.ownerSeat, required this.amount});

  factory CoverView.fromJson(Map<String, dynamic> j) => CoverView(
        payerSeat: _int(j['payerSeat'])!,
        ownerSeat: _int(j['ownerSeat'])!,
        amount: _int(j['amount']) ?? 0,
      );
}

class MonthView {
  final String month;
  final int mySeat;
  final String inviteCode;
  final List<MemberView> members;
  final List<SeatTotal> totals;
  final List<ItemView> items;
  final List<CoverView> covers;

  /// 지난달 장부 전체 합. 사람별 비교 값은 없다.
  final int prevTotal;

  const MonthView({
    required this.month,
    required this.mySeat,
    required this.inviteCode,
    required this.members,
    required this.totals,
    required this.items,
    required this.covers,
    this.prevTotal = 0,
  });

  int get partnerSeat => mySeat == 1 ? 2 : 1;

  String memberName(int seat) {
    for (final m in members) {
      if (m.seat == seat) return m.name;
    }
    return '상대';
  }

  bool partnerJoined() => members.any((m) => m.seat == partnerSeat && m.joined);

  /// 이번 달 장부 전체 합(두 사람이 낸 금액 합).
  int get total => totals.fold(0, (sum, t) => sum + t.amount);

  int totalFor(int seat) {
    for (final t in totals) {
      if (t.seat == seat) return t.amount;
    }
    return 0;
  }

  static List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) =>
      ((v as List?) ?? const [])
          .map((e) => f(Map<String, dynamic>.from(e as Map)))
          .toList();

  factory MonthView.fromJson(Map<String, dynamic> j) => MonthView(
        month: j['month'] as String,
        mySeat: _int(j['mySeat'])!,
        inviteCode: j['inviteCode'] as String? ?? '',
        members: _list(j['members'], MemberView.fromJson),
        totals: _list(j['totals'], SeatTotal.fromJson),
        items: _list(j['items'], ItemView.fromJson),
        covers: _list(j['covers'], CoverView.fromJson),
        prevTotal: _int(j['prevTotal']) ?? 0,
      );
}

class EntryView {
  final int id;
  final int itemId;
  final String itemName;
  final int payerSeat;
  final int? ownerSeat;
  final bool cover;
  final int amount;
  final DateTime spentOn;
  final String? memo;

  const EntryView({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.payerSeat,
    required this.ownerSeat,
    required this.cover,
    required this.amount,
    required this.spentOn,
    this.memo,
  });

  factory EntryView.fromJson(Map<String, dynamic> j) => EntryView(
        id: _int(j['id'])!,
        itemId: _int(j['itemId'])!,
        itemName: j['itemName'] as String? ?? '',
        payerSeat: _int(j['payerSeat'])!,
        ownerSeat: _int(j['ownerSeat']),
        cover: j['cover'] as bool? ?? false,
        amount: _int(j['amount']) ?? 0,
        spentOn: _parseDate(j['spentOn']),
        memo: j['memo'] as String?,
      );
}
