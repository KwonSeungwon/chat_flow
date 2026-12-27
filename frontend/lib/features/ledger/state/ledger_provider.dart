import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_provider.dart';
import 'ledger_api.dart';
import 'ledger_models.dart';

/// 장부의 "오늘"(Asia/Seoul 달력 날짜). 서버 월 경계와 맞춘다. 테스트에서 고정한다.
final ledgerTodayProvider = Provider<DateTime Function()>((ref) => () {
      final seoul = DateTime.now().toUtc().add(const Duration(hours: 9));
      return DateTime(seoul.year, seoul.month, seoul.day);
    });

/// 첫 화면에서 보고 있는 달(`YYYY-MM`). 기본은 이번 달, 계정이 바뀌면 리셋한다.
/// 장부 화면을 완전히 나가면 버려져서 다시 들어오면 이번 달부터 본다.
final selectedMonthProvider = StateProvider.autoDispose<String>((ref) {
  ref.watch(authProvider.select((s) => s.userId));
  return ledgerMonth(ref.watch(ledgerTodayProvider)());
});

/// 고른 달의 장부 화면. 장부가 없으면 null(시작 화면).
final ledgerMonthProvider = FutureProvider.autoDispose<MonthView?>((ref) {
  ref.watch(authProvider.select((s) => s.userId));
  final month = ref.watch(selectedMonthProvider);
  return ref.watch(ledgerApiProvider).month(month);
});

/// 설정 화면의 전체 항목(보관한 항목 포함).
final ledgerItemsProvider = FutureProvider.autoDispose<List<ItemView>>((ref) {
  ref.watch(authProvider.select((s) => s.userId));
  return ref.watch(ledgerApiProvider).items();
});

/// 고른 달의 한 항목 기록.
final itemEntriesProvider =
    FutureProvider.autoDispose.family<List<EntryView>, int>((ref, itemId) {
  ref.watch(authProvider.select((s) => s.userId));
  final month = ref.watch(selectedMonthProvider);
  return ref.watch(ledgerApiProvider).entries(month: month, itemId: itemId);
});

/// 고른 달의 모든 기록(달력 보기).
final monthEntriesProvider =
    FutureProvider.autoDispose<List<EntryView>>((ref) {
  ref.watch(authProvider.select((s) => s.userId));
  final month = ref.watch(selectedMonthProvider);
  return ref.watch(ledgerApiProvider).entries(month: month);
});

/// 첫 화면 보기 방식. 장부 화면을 나가면 목록으로 돌아간다.
enum LedgerViewMode { list, calendar }

final ledgerViewModeProvider =
    StateProvider.autoDispose<LedgerViewMode>((ref) => LedgerViewMode.list);

/// 기록·항목이 바뀐 뒤 첫 화면과 항목 기록을 다시 읽는다. 스낵바 "되돌리기"처럼
/// 위젯이 사라진 뒤에도 부를 수 있게 컨테이너를 받는다
/// (`ProviderScope.containerOf(context, listen: false)`).
void refreshLedger(ProviderContainer container) {
  container.invalidate(ledgerMonthProvider);
  container.invalidate(itemEntriesProvider);
  container.invalidate(monthEntriesProvider);
  container.invalidate(ledgerItemsProvider);
}
