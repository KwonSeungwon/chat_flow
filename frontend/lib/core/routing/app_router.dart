import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/auth_provider.dart';
import '../../features/auth/login_page.dart';
import '../../features/auth/social_callback_page.dart';
import '../../features/chat/chat_page.dart';
import '../../features/chat/screens/invite_join_screen.dart';
import '../../features/chat/screens/mentions_screen.dart';
import '../../features/chat/screens/scheduled_messages_screen.dart';
import '../../features/ledger/item_entries_page.dart';
import '../../features/ledger/ledger_page.dart';
import '../../features/ledger/ledger_settings_page.dart';
import '../../features/photobooth/photobooth_page.dart';
import '../../features/world/admin/question_review_page.dart';
import '../../features/world/collection_page.dart';
import '../../features/world/dungeon_page.dart';
import '../../features/world/review_page.dart';
import '../../features/world/world_page.dart';
import '../../features/world/world_theme.dart';

class _RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  late final ProviderSubscription<AuthState> _sub;

  _RouterNotifier(this._ref) {
    _sub = _ref.listen<AuthState>(authProvider, (_, __) => notifyListeners());
  }

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final auth = _ref.read(authProvider);
    if (!auth.isHydrated) return null;
    final loc = state.matchedLocation;
    final isLoginPage = loc == '/login';
    // 소셜 로그인 콜백은 아직 토큰이 없을 때 열린다. 로그인 화면처럼 비로그인 상태로 통과시킨다.
    final isSocialCallback = loc == '/social-callback';
    if (!auth.isAuthenticated && !isLoginPage && !isSocialCallback) {
      if (auth.loggedOut) return '/login';
      // Preserve the requested location (path + query) as the post-login target
      // (deep link while logged out, or a session that died with a 401)
      return '/login?redirect=${Uri.encodeComponent(state.uri.toString())}';
    }
    if (auth.isAuthenticated && isSocialCallback) return '/chat';
    if (auth.isAuthenticated && isLoginPage) {
      final redirect = state.uri.queryParameters['redirect'];
      if (redirect != null &&
          redirect.isNotEmpty &&
          redirect.startsWith('/') &&
          !redirect.startsWith('//')) {
        return redirect;
      }
      return '/chat';
    }
    return null;
  }
}

final _routerNotifierProvider = Provider<_RouterNotifier>((ref) {
  final notifier = _RouterNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Reports page pushes/pops on the root navigator to [RouteAware] widgets
/// (typed to [PageRoute], so dialogs and popups send no events), and tracks
/// the whole route stack so a widget can ask whether a page covers its route
/// right now. Events alone miss a page removed under a dialog (didRemove
/// sends no didPopNext).
class PageRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  final List<Route<dynamic>> _stack = [];

  /// True if a [PageRoute] sits above [route]; pageless routes do not count.
  bool isCoveredByPage(Route<dynamic> route) {
    final i = _stack.indexOf(route);
    if (i < 0) return !route.isCurrent;
    return _stack.skip(i + 1).any((r) => r is PageRoute);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    super.didPop(route, previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    super.didRemove(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (newRoute != null) {
      if (i < 0) {
        _stack.add(newRoute);
      } else {
        _stack[i] = newRoute;
      }
    } else if (i >= 0) {
      _stack.removeAt(i);
    }
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

final pageRouteObserverProvider =
    Provider<PageRouteObserver>((ref) => PageRouteObserver());

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(_routerNotifierProvider);
  return GoRouter(
    initialLocation: '/chat',
    observers: [ref.watch(pageRouteObserverProvider)],
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/social-callback',
        builder: (context, state) =>
            SocialCallbackPage(code: state.uri.queryParameters['code']),
      ),
      GoRoute(
        path: '/chat',
        builder: (context, state) => const ChatPage(),
        routes: [
          GoRoute(
            path: ':roomId',
            builder: (context, state) {
              final roomId = state.pathParameters['roomId'];
              final messageId = state.uri.queryParameters['messageId'];
              return roomId != null
                  ? ChatPage(roomId: roomId, scrollToMessageId: messageId)
                  : const ChatPage();
            },
          ),
        ],
      ),
      GoRoute(
        path: '/world',
        // 개발 위키던전 화면은 모두 밀리터리 테마를 쓴다.
        builder: (context, state) => const WorldTheme(child: WorldPage()),
        routes: [
          GoRoute(
            path: 'admin',
            builder: (context, state) =>
                const WorldTheme(child: QuestionReviewPage()),
          ),
          GoRoute(
            path: 'dungeon/:id',
            builder: (context, state) => WorldTheme(
                child:
                    DungeonPage(dungeonId: state.pathParameters['id'] ?? '')),
          ),
          GoRoute(
            path: 'collection',
            builder: (context, state) =>
                const WorldTheme(child: CollectionPage()),
          ),
          GoRoute(
            path: 'review/:topicId',
            builder: (context, state) => WorldTheme(
                child: ReviewPage(
                    topicId:
                        int.tryParse(state.pathParameters['topicId'] ?? '') ??
                            -1)),
          ),
        ],
      ),
      GoRoute(
        path: '/ledger',
        builder: (context, state) => const LedgerPage(),
        routes: [
          GoRoute(
            path: 'settings',
            builder: (context, state) => const LedgerSettingsPage(),
          ),
          GoRoute(
            path: 'item/:id',
            builder: (context, state) => ItemEntriesPage(
                itemId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1),
          ),
        ],
      ),
      GoRoute(
        path: '/photobooth',
        builder: (context, state) => const PhotoboothPage(),
      ),
      GoRoute(
        path: '/scheduled',
        builder: (context, state) => const ScheduledMessagesScreen(),
      ),
      GoRoute(
        path: '/mentions',
        builder: (context, state) => const MentionsScreen(),
      ),
      GoRoute(
        path: '/invite/:token',
        builder: (context, state) {
          final token = state.pathParameters['token'] ?? '';
          return InviteJoinScreen(token: token);
        },
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(child: Text('Page not found: ${state.error}')),
    ),
  );
});

/// `MaterialApp.router`의 builder에 쓴다. 저장소 hydration이 끝나기 전에는
/// [child](Router/Navigator)를 만들지 않고 스플래시만 그린다. 그래야 딥링크된
/// 페이지가 로그인 여부를 모르는 채로 생성되어 API를 부르거나 로그인으로
/// 튕기지 않는다.
class AuthHydrationGate extends ConsumerWidget {
  const AuthHydrationGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hydrated = ref.watch(authProvider.select((s) => s.isHydrated));
    if (!hydrated) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return child;
  }
}
