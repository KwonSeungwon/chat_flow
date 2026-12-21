import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/photobooth/booth_camera.dart';
import 'package:gossiplog/features/photobooth/photobooth_page.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
    'hKmMIQAAAABJRU5ErkJggg==');

class FakeCamera implements BoothCamera {
  FakeCamera({this.initError, this.failOn = const {}, this.mirrored = false});

  final Object? initError;
  final Set<int> failOn; // 몇 번째 takePicture 호출(1부터)을 실패시킬지
  final bool mirrored;
  bool initialized = false;
  bool disposed = false;
  int calls = 0;
  int disposeCount = 0;
  Completer<Uint8List>? hold;
  Completer<void>? initHold;

  @override
  bool get capturesMirrored => mirrored;

  @override
  Future<void> initialize() async {
    if (initHold != null) await initHold!.future;
    if (initError != null) throw initError!;
    initialized = true;
  }

  @override
  Widget buildPreview() =>
      const ColoredBox(key: Key('fake-preview'), color: Colors.teal);

  @override
  Future<Uint8List> takePicture() async {
    calls++;
    if (hold != null) return hold!.future;
    if (failOn.contains(calls)) throw StateError('shot failed');
    return Uint8List.fromList(_png);
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
    disposed = true;
  }
}

class _ComposeCall {
  final List<Uint8List> shots;
  final XmasFrame frame;
  final DateTime date;
  final bool mirror;
  _ComposeCall(this.shots, this.frame, this.date, this.mirror);
}

class _FakePicker extends FilePicker with MockPlatformInterfaceMixin {
  int pickCount = 4;
  bool? lastWithData;
  bool? lastWithReadStream;
  int clearCount = 0;

  /// i번째 파일 내용. 기본은 끝에 순번 바이트를 붙인 유효한 PNG(PNG는 IEND 뒤를 무시한다).
  List<int> Function(int i) content = (i) => [..._png, i];
  String? savedName;
  Uint8List? savedBytes;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    lastWithData = withData;
    lastWithReadStream = withReadStream;
    final files = [
      for (var i = 0; i < pickCount; i++)
        PlatformFile(
          name: 'p$i.png',
          size: content(i).length,
          bytes: withData ? Uint8List.fromList(content(i)) : null,
          readStream: withReadStream ? Stream.value(content(i)) : null,
        ),
    ];
    // file_picker 웹은 withData로 읽을 때 readSequential이 아니면 읽기가 끝난 순서로
    // 돌려준다(고른 순서와 다를 수 있다). withReadStream은 고른 순서 그대로 돌려준다.
    final outOfOrder = withData && !readSequential;
    return FilePickerResult(outOfOrder ? files.reversed.toList() : files);
  }

  @override
  Future<bool?> clearTemporaryFiles() async {
    clearCount++;
    return true;
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    savedName = fileName;
    savedBytes = bytes;
    return '/storage/$fileName';
  }
}

void main() {
  late List<FakeCamera> cameras;
  late List<_ComposeCall> composed;
  late _FakePicker picker;
  late FakeCamera Function() makeCamera;

  setUp(() {
    cameras = [];
    composed = [];
    picker = _FakePicker();
    FilePicker.platform = picker;
    makeCamera = FakeCamera.new;
  });

  Future<void> pump(WidgetTester tester,
      {Size size = const Size(390, 844), ThemeData? theme}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        boothCameraFactoryProvider.overrideWithValue(() {
          final c = makeCamera();
          cameras.add(c);
          return c;
        }),
        stripComposerProvider.overrideWithValue((shots, frame, date,
            {required bool mirror}) async {
          composed.add(_ComposeCall(List.of(shots), frame, date, mirror));
          return Uint8List.fromList(_png);
        }),
        photoboothNowProvider
            .overrideWithValue(() => DateTime(2026, 12, 25, 20, 5, 9)),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        home: const PhotoboothPage(),
      ),
    ));
    await tester.pump();
  }

  Future<void> startCapture(WidgetTester tester) async {
    await tester.tap(find.text('촬영 시작'));
    await tester.pump();
    await tester.pump();
  }

  final shutter = find.byKey(const Key('photobooth-shutter'));

  /// 카운트다운 3초 + 플래시 한 컷.
  Future<void> oneShot(WidgetTester tester) async {
    for (var i = 0; i < PhotoboothPage.countdownSeconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(); // takePicture 완료
    await tester.pump(const Duration(milliseconds: 300)); // 플래시 끝
  }

  testWidgets('프레임 3종이 보이고 고른 프레임으로 합성한다', (tester) async {
    await pump(tester);
    for (final f in XmasFrame.values) {
      expect(find.text(f.label), findsOneWidget);
    }
    await tester.tap(find.text('산타 레드'));
    await tester.pump();
    await startCapture(tester);
    expect(cameras.single.initialized, isTrue);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);

    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await oneShot(tester);
    }
    await tester.pump();
    expect(composed, hasLength(1));
    expect(composed.single.frame, XmasFrame.santaRed);
    expect(composed.single.shots, hasLength(4));
    expect(composed.single.date, DateTime(2026, 12, 25, 20, 5, 9));
    expect(find.text('저장'), findsOneWidget);
    expect(find.text('다시 찍기'), findsOneWidget);
    // 결과 화면에선 카메라를 끈다.
    expect(cameras.single.disposed, isTrue);
  });

  testWidgets('셔터 한 번에 3초 카운트다운을 네 번 이어서 찍는다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(cameras.single.calls, 1);
    // 찍는 순간 흰 플래시
    expect(find.byKey(const Key('photobooth-flash')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('photobooth-flash')), findsNothing);
    // 다음 컷 카운트다운이 셔터 없이 이어진다.
    expect(find.text('3'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await oneShot(tester);
    }
    expect(cameras.single.calls, 4);
  });

  testWidgets('웹처럼 찍힌 사진이 이미 거울이면 저장본을 다시 뒤집지 않는다', (tester) async {
    makeCamera = () => FakeCamera(mirrored: true);
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await oneShot(tester);
    }
    expect(composed.single.mirror, isFalse);
  });

  testWidgets('Android처럼 원본이 거울이 아니면 저장본을 뒤집는다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await oneShot(tester);
    }
    expect(composed.single.mirror, isTrue);
  });

  testWidgets('한 컷이 실패하면 빈 칸으로 합성하지 않고 그 컷을 다시 찍는다', (tester) async {
    makeCamera = () => FakeCamera(failOn: {2});
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    await oneShot(tester);
    await oneShot(tester); // 2번째 실패
    expect(find.text('2번째 컷을 못 찍었어요.'), findsOneWidget);
    expect(composed, isEmpty);
    // 실패한 뒤에는 카운트다운이 멈춘다.
    await tester.pump(const Duration(seconds: 5));
    expect(cameras.single.calls, 2);

    await tester.tap(find.text('이 컷 다시 찍기'));
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await oneShot(tester);
    }
    await tester.pump();
    expect(cameras.single.calls, 5);
    expect(composed.single.shots, hasLength(4));
    expect(find.text('저장'), findsOneWidget);
  });

  testWidgets('카운트다운 중에 화면을 떠나면 타이머와 카메라를 정리한다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpWidget(const SizedBox());
    expect(cameras.single.disposed, isTrue);
    // 남은 타이머가 있으면 테스트 프레임워크가 실패시킨다.
    await tester.pump(const Duration(seconds: 10));
    expect(cameras.single.calls, 0);
  });

  testWidgets('앱이 백그라운드로 가면 촬영을 멈추고 카메라를 끈 뒤, 돌아오면 다시 켠다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await oneShot(tester);
    expect(cameras.single.calls, 1);
    await tester.pump(const Duration(milliseconds: 1500));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(cameras.single.disposed, isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(cameras.single.calls, 1, reason: '백그라운드에서 찍지 않는다');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(cameras, hasLength(2));
    expect(cameras.last.initialized, isTrue);
    expect(find.text('1 / ${PhotoboothPage.shotCount}'), findsOneWidget,
        reason: '찍어 둔 컷은 남는다');
    await tester.tap(shutter);
    await oneShot(tester);
    expect(cameras.last.calls, 1, reason: '돌아온 뒤 셔터로 남은 컷을 이어 찍는다');
  });

  testWidgets('카메라를 켜는 도중에 떠나도 카메라를 정리한다', (tester) async {
    makeCamera = () => FakeCamera()..initHold = Completer<void>();
    await pump(tester);
    await startCapture(tester);
    await tester.pumpWidget(const SizedBox());
    cameras.single.initHold!.complete();
    await tester.pump();
    // 화면을 떠날 때 한 번, 늦게 끝난 초기화 뒤에 한 번 더 정리한다.
    expect(cameras.single.disposeCount, 2);
  });

  testWidgets('찍는 도중(takePicture 대기)에 떠나도 늦게 온 사진으로 상태를 건드리지 않는다',
      (tester) async {
    await pump(tester);
    await startCapture(tester);
    final cam = cameras.single..hold = Completer<Uint8List>();
    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(cam.calls, 1);
    await tester.pumpWidget(const SizedBox());
    expect(cam.disposed, isTrue);
    cam.hold!.complete(Uint8List.fromList(_png));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(composed, isEmpty);
  });

  testWidgets('카메라를 못 쓰면 안내 후 사진 4장 고르기로 같은 합성을 한다', (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);
    expect(find.text('카메라를 쓸 수 없어요'), findsOneWidget);
    expect(shutter, findsNothing);

    picker.pickCount = 3;
    await tester.tap(find.text('사진 4장 고르기'));
    await tester.pump();
    await tester.pump();
    expect(find.text('사진을 4장 골라 주세요. 지금 3장을 골랐어요.'), findsOneWidget);
    expect(composed, isEmpty);

    picker.pickCount = 4;
    await tester.tap(find.text('사진 4장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(composed.single.shots, hasLength(4));
    // 고른 순서대로 1~4번 칸에 들어간다.
    expect(composed.single.shots.map((b) => b.last), [0, 1, 2, 3]);
    expect(composed.single.mirror, isFalse); // 고른 사진은 원래 방향 그대로
    expect(find.text('저장'), findsOneWidget);
  });

  testWidgets('고른 파일은 메모리에 통째로 올리지 않고 스트림으로 읽은 뒤 임시 사본을 지운다',
      (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);
    await tester.tap(find.text('사진 4장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(picker.lastWithData, isFalse);
    expect(picker.lastWithReadStream, isTrue);
    expect(composed.single.shots, hasLength(4));
    expect(picker.clearCount, 1);
  });

  testWidgets('이미지가 아니거나 해상도가 거대한 파일은 디코드하지 않고 안내한다', (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);

    // 세 번째 파일이 HEIC
    picker.content = (i) => i == 2
        ? [0, 0, 0, 0x18, ...ascii.encode('ftypheic'), 0, 0, 0, 0]
        : [..._png, i];
    await tester.tap(find.text('사진 4장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('JPG·PNG·WebP·GIF 사진만 쓸 수 있어요.'), findsOneWidget);
    expect(composed, isEmpty);
    expect(picker.clearCount, 1);

    // 헤더만 20000x20000인 작은 PNG(디코드 폭탄)
    final bomb = Uint8List.fromList(_png);
    bomb.buffer.asByteData()
      ..setUint32(16, 20000)
      ..setUint32(20, 20000);
    picker.content = (i) => bomb;
    await tester.tap(find.text('사진 4장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('해상도가 너무 큰 사진이에요. 5천만 화소 이하로 골라 주세요.'),
        findsOneWidget);
    expect(composed, isEmpty);
  });

  testWidgets('저장은 PNG 바이트를 파일로 내보낸다(Android 경로)', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await oneShot(tester);
    }
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pump();
    await tester.pump();
    expect(picker.savedBytes, isNotNull);
    expect(picker.savedName, 'christmas-4cut-20261225-200509.png');
    expect(find.text('저장했어요'), findsOneWidget);
  });

  testWidgets('다시 찍기는 카메라를 새로 켜고 네 장을 처음부터 찍는다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tester.tap(shutter);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await oneShot(tester);
    }
    await tester.pump();
    await tester.tap(find.text('다시 찍기'));
    await tester.pump();
    await tester.pump();
    expect(cameras, hasLength(2));
    expect(cameras.last.initialized, isTrue);
    expect(shutter, findsOneWidget);
    expect(find.text('0 / 4'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets(
        '폰 세로(390x664, ${dark ? '다크' : '라이트'})에서 넘치지 않고 결과 스트립이 한 화면에 보인다',
        (tester) async {
      // iPhone Safari 주소창·툴바를 뺀 정도의 높이.
      await pump(tester,
          size: const Size(390, 664),
          theme: dark ? AppTheme.dark : AppTheme.light);
      expect(tester.takeException(), isNull);
      await startCapture(tester);
      expect(tester.takeException(), isNull);
      final preview = tester.getRect(find.byKey(const Key('fake-preview')));
      expect(preview.width / preview.height, closeTo(4 / 3, 0.01));
      expect(preview.width, greaterThan(300));
      expect(tester.getRect(shutter).bottom, lessThanOrEqualTo(664));

      await tester.tap(shutter);
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await oneShot(tester);
      }
      await tester.pump();
      expect(tester.takeException(), isNull);
      final strip = tester.getRect(find.byKey(const Key('photobooth-result')));
      expect(strip.top, greaterThanOrEqualTo(0));
      expect(strip.bottom, lessThanOrEqualTo(664));
      expect(strip.height / strip.width, closeTo(3, 0.05));
      expect(tester.getRect(find.text('저장')).bottom, lessThanOrEqualTo(664));
    });
  }
}
