import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gossiplog/core/network/dio_client.dart';
import 'package:gossiplog/features/auth/browser_env_provider.dart';
import 'package:gossiplog/features/auth/login_page.dart';

const _instagramIos =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Instagram 335.0.3.20.98 (iPhone15,2; iOS 17_5; ko_KR; ko; scale=3.00; 1179x2556; 612845678)';
const _instagramAndroid =
    'Mozilla/5.0 (Linux; Android 14; SM-S918N Build/UP1A.231005.007; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/125.0.6422.165 Mobile Safari/537.36 Instagram 335.0.0.39.93 Android';
const _safariIos =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1';

/// /api/auth/register에 400과 서버 안내 문구를 돌려준다. 다른 요청은 기록만 한다.
class _Register400Adapter implements HttpClientAdapter {
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    if (options.path == '/api/auth/register') {
      return ResponseBody.fromString(
          '{"error":"아이디는 2~20자의 한글, 영문, 숫자, _ . - 만 사용할 수 있습니다."}', 400,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    }
    return ResponseBody.fromString('{}', 404,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late List<String> navigated;
  late _Register400Adapter adapter;
  String? copied;

  setUp(() {
    dotenv.testLoad(fileInput: '');
    FlutterSecureStorage.setMockInitialValues({});
    navigated = [];
    copied = null;
    adapter = _Register400Adapter();
  });

  Future<void> pump(WidgetTester tester,
      {required bool isWeb, String ua = '', Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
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

    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const LoginPage()),
    ]);
    addTearDown(router.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        dioClientProvider.overrideWithValue(DioClient()..dio.httpClientAdapter = adapter),
        browserEnvProvider.overrideWithValue(BrowserEnv(
          isWeb: isWeb,
          userAgent: ua,
          currentUrl: () => Uri.parse('https://app.gossiplog.com/?fbclid=IwAR0abc#/login'),
          navigate: navigated.add,
        )),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('인앱 브라우저(Instagram iOS)', () {
    testWidgets('로그인 화면엔 배너가 없다(전체 화면 안내가 앱 진입에서 맡는다)', (tester) async {
      await pump(tester, isWeb: true, ua: _instagramIos);
      expect(find.byKey(const Key('inapp-banner')), findsNothing);
      await tester.tap(find.text('회원가입').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inapp-banner')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('시트의 외부 브라우저로 열기는 추적 파라미터를 뺀 x-safari-https 주소로 이동한다',
        (tester) async {
      await pump(tester, isWeb: true, ua: _instagramIos);
      await tapVisible(tester, find.text('Google 계정으로 계속하기'));
      await tapVisible(
          tester,
          find.descendant(
              of: find.byKey(const Key('inapp-sheet')),
              matching: find.text('외부 브라우저로 열기')));
      expect(navigated, ['x-safari-https://app.gossiplog.com/#/login']);
    });

    testWidgets('시트의 링크 복사는 추적 파라미터를 뺀 https 주소를 복사하고 시트를 닫는다',
        (tester) async {
      await pump(tester, isWeb: true, ua: _instagramIos);
      await tapVisible(tester, find.text('Google 계정으로 계속하기'));
      await tapVisible(
          tester,
          find.descendant(
              of: find.byKey(const Key('inapp-sheet')), matching: find.text('링크 복사')));
      expect(copied, 'https://app.gossiplog.com/#/login');
      expect(find.byKey(const Key('inapp-sheet')), findsNothing);
      expect(find.text('링크를 복사했어요'), findsOneWidget);
    });

    testWidgets('구글 버튼은 OAuth를 시작하지 않고 안내 시트를 띄운다', (tester) async {
      await pump(tester, isWeb: true, ua: _instagramIos);
      await tapVisible(tester, find.text('Google 계정으로 계속하기'));

      expect(navigated, isEmpty);
      final sheet = find.byKey(const Key('inapp-sheet'));
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('외부 브라우저로 열기')),
          findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('링크 복사')), findsOneWidget);
    });

    testWidgets('카카오·네이버 버튼은 그대로 OAuth를 시작한다', (tester) async {
      await pump(tester, isWeb: true, ua: _instagramIos);
      await tapVisible(tester, find.text('카카오로 시작하기'));
      await tapVisible(tester, find.text('네이버로 시작하기'));
      expect(navigated, ['/oauth2/authorization/kakao', '/oauth2/authorization/naver']);
    });
  });

  testWidgets('안드로이드 인앱 시트의 외부 열기는 크롬 intent로 이동한다', (tester) async {
    await pump(tester, isWeb: true, ua: _instagramAndroid);
    await tapVisible(tester, find.text('Google 계정으로 계속하기'));
    await tapVisible(
        tester,
        find.descendant(
            of: find.byKey(const Key('inapp-sheet')), matching: find.text('외부 브라우저로 열기')));
    expect(navigated.single, startsWith('intent://app.gossiplog.com/#/login#Intent;'));
  });

  group('일반 브라우저', () {
    testWidgets('배너가 없고 구글 버튼은 바로 OAuth를 시작한다', (tester) async {
      await pump(tester, isWeb: true, ua: _safariIos);
      expect(find.byKey(const Key('inapp-banner')), findsNothing);
      await tapVisible(tester, find.text('Google 계정으로 계속하기'));
      expect(navigated, ['/oauth2/authorization/google']);
      expect(find.byKey(const Key('inapp-sheet')), findsNothing);
    });

    testWidgets('웹이 아니면 배너도 소셜 버튼도 없다', (tester) async {
      await pump(tester, isWeb: false, ua: _instagramIos);
      expect(find.byKey(const Key('inapp-banner')), findsNothing);
      expect(find.text('Google 계정으로 계속하기'), findsNothing);
    });
  });

  group('아이디 가입 안내', () {
    Future<void> openRegister(WidgetTester tester) async {
      await pump(tester, isWeb: true, ua: _safariIos, size: const Size(390, 1400));
      await tester.tap(find.text('회원가입').first);
      await tester.pumpAndSettle();
    }

    Future<void> fillAndSubmit(WidgetTester tester, String username) async {
      await tester.enterText(find.widgetWithText(TextFormField, '아이디'), username);
      await tester.enterText(find.widgetWithText(TextFormField, '비밀번호'), 'Passw0rd!');
      await tester.enterText(find.widgetWithText(TextFormField, '비밀번호 확인'), 'Passw0rd!');
      await tapVisible(tester, find.widgetWithText(FilledButton, '회원가입'));
    }

    testWidgets('회원가입 탭에 아이디 규칙 힌트가 늘 보이고 로그인 탭엔 없다', (tester) async {
      await openRegister(tester);
      expect(find.text('2~20자 한글·영문·숫자·_ . -'), findsOneWidget);

      await fillAndSubmit(tester, 'a');
      expect(find.text('2~20자 한글·영문·숫자·_ . -'), findsOneWidget,
          reason: '오류가 나도 힌트는 남는다');

      await tester.tap(find.text('로그인'));
      await tester.pumpAndSettle();
      expect(find.text('2~20자 한글·영문·숫자·_ . -'), findsNothing);
    });

    testWidgets('아이디에 공백이 있으면 제출 전에 막고 안내한다', (tester) async {
      await openRegister(tester);
      await fillAndSubmit(tester, '홍 길동');
      expect(find.text('아이디에는 띄어쓰기를 쓸 수 없어요'), findsOneWidget);
      expect(adapter.paths, isNot(contains('/api/auth/register')));
    });

    testWidgets('서버 400 안내 문구가 화면에 그대로 보인다', (tester) async {
      await openRegister(tester);
      await fillAndSubmit(tester, 'okname');
      expect(adapter.paths, contains('/api/auth/register'));
      expect(find.text('아이디는 2~20자의 한글, 영문, 숫자, _ . - 만 사용할 수 있습니다.'),
          findsOneWidget);
    });
  });
}
