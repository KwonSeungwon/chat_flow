/// 앱 안 브라우저(인스타그램·페이스북·카카오톡 등) 감지와 외부 브라우저로 여는 주소 만들기.
///
/// Google은 임베디드 웹뷰에서 OAuth를 막는다(403 disallowed_useragent).
/// 그래서 로그인 화면이 인앱 여부를 알아야 한다. 전부 순수 함수라 UA 문자열만으로 테스트한다.
library;

enum InAppKind { instagram, facebook, kakaotalk, naver, line, genericWebView, none }

enum UaPlatform { ios, android, other }

class InAppBrowser {
  final InAppKind kind;
  final UaPlatform platform;
  const InAppBrowser(this.kind, this.platform);

  static const notInApp = InAppBrowser(InAppKind.none, UaPlatform.other);

  bool get isInApp => kind != InAppKind.none;
}

InAppBrowser detectInAppBrowser(String ua) {
  final platform = RegExp(r'iPhone|iPad|iPod').hasMatch(ua)
      ? UaPlatform.ios
      : ua.contains('Android')
          ? UaPlatform.android
          : UaPlatform.other;
  // 카카오톡과 네이버를 먼저 본다. 둘 다 안드로이드에서 `; wv)`를 함께 달고 온다.
  final kind = ua.contains('KAKAOTALK')
      ? InAppKind.kakaotalk
      : ua.contains('NAVER(inapp')
          ? InAppKind.naver
          : ua.contains('Instagram')
              ? InAppKind.instagram
              : RegExp(r'FBAN/|FBAV/|FB_IAB/').hasMatch(ua)
                  ? InAppKind.facebook
                  : ua.contains('Line/')
                      ? InAppKind.line
                      : ua.contains('DaumApps') ||
                              ua.contains('everytimeApp') ||
                              (platform == UaPlatform.android && ua.contains('; wv)'))
                          ? InAppKind.genericWebView
                          : InAppKind.none;
  return InAppBrowser(kind, platform);
}

bool _isTracking(String key) =>
    key.startsWith('utm_') ||
    const {'fbclid', 'gclid', 'igshid', 'igsh', 'msclkid', 'ttclid'}.contains(key);

Map<String, List<String>> _withoutTracking(Uri u) =>
    {for (final e in u.queryParametersAll.entries) if (!_isTracking(e.key)) e.key: e.value};

/// 광고 클릭 ID와 utm 파라미터를 뺀다. 해시 라우팅(`#/login?...`)의 쿼리도 같이 정리한다.
Uri stripTrackingParams(Uri url) {
  final query = _withoutTracking(url);
  String? fragment = url.hasFragment ? url.fragment : null;
  if (fragment != null && fragment.contains('?')) {
    final f = Uri.parse(fragment);
    final fq = _withoutTracking(f);
    fragment = Uri(path: f.path, queryParameters: fq.isEmpty ? null : fq).toString();
  }
  return Uri(
    scheme: url.scheme,
    userInfo: url.userInfo.isEmpty ? null : url.userInfo,
    host: url.host,
    port: url.hasPort ? url.port : null,
    path: url.path,
    queryParameters: query.isEmpty ? null : query,
    fragment: fragment,
  );
}

/// [current]를 앱 밖 브라우저로 여는 주소. 카카오톡은 자체 스킴, 안드로이드는 크롬 intent,
/// iOS는 x-safari-https(iOS 17+)를 쓴다. iOS 16 이하는 안 열리므로 화면에서 링크 복사를 함께 준다.
String externalOpenUrl(InAppBrowser browser, Uri current) {
  final cleanUri = stripTrackingParams(current);
  final clean = cleanUri.toString();
  if (browser.kind == InAppKind.kakaotalk) {
    return 'kakaotalk://web/openExternal?url=${Uri.encodeComponent(clean)}';
  }
  // LINE은 이 쿼리가 붙은 주소를 기본 브라우저로 넘긴다(iOS·안드로이드 공통).
  if (browser.kind == InAppKind.line) {
    return cleanUri.replace(queryParameters: {
      ...cleanUri.queryParametersAll,
      'openExternalBrowser': '1',
    }).toString();
  }
  return browserOpenUrl(browser.platform, cleanUri) ?? 'x-safari-https://${_hostAndRest(clean)}';
}

String _hostAndRest(String url) => url.substring(url.indexOf('://') + 3);

/// 앱 종류와 상관없이 기기 기본 브라우저로 여는 주소. iOS는 Safari(x-safari-https, iOS 17+),
/// 안드로이드는 크롬 intent(크롬이 없으면 fallback 주소로 돌아온다). 그 밖은 방법이 없어 null.
String? browserOpenUrl(UaPlatform platform, Uri current) {
  final clean = stripTrackingParams(current).toString();
  final rest = _hostAndRest(clean);
  return switch (platform) {
    UaPlatform.android => 'intent://$rest#Intent;scheme=https;package=com.android.chrome;'
        'S.browser_fallback_url=${Uri.encodeComponent(clean)};end',
    UaPlatform.ios => 'x-safari-https://$rest',
    UaPlatform.other => null,
  };
}

/// 첫 로드에 사용자 조작 없이 보낼 주소. 카카오톡·LINE은 자체 방식, 안드로이드 인앱은 크롬 intent.
/// iOS 인스타그램·페이스북·네이버 등은 자동으로 밖으로 보낼 방법이 없어 null(전체 화면 안내로 간다).
String? autoRedirectUrl(InAppBrowser browser, Uri current) {
  if (!browser.isInApp) return null;
  if (browser.kind == InAppKind.kakaotalk ||
      browser.kind == InAppKind.line ||
      browser.platform == UaPlatform.android) {
    return externalOpenUrl(browser, current);
  }
  return null;
}
