import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/browser_redirect.dart';
import '../../core/utils/inapp_browser.dart';
import '../../core/utils/session_store.dart';
import '../../core/utils/user_agent.dart';

/// 인앱 안내와 로그인 화면이 쓰는 브라우저 정보, 페이지 이동, sessionStorage. 테스트는 이 provider를
/// 덮어 웹·UA·현재 주소·저장소를 주입하고 이동 요청을 기록한다.
class BrowserEnv {
  final bool isWeb;
  final String userAgent;
  final Uri Function() currentUrl;
  final void Function(String url) navigate;

  /// sessionStorage 읽기·쓰기. 저장소가 막히면 예외를 던질 수 있다.
  final String? Function(String key) readSession;
  final void Function(String key, String value) writeSession;

  const BrowserEnv({
    required this.isWeb,
    required this.userAgent,
    required this.currentUrl,
    required this.navigate,
    this.readSession = readSessionValue,
    this.writeSession = writeSessionValue,
  });

  InAppBrowser get inApp =>
      isWeb ? detectInAppBrowser(userAgent) : InAppBrowser.notInApp;
}

final browserEnvProvider = Provider<BrowserEnv>((ref) => BrowserEnv(
      isWeb: kIsWeb,
      userAgent: currentUserAgent(),
      currentUrl: () => Uri.base,
      navigate: redirectBrowser,
    ));
