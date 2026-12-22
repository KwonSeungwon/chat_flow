import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/browser_redirect.dart';
import '../../core/utils/inapp_browser.dart';
import '../../core/utils/user_agent.dart';

/// 로그인 화면이 쓰는 브라우저 정보와 페이지 이동. 테스트는 이 provider를 덮어
/// 웹·UA·현재 주소를 주입하고 이동 요청을 기록한다.
class BrowserEnv {
  final bool isWeb;
  final String userAgent;
  final Uri Function() currentUrl;
  final void Function(String url) navigate;

  const BrowserEnv({
    required this.isWeb,
    required this.userAgent,
    required this.currentUrl,
    required this.navigate,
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
