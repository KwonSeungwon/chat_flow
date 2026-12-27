import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/ledger/state/ledger_api.dart';
import 'package:gossiplog/features/ledger/state/ledger_models.dart';

/// 경로별로 준비한 (status, body)를 돌려주는 가짜 어댑터.
class _FakeAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <String, Object?>{};
  final routes = <String, (int, Object?)>{};
  bool offline = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    if (requestStream != null) {
      final bytes = await requestStream.expand((c) => c).toList();
      bodies['${options.method} ${options.path}'] =
          jsonDecode(utf8.decode(bytes));
    }
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    final (status, body) = routes['${options.method} ${options.path}'] ??
        (404, {'status': 404, 'code': 'NOT_FOUND', 'message': 'x'});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _ok(Object? data) => {'success': true, 'data': data};

/// 상대가 아직 합류하지 않은 장부의 12월 화면.
final monthJson = {
  'month': '2026-12',
  'mySeat': 1,
  'inviteCode': 'AB3CD4EF',
  'members': [
    {'seat': 1, 'name': '민호', 'joined': true},
    {'seat': 2, 'name': '상대', 'joined': false},
  ],
  'totals': [
    {'seat': 1, 'amount': 120000},
    {'seat': 2, 'amount': 0},
  ],
  'items': [
    {
      'id': 3,
      'name': '월세·관리비',
      'ownerSeat': 1,
      'kind': 'FIXED',
      'fixedAmount': 650000,
      'dueDay': 25,
      'other': false,
      'paid': false,
      'monthTotal': 0,
      'count': 0,
      'lastMonthAmount': 650000,
      'prevMonthTotal': 650000,
    },
    {
      'id': 9,
      'name': '기타',
      'ownerSeat': null,
      'kind': 'VARIABLE',
      'fixedAmount': null,
      'dueDay': null,
      'other': true,
      'paid': false,
      'monthTotal': 120000,
      'count': 2,
      'lastMonthAmount': null,
    },
  ],
  'covers': [
    {'payerSeat': 1, 'ownerSeat': 2, 'amount': 45000},
  ],
  'prevTotal': 798000,
};

void main() {
  late _FakeAdapter adapter;
  late LedgerApi api;

  setUp(() {
    adapter = _FakeAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
      ..httpClientAdapter = adapter;
    api = LedgerApi(dio);
  });

  test('month parses MonthView with an empty partner seat', () async {
    adapter.routes['GET /api/ledger/month'] = (200, _ok(monthJson));
    final view = await api.month('2026-12');

    expect(adapter.requests.single.queryParameters['month'], '2026-12');
    expect(view, isNotNull);
    expect(view!.mySeat, 1);
    expect(view.inviteCode, 'AB3CD4EF');
    expect(view.members[1].joined, isFalse);
    expect(view.memberName(2), '상대');
    expect(view.totalFor(1), 120000);
    expect(view.totalFor(2), 0);
    final rent = view.items.first;
    expect(rent.kind, LedgerItemKind.fixed);
    expect(rent.fixedAmount, 650000);
    expect(rent.lastMonthAmount, 650000);
    expect(rent.paid, isFalse);
    final other = view.items.last;
    expect(other.ownerSeat, isNull);
    expect(other.other, isTrue);
    expect(other.kind, LedgerItemKind.variable);
    expect(other.count, 2);
    expect(view.covers.single.amount, 45000);
    expect(view.prevTotal, 798000);
    expect(rent.prevMonthTotal, 650000);
    // 필드가 없으면 0으로 읽는다.
    expect(other.prevMonthTotal, 0);
  });

  test('month without a book returns null', () async {
    adapter.routes['GET /api/ledger/month'] =
        (404, {'status': 404, 'code': 'LEDGER_NOT_FOUND', 'message': 'x'});
    expect(await api.month(null), isNull);
    expect(
        adapter.requests.single.queryParameters.containsKey('month'), isFalse);
  });

  test('other 404 is still an error', () async {
    // 게이트웨이 라우트가 없을 때처럼 장부 코드가 아닌 404는 숨기지 않는다.
    expect(
        () => api.month('2026-12'),
        throwsA(isA<LedgerApiException>()
            .having((e) => e.code, 'code', 'NOT_FOUND')));
  });

  test('join 409 BOOK_FULL maps to LedgerApiException', () async {
    adapter.routes['POST /api/ledger/join'] =
        (409, {'status': 409, 'code': 'BOOK_FULL', 'message': 'full'});
    await expectLater(
        api.join('AB3CD4EF'),
        throwsA(isA<LedgerApiException>()
            .having((e) => e.code, 'code', LedgerApiException.bookFull)
            .having((e) => e.statusCode, 'status', 409)));
    expect(adapter.bodies['POST /api/ledger/join'], {'inviteCode': 'AB3CD4EF'});
  });

  test('offline maps to OFFLINE', () async {
    adapter.offline = true;
    await expectLater(
        api.month(null),
        throwsA(isA<LedgerApiException>()
            .having((e) => e.code, 'code', LedgerApiException.offline)));
  });

  test('create sends items and parses MonthView', () async {
    adapter.routes['POST /api/ledger/books'] = (200, _ok(monthJson));
    final view = await api.create(const [
      ItemInput(
          name: '월세·관리비',
          ownerSeat: 1,
          kind: LedgerItemKind.fixed,
          fixedAmount: 650000),
      ItemInput(name: '장보기·외식', ownerSeat: 2, kind: LedgerItemKind.variable),
    ]);
    expect(view.month, '2026-12');
    expect(adapter.bodies['POST /api/ledger/books'], {
      'items': [
        {
          'name': '월세·관리비',
          'ownerSeat': 1,
          'kind': 'FIXED',
          'fixedAmount': 650000,
          'dueDay': null,
        },
        {
          'name': '장보기·외식',
          'ownerSeat': 2,
          'kind': 'VARIABLE',
          'fixedAmount': null,
          'dueDay': null,
        },
      ]
    });
  });

  test('addEntry sends a date string and parses EntryView', () async {
    adapter.routes['POST /api/ledger/entries'] = (
      200,
      _ok({
        'id': 41,
        'itemId': 3,
        'itemName': '장보기·외식',
        'payerSeat': 2,
        'ownerSeat': 1,
        'cover': true,
        'amount': 68000,
        'spentOn': '2026-12-09',
        'memo': null,
      })
    );
    final entry = await api.addEntry(EntryInput(
        itemId: 3,
        amount: 68000,
        spentOn: DateTime(2026, 12, 9),
        payerSeat: 2));
    expect(adapter.bodies['POST /api/ledger/entries'], {
      'itemId': 3,
      'amount': 68000,
      'spentOn': '2026-12-09',
      'memo': null,
      'payerSeat': 2,
    });
    expect(entry.id, 41);
    expect(entry.cover, isTrue);
    expect(entry.spentOn, DateTime(2026, 12, 9));
    expect(entry.memo, isNull);
  });

  test('entries sends month and itemId and parses the list', () async {
    adapter.routes['GET /api/ledger/entries'] = (
      200,
      _ok([
        {
          'id': 5,
          'itemId': 3,
          'itemName': '월세·관리비',
          'payerSeat': 1,
          'ownerSeat': 1,
          'cover': false,
          'amount': 650000,
          'spentOn': '2026-12-01',
          'memo': '12월분',
        }
      ])
    );
    final list = await api.entries(month: '2026-12', itemId: 3);
    expect(adapter.requests.single.queryParameters,
        {'month': '2026-12', 'itemId': 3});
    expect(list.single.memo, '12월분');
  });

  test('patch, delete, leave and addItem hit their paths', () async {
    adapter.routes['PATCH /api/ledger/items/3'] = (200, _ok(null));
    adapter.routes['DELETE /api/ledger/entries/5'] = (200, _ok(null));
    adapter.routes['POST /api/ledger/leave'] = (200, _ok(null));
    adapter.routes['POST /api/ledger/items'] = (
      200,
      _ok({
        'id': 12,
        'name': '구독료',
        'ownerSeat': 2,
        'kind': 'FIXED',
        'fixedAmount': null,
        'dueDay': null,
        'other': false,
        'paid': false,
        'monthTotal': 0,
        'count': 0,
        'lastMonthAmount': null,
      })
    );
    await api.patchItem(3, {'archived': true});
    await api.deleteEntry(5);
    await api.leave();
    final item = await api.addItem(
        const ItemInput(name: '구독료', ownerSeat: 2, kind: LedgerItemKind.fixed));
    expect(adapter.bodies['PATCH /api/ledger/items/3'], {'archived': true});
    expect(item.id, 12);
    expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
      'PATCH /api/ledger/items/3',
      'DELETE /api/ledger/entries/5',
      'POST /api/ledger/leave',
      'POST /api/ledger/items',
    ]);
  });
}
