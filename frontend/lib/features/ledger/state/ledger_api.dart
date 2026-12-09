import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_response.dart';
import '../../../core/network/dio_client.dart';
import 'ledger_models.dart';

/// 장부 API 오류. [code]는 서버 오류 코드(`LEDGER_NOT_FOUND`,
/// `INVITE_NOT_FOUND`, `ALREADY_IN_BOOK`, `BOOK_FULL`, `VALIDATION_ERROR`,
/// `LEDGER_UNAVAILABLE` 등)이거나 클라이언트가 붙인 `OFFLINE`, `PARSE_ERROR`,
/// `UNKNOWN`이다.
class LedgerApiException implements Exception {
  static const ledgerNotFound = 'LEDGER_NOT_FOUND';
  static const inviteNotFound = 'INVITE_NOT_FOUND';
  static const alreadyInBook = 'ALREADY_IN_BOOK';
  static const bookFull = 'BOOK_FULL';
  static const unavailable = 'LEDGER_UNAVAILABLE';
  static const offline = 'OFFLINE';

  final String code;
  final int? statusCode;
  final String message;

  LedgerApiException(this.code, {this.statusCode, this.message = ''});

  /// 화면에 보일 문장.
  String get userMessage => switch (code) {
        inviteNotFound => '초대 코드를 찾지 못했다. 코드를 다시 확인해 줘.',
        alreadyInBook => '이미 다른 장부에 들어가 있다.',
        bookFull => '이 장부에는 이미 두 사람이 있다.',
        offline => '서버에 연결할 수 없다. 잠시 뒤 다시 시도해 줘.',
        unavailable => '장부 서버가 잠시 멈췄다. 잠시 뒤 다시 시도해 줘.',
        _ => message.isNotEmpty ? message : '요청을 처리하지 못했다.',
      };

  @override
  String toString() => 'LedgerApiException($code): $message';
}

class LedgerApi {
  final Dio _dio;

  LedgerApi(this._dio);

  /// [month]가 null이면 이번 달. 장부가 없으면 null.
  Future<MonthView?> month(String? month) async {
    try {
      return await _call(() async {
        final resp = await _dio.get('/api/ledger/month',
            queryParameters: {if (month != null) 'month': month});
        return MonthView.fromJson(_map(resp.data));
      });
    } on LedgerApiException catch (e) {
      if (e.code == LedgerApiException.ledgerNotFound) return null;
      rethrow;
    }
  }

  Future<MonthView> create(List<ItemInput> items) => _call(() async {
        final resp = await _dio.post('/api/ledger/books',
            data: {'items': items.map((e) => e.toJson()).toList()});
        return MonthView.fromJson(_map(resp.data));
      });

  Future<MonthView> join(String code) => _call(() async {
        final resp =
            await _dio.post('/api/ledger/join', data: {'inviteCode': code});
        return MonthView.fromJson(_map(resp.data));
      });

  Future<void> leave() => _call(() async {
        await _dio.post('/api/ledger/leave');
      });

  Future<ItemView> addItem(ItemInput input) => _call(() async {
        final resp = await _dio.post('/api/ledger/items', data: input.toJson());
        return ItemView.fromJson(_map(resp.data));
      });

  /// [patch]는 서버 `ItemPatch` 필드 중 바꿀 것만 담는다.
  Future<void> patchItem(int id, Map<String, dynamic> patch) => _call(() async {
        await _dio.patch('/api/ledger/items/$id', data: patch);
      });

  /// 설정 화면용 전체 항목(보관한 항목 포함).
  Future<List<ItemView>> items() => _call(() async {
        final resp = await _dio.get('/api/ledger/items');
        return apiResponseList(resp.data)
            .map((e) => ItemView.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      });

  Future<List<EntryView>> entries({String? month, int? itemId}) =>
      _call(() async {
        final resp = await _dio.get('/api/ledger/entries', queryParameters: {
          if (month != null) 'month': month,
          if (itemId != null) 'itemId': itemId,
        });
        return apiResponseList(resp.data)
            .map((e) => EntryView.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      });

  Future<EntryView> addEntry(EntryInput input) => _call(() async {
        final resp =
            await _dio.post('/api/ledger/entries', data: input.toJson());
        return EntryView.fromJson(_map(resp.data));
      });

  Future<EntryView> patchEntry(int id, EntryInput input) => _call(() async {
        final resp =
            await _dio.patch('/api/ledger/entries/$id', data: input.toJson());
        return EntryView.fromJson(_map(resp.data));
      });

  Future<void> deleteEntry(int id) => _call(() async {
        await _dio.delete('/api/ledger/entries/$id');
      });

  static Map<String, dynamic> _map(Object? payload) {
    final map = apiResponseMap(payload);
    if (map == null) throw const FormatException('expected object');
    return map;
  }

  static Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw _mapError(e);
    } on TypeError catch (_) {
      throw LedgerApiException('PARSE_ERROR', message: '응답 형식 오류');
    } on FormatException catch (_) {
      throw LedgerApiException('PARSE_ERROR', message: '응답 형식 오류');
    }
  }

  static LedgerApiException _mapError(DioException e) {
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return LedgerApiException(LedgerApiException.offline,
          message: '서버에 연결할 수 없습니다.');
    }
    final data = e.response?.data;
    var code = 'UNKNOWN';
    var message = '';
    if (data is Map) {
      code = data['code']?.toString() ?? code;
      message = data['message']?.toString() ?? message;
    }
    // 게이트웨이 서킷/타임아웃 폴백은 503(또는 JSON이 아닌 본문)을 준다.
    if (e.response?.statusCode == 503) code = LedgerApiException.unavailable;
    return LedgerApiException(code,
        statusCode: e.response?.statusCode, message: message);
  }
}

final ledgerApiProvider = Provider<LedgerApi>((ref) {
  return LedgerApi(ref.watch(dioClientProvider).dio);
});
