import 'dart:async';

import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';

/// 테스트용 장부 화면. 기본은 상대가 아직 합류하지 않은 12월.
MonthView fakeMonth({
  String month = '2026-12',
  int mySeat = 1,
  bool partnerJoined = false,
  String partnerName = '상대',
  List<ItemView>? items,
  List<CoverView> covers = const [],
  int myTotal = 0,
  int partnerTotal = 0,
  int prevTotal = 0,
}) {
  final partnerSeat = mySeat == 1 ? 2 : 1;
  return MonthView(
    month: month,
    mySeat: mySeat,
    inviteCode: 'AB3CD4EF',
    members: [
      MemberView(seat: mySeat, name: '민호', joined: true),
      MemberView(seat: partnerSeat, name: partnerName, joined: partnerJoined),
    ]..sort((a, b) => a.seat.compareTo(b.seat)),
    totals: [
      SeatTotal(seat: mySeat, amount: myTotal),
      SeatTotal(seat: partnerSeat, amount: partnerTotal),
    ],
    items: items ?? fakeItems,
    covers: covers,
    prevTotal: prevTotal,
  );
}

const fakeItems = [
  ItemView(
      id: 1,
      name: '월세·관리비',
      ownerSeat: 1,
      kind: LedgerItemKind.fixed,
      fixedAmount: 650000,
      paid: true,
      monthTotal: 650000,
      count: 1),
  ItemView(
      id: 2,
      name: '공과금·통신비',
      ownerSeat: 2,
      kind: LedgerItemKind.fixed,
      lastMonthAmount: 132000),
  ItemView(
      id: 3,
      name: '장보기·외식',
      ownerSeat: 2,
      kind: LedgerItemKind.variable,
      monthTotal: 184000,
      count: 6),
  ItemView(id: 4, name: '구독료', ownerSeat: 1, kind: LedgerItemKind.variable),
  ItemView(
      id: 9,
      name: '기타',
      ownerSeat: null,
      kind: LedgerItemKind.variable,
      other: true),
];

/// 호출을 기록하고 준비한 값을 돌려주는 가짜 API.
/// `*Result`에 LedgerApiException을 넣으면 그 호출이 던진다.
class FakeLedgerApi implements LedgerApi {
  Object? monthResult;
  final monthCalls = <String?>[];

  final created = <List<ItemInput>>[];
  final joinCodes = <String>[];
  Object? joinResult;
  int leaveCalls = 0;
  final addedItems = <ItemInput>[];
  final patchedItems = <(int, Map<String, dynamic>)>[];

  Object entriesResult = const <EntryView>[];
  final entriesCalls = <(String?, int?)>[];

  final addedEntries = <EntryInput>[];
  Object? addEntryError;
  final patchedEntries = <(int, EntryInput)>[];
  final deletedEntries = <int>[];

  /// 채우면 addEntry가 이 완료를 기다린다(느린 회선 흉내).
  Completer<void>? addEntryGate;

  /// 설정 화면의 전체 항목. null이면 장부 화면의 항목을 돌려준다.
  List<ItemView>? itemsResult;
  Object? itemsError;

  FakeLedgerApi({Object? month}) : monthResult = month;

  T _take<T>(Object? v) {
    if (v is LedgerApiException) throw v;
    return v as T;
  }

  EntryView _view(int id, EntryInput e) => EntryView(
        id: id,
        itemId: e.itemId,
        itemName: '',
        payerSeat: e.payerSeat ?? 1,
        ownerSeat: null,
        cover: false,
        amount: e.amount,
        spentOn: e.spentOn,
        memo: e.memo,
      );

  @override
  Future<MonthView?> month(String? month) async {
    monthCalls.add(month);
    return _take<MonthView?>(monthResult);
  }

  @override
  Future<MonthView> create(List<ItemInput> items) async {
    created.add(items);
    final view = fakeMonth();
    monthResult = view;
    return view;
  }

  @override
  Future<MonthView> join(String code) async {
    joinCodes.add(code);
    final view = _take<MonthView>(joinResult ?? fakeMonth(mySeat: 2));
    monthResult = view;
    return view;
  }

  @override
  Future<void> leave() async {
    leaveCalls++;
    monthResult = null;
  }

  @override
  Future<ItemView> addItem(ItemInput input) async {
    addedItems.add(input);
    return ItemView(
        id: 100 + addedItems.length,
        name: input.name,
        ownerSeat: input.ownerSeat,
        kind: input.kind,
        fixedAmount: input.fixedAmount);
  }

  @override
  Future<void> patchItem(int id, Map<String, dynamic> patch) async {
    patchedItems.add((id, patch));
  }

  @override
  Future<List<ItemView>> items() async {
    if (itemsError != null) _take<Object>(itemsError);
    return itemsResult ?? (monthResult as MonthView?)?.items ?? const [];
  }

  @override
  Future<List<EntryView>> entries({String? month, int? itemId}) async {
    entriesCalls.add((month, itemId));
    return _take<List<EntryView>>(entriesResult);
  }

  @override
  Future<EntryView> addEntry(EntryInput input) async {
    if (addEntryGate != null) await addEntryGate!.future;
    if (addEntryError != null) _take<Object>(addEntryError);
    addedEntries.add(input);
    return _view(500 + addedEntries.length, input);
  }

  @override
  Future<EntryView> patchEntry(int id, EntryInput input) async {
    patchedEntries.add((id, input));
    return _view(id, input);
  }

  @override
  Future<void> deleteEntry(int id) async {
    deletedEntries.add(id);
  }
}
