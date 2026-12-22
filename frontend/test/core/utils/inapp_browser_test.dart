import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/core/utils/inapp_browser.dart';

const _iosBase =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148';
const _wvBase =
    'Mozilla/5.0 (Linux; Android 14; SM-S918N Build/UP1A.231005.007; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/125.0.6422.165 Mobile Safari/537.36';

void main() {
  group('detectInAppBrowser', () {
    final cases = <(String, String, InAppKind, UaPlatform)>[
      ('Instagram iOS',
          '$_iosBase Instagram 335.0.3.20.98 (iPhone15,2; iOS 17_5; ko_KR; ko; scale=3.00; 1179x2556; 612845678)',
          InAppKind.instagram, UaPlatform.ios),
      ('Instagram Android',
          '$_wvBase Instagram 335.0.0.39.93 Android (34/14; 480dpi; 1080x2115; samsung; SM-S918N; dm3q; qcom; ko_KR; 615273920)',
          InAppKind.instagram, UaPlatform.android),
      ('Facebook iOS',
          '$_iosBase [FBAN/FBIOS;FBAV/468.0.0.50.106;FBBV/617172371;FBDV/iPhone15,2;FBMD/iPhone;FBSN/iOS;FBSV/17.5;FBSS/3;FBID/phone;FBLC/ko_KR;FBOP/5]',
          InAppKind.facebook, UaPlatform.ios),
      ('Facebook Android', '$_wvBase [FB_IAB/FB4A;FBAV/468.0.0.55.105;]',
          InAppKind.facebook, UaPlatform.android),
      ('KakaoTalk iOS', '$_iosBase KAKAOTALK 10.8.5', InAppKind.kakaotalk, UaPlatform.ios),
      ('KakaoTalk Android', '$_wvBase;KAKAOTALK 2410850', InAppKind.kakaotalk,
          UaPlatform.android),
      ('Naver iOS', '$_iosBase NAVER(inapp; search; 2000; 12.6.3; 15PRO)', InAppKind.naver,
          UaPlatform.ios),
      ('Naver Android', '$_wvBase NAVER(inapp; search; 1300; 12.6.1)', InAppKind.naver,
          UaPlatform.android),
      ('Line iOS', '$_iosBase Safari Line/14.9.0', InAppKind.line, UaPlatform.ios),
      ('Line Android', '$_wvBase Line/14.9.0/IAB', InAppKind.line, UaPlatform.android),
      ('Daum iOS', '$_iosBase DaumApps/7.12.0 DaumDevice/mobile', InAppKind.genericWebView,
          UaPlatform.ios),
      ('Everytime Android', '$_wvBase everytimeApp', InAppKind.genericWebView,
          UaPlatform.android),
      ('Android WebView (unknown app)', _wvBase, InAppKind.genericWebView, UaPlatform.android),
      ('Safari iOS', '$_iosBase Version/17.5 Mobile/15E148 Safari/604.1', InAppKind.none,
          UaPlatform.ios),
      ('Chrome iOS', '$_iosBase CriOS/125.0.6422.80 Mobile/15E148 Safari/604.1',
          InAppKind.none, UaPlatform.ios),
      ('Chrome Android',
          'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Mobile Safari/537.36',
          InAppKind.none, UaPlatform.android),
      ('Samsung Internet',
          'Mozilla/5.0 (Linux; Android 14; SAMSUNG SM-S918N) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/25.0 Chrome/121.0.0.0 Mobile Safari/537.36',
          InAppKind.none, UaPlatform.android),
      ('Desktop Chrome',
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36',
          InAppKind.none, UaPlatform.other),
      ('empty', '', InAppKind.none, UaPlatform.other),
    ];
    for (final (name, ua, kind, platform) in cases) {
      test('$name → $kind / $platform', () {
        final b = detectInAppBrowser(ua);
        expect(b.kind, kind);
        expect(b.platform, platform);
        expect(b.isInApp, kind != InAppKind.none);
      });
    }
  });

  group('stripTrackingParams', () {
    test('fbclid·utm·gclid·igshid를 빼고 나머지와 해시 경로는 둔다', () {
      final u = Uri.parse(
          'https://app.gossiplog.com/?fbclid=IwZXh0bgNhZW0&utm_source=ig&utm_campaign=x&gclid=1&igshid=abc&ref=friend#/login?redirect=%2Fchat');
      expect(stripTrackingParams(u).toString(),
          'https://app.gossiplog.com/?ref=friend#/login?redirect=%2Fchat');
    });

    test('추적 파라미터만 있으면 물음표까지 없앤다', () {
      expect(
          stripTrackingParams(Uri.parse('https://app.gossiplog.com/?fbclid=x#/login'))
              .toString(),
          'https://app.gossiplog.com/#/login');
    });

    test('해시 경로 안의 추적 파라미터도 뺀다', () {
      expect(
          stripTrackingParams(
                  Uri.parse('https://app.gossiplog.com/#/login?fbclid=x&redirect=%2Fworld'))
              .toString(),
          'https://app.gossiplog.com/#/login?redirect=%2Fworld');
    });
  });

  group('externalOpenUrl', () {
    final current = Uri.parse('https://app.gossiplog.com/?fbclid=abc#/login');
    final clean = Uri.encodeComponent('https://app.gossiplog.com/#/login');

    test('카카오톡은 openExternal 스킴에 정리한 주소를 인코딩해 넣는다', () {
      final b = detectInAppBrowser('$_iosBase KAKAOTALK 10.8.5');
      expect(externalOpenUrl(b, current), 'kakaotalk://web/openExternal?url=$clean');
    });

    test('안드로이드 카카오톡도 openExternal 스킴을 쓴다', () {
      final b = detectInAppBrowser('$_wvBase;KAKAOTALK 2410850');
      expect(externalOpenUrl(b, current), 'kakaotalk://web/openExternal?url=$clean');
    });

    test('LINE은 openExternalBrowser=1을 붙인 주소로 연다(iOS·안드로이드 공통)', () {
      for (final ua in ['$_iosBase Safari Line/14.9.0', '$_wvBase Line/14.9.0/IAB']) {
        expect(externalOpenUrl(detectInAppBrowser(ua), current),
            'https://app.gossiplog.com/?openExternalBrowser=1#/login');
      }
    });

    test('안드로이드 인앱은 크롬 intent로 열고 실패하면 같은 주소로 돌아온다', () {
      final b = detectInAppBrowser('$_wvBase Instagram 335.0.0.39.93 Android');
      expect(
          externalOpenUrl(b, current),
          'intent://app.gossiplog.com/#/login'
          '#Intent;scheme=https;package=com.android.chrome;'
          'S.browser_fallback_url=$clean;end');
    });

    test('iOS 인앱은 x-safari-https로 Safari를 연다', () {
      final b = detectInAppBrowser('$_iosBase Instagram 335.0.3.20.98 (iPhone15,2; iOS 17_5)');
      expect(externalOpenUrl(b, current), 'x-safari-https://app.gossiplog.com/#/login');
    });
  });

  group('autoRedirectUrl', () {
    final current = Uri.parse('https://app.gossiplog.com/?fbclid=abc&utm_source=ig#/login');
    final clean = Uri.encodeComponent('https://app.gossiplog.com/#/login');

    test('안드로이드 인앱은 추적 파라미터를 뺀 크롬 intent로 보낸다', () {
      for (final ua in [
        '$_wvBase Instagram 335.0.0.39.93 Android',
        '$_wvBase [FB_IAB/FB4A;FBAV/468.0.0.55.105;]',
        '$_wvBase NAVER(inapp; search; 1300; 12.6.1)',
        _wvBase,
      ]) {
        expect(
            autoRedirectUrl(detectInAppBrowser(ua), current),
            'intent://app.gossiplog.com/#/login'
            '#Intent;scheme=https;package=com.android.chrome;'
            'S.browser_fallback_url=$clean;end',
            reason: ua);
      }
    });

    test('카카오톡은 iOS·안드로이드 모두 openExternal 스킴으로 보낸다', () {
      for (final ua in ['$_iosBase KAKAOTALK 10.8.5', '$_wvBase;KAKAOTALK 2410850']) {
        expect(autoRedirectUrl(detectInAppBrowser(ua), current),
            'kakaotalk://web/openExternal?url=$clean');
      }
    });

    test('LINE은 openExternalBrowser=1을 붙인다', () {
      expect(autoRedirectUrl(detectInAppBrowser('$_iosBase Safari Line/14.9.0'), current),
          'https://app.gossiplog.com/?openExternalBrowser=1#/login');
    });

    test('iOS 인스타그램·페이스북·네이버는 자동으로 보내지 않는다', () {
      for (final ua in [
        '$_iosBase Instagram 335.0.3.20.98 (iPhone15,2; iOS 17_5)',
        '$_iosBase [FBAN/FBIOS;FBAV/468.0.0.50.106;]',
        '$_iosBase NAVER(inapp; search; 2000; 12.6.3; 15PRO)',
      ]) {
        expect(autoRedirectUrl(detectInAppBrowser(ua), current), isNull, reason: ua);
      }
    });

    test('일반 브라우저는 보내지 않는다', () {
      expect(
          autoRedirectUrl(
              detectInAppBrowser('$_iosBase Version/17.5 Mobile/15E148 Safari/604.1'), current),
          isNull);
    });
  });

  group('browserOpenUrl', () {
    final current = Uri.parse('https://app.gossiplog.com/?igshid=x#/world');

    test('iOS는 x-safari-https, 안드로이드는 크롬 intent, 그 밖은 없음', () {
      expect(browserOpenUrl(UaPlatform.ios, current), 'x-safari-https://app.gossiplog.com/#/world');
      expect(browserOpenUrl(UaPlatform.android, current),
          startsWith('intent://app.gossiplog.com/#/world#Intent;scheme=https;'));
      expect(browserOpenUrl(UaPlatform.other, current), isNull);
    });
  });
}
