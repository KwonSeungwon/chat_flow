import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/auth/browser_env_provider.dart';
import 'package:gossiplog/features/auth/inapp_gate.dart';

const _iosBase =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148';
const _wvBase =
    'Mozilla/5.0 (Linux; Android 14; SM-S918N Build/UP1A.231005.007; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/125.0.6422.165 Mobile Safari/537.36';
const _instagramIos = '$_iosBase Instagram 335.0.3.20.98 (iPhone15,2; iOS 17_5; ko_KR)';
const _instagramAndroid = '$_wvBase Instagram 335.0.0.39.93 Android';
const _kakaoIos = '$_iosBase KAKAOTALK 10.8.5';
const _safariIos = '$_iosBase Version/17.5 Mobile/15E148 Safari/604.1';
const _chromeAndroid =
    'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Mobile Safari/537.36';

const _guide = Key('inapp-guide');
final _current = Uri.parse('https://app.gossiplog.com/?fbclid=IwAR0abc&utm_source=ig#/world');

void main() {
  late List<String> navigated;
  late Map<String, String> session;
  String? copied;

  setUp(() {
    navigated = [];
    session = {};
    copied = null;
  });

  Future<void> pump(WidgetTester tester,
      {required String ua,
      bool isWeb = true,
      String? Function(String)? read,
      void Function(String, String)? write,
      Uri? url,
      bool asBuilder = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(ProviderScope(
      // 재진입 테스트가 새 트리를 띄우도록 매번 새 키를 준다.
      key: UniqueKey(),
      overrides: [
        browserEnvProvider.overrideWithValue(BrowserEnv(
          isWeb: isWeb,
          userAgent: ua,
          currentUrl: () => url ?? _current,
          navigate: navigated.add,
          readSession: read ?? (k) => session[k],
          writeSession: write ?? (k, v) => session[k] = v,
        )),
      ],
      child: asBuilder
          // main.dart와 같은 배치: Navigator 위(builder)에 게이트를 둔다.
          ? MaterialApp(
              home: const Scaffold(body: Text('앱 화면')),
              builder: (_, child) => InAppBrowserGate(child: child!),
            )
          : const MaterialApp(
              home: InAppBrowserGate(child: Scaffold(body: Text('앱 화면'))),
            ),
    ));
    await tester.pump();
  }

  group('Android 인앱', () {
    testWidgets('첫 로드에 추적 파라미터를 뺀 크롬 intent로 한 번만 이동한다', (tester) async {
      await pump(tester, ua: _instagramAndroid);
      expect(navigated, hasLength(1));
      expect(navigated.single, startsWith('intent://app.gossiplog.com/#/world#Intent;'));
      expect(navigated.single, isNot(contains('fbclid')));
      expect(navigated.single, isNot(contains('utm_source')));
      expect(find.byKey(_guide), findsNothing, reason: '이동하는 동안에는 안내를 띄우지 않는다');

      await tester.pump(const Duration(seconds: 3));
      expect(navigated, hasLength(1));
    });

    testWidgets('이동 뒤에도 페이지가 그대로면 전체 화면 안내를 띄운다', (tester) async {
      await pump(tester, ua: _instagramAndroid);
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.byKey(_guide), findsOneWidget);
      expect(find.text('Chrome으로 열기'), findsOneWidget);
      expect(find.textContaining('다른 브라우저로 열기'), findsWidgets);
    });

    testWidgets('같은 세션에서 다시 열면 이동하지 않고 안내만 띄운다', (tester) async {
      await pump(tester, ua: _instagramAndroid);
      expect(navigated, hasLength(1));

      await pump(tester, ua: _instagramAndroid);
      await tester.pumpAndSettle();
      expect(navigated, hasLength(1));
      expect(find.byKey(_guide), findsOneWidget);
    });

    testWidgets('Chrome으로 열기 버튼은 intent로 이동한다', (tester) async {
      await pump(tester, ua: _instagramAndroid);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chrome으로 열기'));
      expect(navigated, hasLength(2));
      expect(navigated.last, startsWith('intent://app.gossiplog.com/#/world#Intent;'));
    });
  });

  testWidgets('카카오톡은 openExternal 스킴으로 이동한다', (tester) async {
    await pump(tester, ua: _kakaoIos);
    expect(navigated, [
      'kakaotalk://web/openExternal?url=${Uri.encodeComponent('https://app.gossiplog.com/#/world')}'
    ]);
  });

  group('iOS 인스타그램', () {
    testWidgets('이동하지 않고 바로 전체 화면 안내를 띄운다', (tester) async {
      await pump(tester, ua: _instagramIos);
      await tester.pumpAndSettle();
      expect(navigated, isEmpty);
      expect(find.byKey(_guide), findsOneWidget);
      expect(find.text('외부 브라우저에서 열어 주세요'), findsOneWidget);
      expect(find.text('Safari로 열기'), findsOneWidget);
      expect(find.text('링크 복사'), findsOneWidget);
      expect(find.textContaining('외부 브라우저로 열기'), findsWidgets);
    });

    testWidgets('Safari로 열기는 x-safari-https로 이동한다', (tester) async {
      await pump(tester, ua: _instagramIos);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Safari로 열기'));
      expect(navigated, ['x-safari-https://app.gossiplog.com/#/world']);
    });

    testWidgets('링크 복사는 추적 파라미터를 뺀 주소를 복사하고 알려 준다', (tester) async {
      await pump(tester, ua: _instagramIos);
      await tester.pumpAndSettle();
      await tester.tap(find.text('링크 복사'));
      await tester.pumpAndSettle();
      expect(copied, 'https://app.gossiplog.com/#/world');
      expect(find.text('복사했어요'), findsOneWidget);
    });

    testWidgets('그냥 여기서 계속을 누르면 안내가 닫히고 세션 안에서는 다시 안 뜬다', (tester) async {
      await pump(tester, ua: _instagramIos);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('그냥 여기서 계속'));
      await tester.tap(find.text('그냥 여기서 계속'));
      await tester.pumpAndSettle();
      expect(find.byKey(_guide), findsNothing);
      expect(find.text('앱 화면'), findsOneWidget);

      await pump(tester, ua: _instagramIos);
      await tester.pumpAndSettle();
      expect(find.byKey(_guide), findsNothing);
    });
  });

  group('일반 브라우저', () {
    for (final (name, ua) in [('Safari iOS', _safariIos), ('Chrome Android', _chromeAndroid)]) {
      testWidgets('$name: 안내도 이동도 없다', (tester) async {
        await pump(tester, ua: ua);
        await tester.pump(const Duration(seconds: 3));
        expect(navigated, isEmpty);
        expect(find.byKey(_guide), findsNothing);
        expect(find.text('앱 화면'), findsOneWidget);
      });
    }

    testWidgets('웹이 아니면(APK) 인앱 UA여도 아무것도 하지 않는다', (tester) async {
      await pump(tester, ua: _instagramAndroid, isWeb: false);
      await tester.pump(const Duration(seconds: 3));
      expect(navigated, isEmpty);
      expect(find.byKey(_guide), findsNothing);
    });
  });

  group('sessionStorage를 못 쓸 때', () {
    testWidgets('읽기가 실패하면 자동 이동하지 않고 안내만 띄운다', (tester) async {
      await pump(tester,
          ua: _instagramAndroid,
          read: (_) => throw StateError('blocked'),
          write: (_, __) => throw StateError('blocked'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(navigated, isEmpty, reason: '기록을 못 남기면 무한 이동을 막으려고 보내지 않는다');
      expect(find.byKey(_guide), findsOneWidget);

      await tester.ensureVisible(find.text('그냥 여기서 계속'));
      await tester.tap(find.text('그냥 여기서 계속'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(_guide), findsNothing);
    });

    testWidgets('쓰기만 실패해도 자동 이동하지 않는다', (tester) async {
      await pump(tester, ua: _instagramAndroid, write: (_, __) => throw StateError('quota'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(navigated, isEmpty);
      expect(find.byKey(_guide), findsOneWidget);
    });
  });

  testWidgets('iOS 페이스북 안내 문구에 "메뉴"가 한 번만 나온다', (tester) async {
    await pump(tester, ua: '$_iosBase [FBAN/FBIOS;FBAV/468.0.0.50.106;]');
    await tester.pumpAndSettle();
    expect(find.text('① 화면의 ⋯ 메뉴를 누르고\n② "외부 브라우저로 열기"를 고르세요.'), findsOneWidget);
  });

  testWidgets('main.dart처럼 builder에 둬도 안내가 뜨고 계속하면 앱이 보인다', (tester) async {
    await pump(tester, ua: _instagramIos, asBuilder: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(_guide), findsOneWidget);
    await tester.tap(find.text('링크 복사'));
    await tester.ensureVisible(find.text('그냥 여기서 계속'));
    await tester.tap(find.text('그냥 여기서 계속'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(_guide), findsNothing);
    expect(find.text('앱 화면'), findsOneWidget);
  });

  testWidgets('안내가 떠 있으면 가려진 앱 화면은 스크린리더에 안 잡힌다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, ua: _instagramIos);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('앱 화면'), findsNothing);
    handle.dispose();
  });

  testWidgets('소셜 로그인 콜백(일회용 code 교환 중)에서는 이동도 안내도 없다', (tester) async {
    await pump(tester,
        ua: _instagramAndroid,
        url: Uri.parse('https://app.gossiplog.com/#/social-callback?code=abc'));
    await tester.pump(const Duration(seconds: 3));
    expect(navigated, isEmpty);
    expect(find.byKey(_guide), findsNothing);
  });
}
