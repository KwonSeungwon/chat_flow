import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart' show CameraException;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/core/theme/app_theme.dart';
import 'package:gossiplog/features/photobooth/booth_camera.dart';
import 'package:gossiplog/features/photobooth/booth_controls.dart';
import 'package:gossiplog/features/photobooth/booth_theme.dart';
import 'package:gossiplog/features/photobooth/knit_patterns.dart';
import 'package:gossiplog/features/photobooth/face_finder.dart';
import 'package:gossiplog/features/photobooth/photo_filter.dart';
import 'package:gossiplog/features/photobooth/photo_input.dart'
    show decodeMaxSide;
import 'package:gossiplog/features/photobooth/snowfall.dart';
import 'package:gossiplog/features/photobooth/stickers.dart';
import 'package:gossiplog/features/photobooth/photobooth_page.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';
import 'package:gossiplog/features/photobooth/strip_share.dart';
import 'package:gossiplog/features/photobooth/user_images.dart';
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
  PhotoFilter? lastFilter;

  @override
  bool get capturesMirrored => mirrored;

  @override
  Future<void> initialize() async {
    if (initHold != null) await initHold!.future;
    if (initError != null) throw initError!;
    initialized = true;
  }

  @override
  Widget buildPreview(PhotoFilter filter) {
    lastFilter = filter;
    return const ColoredBox(key: Key('fake-preview'), color: Colors.teal);
  }

  @override
  Future<Uint8List> takePicture() async {
    calls++;
    if (hold != null) return hold!.future;
    if (failOn.contains(calls)) throw StateError('shot failed');
    // 컷마다 끝에 순번 바이트를 붙여 구분한다(PNG는 IEND 뒤를 무시한다).
    return Uint8List.fromList([..._png, calls]);
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
    disposed = true;
  }
}

class _ComposeCall {
  final List<Uint8List> shots;
  final StripStyle style;
  final DateTime date;
  final bool mirror;
  _ComposeCall(this.shots, this.style, this.date, this.mirror);
  BoothPattern get pattern => style.pattern;
  String get caption => style.caption;
}

class _FakePicker extends FilePicker with MockPlatformInterfaceMixin {
  int pickCount = 4;
  bool cancel = false;
  int pickCalls = 0;
  bool? lastAllowMultiple;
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
    pickCalls++;
    lastAllowMultiple = allowMultiple;
    lastWithData = withData;
    lastWithReadStream = withReadStream;
    if (cancel) return null;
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

class _FakeFaces implements FaceFinder {
  _FakeFaces(this.result);

  /// i번째 호출(0부터)의 결과. null이면 던진다.
  final DetectedFaces? Function(int i) result;
  int calls = 0;
  Completer<void>? hold;

  @override
  Future<DetectedFaces> find(Uint8List encodedPhoto) async {
    final i = calls++;
    if (hold != null) await hold!.future;
    final r = result(i);
    if (r == null) throw StateError('no detector');
    return r;
  }
}

void main() {
  late List<FakeCamera> cameras;
  late List<_ComposeCall> composed;
  late _FakePicker picker;
  late FakeCamera Function() makeCamera;
  // null이 아니면 합성을 바로 끝내지 않고 여기 쌓아 둔다(테스트가 원하는 순서로 끝낸다).
  List<Completer<Uint8List>>? composeHolds;

  setUp(() {
    cameras = [];
    composed = [];
    picker = _FakePicker();
    FilePicker.platform = picker;
    makeCamera = FakeCamera.new;
    composeHolds = null;
  });

  Future<void> pump(WidgetTester tester,
      {Size size = const Size(390, 844),
      ThemeData? theme,
      StripSaver? saver,
      FaceFinder? faces,
      UserImageDecoder? decoder}) async {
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
        stripComposerProvider.overrideWithValue((shots, style, date,
            {required bool mirror}) async {
          composed.add(_ComposeCall(List.of(shots), style, date, mirror));
          final holds = composeHolds;
          if (holds != null) {
            final c = Completer<Uint8List>();
            holds.add(c);
            return c.future;
          }
          // 호출마다 다른 바이트로 어떤 합성 결과가 화면에 걸렸는지 구분한다.
          return Uint8List.fromList([..._png, composed.length]);
        }),
        photoboothNowProvider
            .overrideWithValue(() => DateTime(2026, 12, 25, 20, 5, 9)),
        photoboothSeedProvider.overrideWithValue(() => 4242),
        if (saver != null) stripSaverProvider.overrideWithValue(saver),
        faceFinderProvider.overrideWithValue(faces),
        if (decoder != null)
          userImageDecoderProvider.overrideWithValue(decoder),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        home: const PhotoboothPage(),
      ),
    ));
    await tester.pump();
  }

  /// 진입하면 바로 촬영 화면이다. 카메라 켜기가 끝날 때까지 기다린다.
  Future<void> startCapture(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  final pastSeason = find.byKey(const Key('photobooth-past-season'));
  final pastStickers = find.byKey(const Key('photobooth-past-stickers'));

  /// 접힌 지난 시즌(크리스마스) 묶음을 편다. 이미 펴져 있으면 그대로 둔다.
  Future<void> showPast(WidgetTester tester, Finder toggle) async {
    if (tester.widget<PastSeasonToggle>(toggle).expanded) return;
    await tester.ensureVisible(toggle);
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
  }

  /// 패널이 스크롤 안에 있어 화면 밖일 수 있다. 보이게 옮긴 뒤 누른다.
  /// 크리스마스 배경지·색·스티커는 지난 시즌 묶음에 접혀 있어 안 보이면 먼저 편다.
  Future<void> tap(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) {
      if (pastSeason.evaluate().isNotEmpty) await showPast(tester, pastSeason);
      if (f.evaluate().isEmpty && pastStickers.evaluate().isNotEmpty) {
        await showPast(tester, pastStickers);
      }
    }
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
  }

  Finder frameThumb(BoothPattern f) =>
      find.byKey(Key('photobooth-pattern-${f.name}'));

  /// 결과 화면에서 배경지를 고른다(가로 스크롤 안이라 보이게 옮긴 뒤 누른다).
  Future<void> tapFrame(WidgetTester tester, BoothPattern f) =>
      tap(tester, frameThumb(f));

  final shutter = find.byKey(const Key('photobooth-shutter'));
  final resultStrip = find.byKey(const Key('photobooth-result'));

  /// 결과 화면에 걸린 스트립 PNG 바이트.
  Uint8List shownStrip(WidgetTester tester) {
    final image = tester.widget<Image>(
        find.descendant(of: resultStrip, matching: find.byType(Image)));
    return (image.image as MemoryImage).bytes;
  }

  /// 카운트다운 + 플래시 + 방금 찍은 장면 정지까지 한 컷.
  Future<void> oneShot(WidgetTester tester,
      {int seconds = PhotoboothPage.countdownSeconds}) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(); // takePicture 완료
    await tester.pump(PhotoboothPage.freezeDuration); // 정지 화면 끝, 다음 카운트다운 시작
  }

  const shotCount = PhotoboothPage.shotCount;

  /// 남은 컷을 모두 찍는다(셔터는 이미 누른 상태). 끝나면 고르기 단계다.
  Future<void> shootRemaining(WidgetTester tester, {int done = 0}) async {
    for (var i = done; i < shotCount; i++) {
      await oneShot(tester);
    }
    await tester.pump();
  }

  Finder takeTile(int i) => find.byKey(Key('photobooth-take-$i'));
  final pickDone = find.byKey(const Key('photobooth-pick-done'));

  /// 고르기 단계에서 [order] 순서로 네 장을 골라 완성한다.
  Future<void> pickAndFinish(WidgetTester tester,
      [List<int> order = const [0, 1, 2, 3]]) async {
    for (final i in order) {
      await tap(tester, takeTile(i));
      await tester.pump();
    }
    await tap(tester, pickDone);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('화면 이름은 새해 네컷이고 크리스마스 네컷 표기는 없다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    expect(find.text('새해 네컷'), findsOneWidget);
    expect(find.text('크리스마스 네컷'), findsNothing);
  });

  testWidgets('진입하면 프레임 고르기 없이 바로 촬영 화면이다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    expect(find.text('촬영 시작'), findsNothing);
    expect(find.byKey(const Key('photobooth-caption')), findsNothing,
        reason: '문구는 결과 화면에서만 고친다');
    expect(cameras.single.initialized, isTrue);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(shutter, findsOneWidget);
    expect(find.text('3초'), findsOneWidget, reason: '타이머는 촬영 화면에 있다');
    for (final f in BoothPattern.values) {
      expect(frameThumb(f), findsNothing, reason: '배경지는 찍은 뒤에 고른다');
    }

    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    expect(composed, isEmpty, reason: '여덟 장을 찍고 네 장을 고른 뒤에 합성한다');
    await pickAndFinish(tester);
    expect(composed, hasLength(1));
    expect(composed.single.pattern, BoothPattern.values.first,
        reason: '처음 결과는 첫 번째 배경지');
    expect(composed.single.shots, hasLength(4));
    expect(composed.single.date, DateTime(2026, 12, 25, 20, 5, 9));
    expect(find.text('사진 저장'), findsOneWidget);
    expect(find.text('다시 찍기'), findsOneWidget);
    // 결과 화면에선 카메라를 끈다.
    expect(cameras.single.disposed, isTrue);
    // 결과 화면에 새해 배경지 6종이 있고 첫 번째(불꽃놀이)가 골라져 있다.
    // 크리스마스 10종은 지난 시즌 묶음에 접혀 있다.
    expect(BoothPattern.values.first, BoothPattern.fireworks);
    for (final f in BoothPattern.newYear) {
      expect(frameThumb(f), findsOneWidget);
      expect(tester.getSemantics(frameThumb(f)),
          isSemantics(isSelected: f == BoothPattern.values.first));
    }
    for (final f in BoothPattern.christmas) {
      expect(frameThumb(f), findsNothing, reason: '${f.label}은 접혀 있다');
    }
    expect(find.text(BoothPattern.values.first.label), findsOneWidget,
        reason: '고른 배경지 이름을 보여 준다');
  });

  testWidgets('셔터 한 번에 3초 카운트다운을 여덟 번 이어서 찍는다(n/8)', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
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
    await tester.pump(PhotoboothPage.freezeDuration);
    expect(find.byKey(const Key('photobooth-flash')), findsNothing);
    // 다음 컷 카운트다운이 셔터 없이 이어진다.
    expect(find.text('3'), findsOneWidget);
    expect(find.text('1 / 8'), findsOneWidget);
    for (var i = 1; i < shotCount - 1; i++) {
      await oneShot(tester);
    }
    expect(find.text('7 / 8'), findsOneWidget);
    expect(composed, isEmpty);
    await oneShot(tester);
    expect(cameras.single.calls, 8);
    expect(PhotoboothPage.shotCount, 8);
  });

  group('촬영 리듬', () {
    final flash = find.byKey(const Key('photobooth-flash'));
    final freeze = find.byKey(const Key('photobooth-freeze'));

    testWidgets('타이머 기본 3초, 촬영 화면에서 5초·10초로 바꿀 수 있다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      for (final t in ['3초', '5초', '10초']) {
        expect(find.text(t), findsOneWidget);
      }
      await tap(tester, find.text('5초'));
      await tester.pump();
      await tap(tester, shutter);
      await tester.pump();
      expect(find.text('5'), findsOneWidget);
      await oneShot(tester, seconds: 5);
      expect(cameras.single.calls, 1);
      expect(find.text('5'), findsOneWidget, reason: '다음 컷도 5초');
      // 찍는 동안에는 타이머를 바꾸지 않는다(셋째 컷도 5초).
      await tester.tap(find.text('10초'), warnIfMissed: false);
      await tester.pump();
      expect(
          tester.getSemantics(find.text('5초')), isSemantics(isSelected: true));
      expect(tester.getSemantics(find.text('10초')),
          isSemantics(isSelected: false));
      await oneShot(tester, seconds: 5);
      expect(cameras.single.calls, 2);
      expect(find.text('5'), findsOneWidget, reason: '셋째 컷 카운트다운도 5초');
      expect(find.text('10'), findsNothing);
    });

    testWidgets('10초 타이머', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, find.text('10초'));
      await tester.pump();
      await tap(tester, shutter);
      await tester.pump();
      expect(find.text('10'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      expect(cameras.single.calls, 0);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(cameras.single.calls, 1);
    });

    testWidgets('컷 사이에 방금 찍은 장면을 잠깐 멈춰 보여 주고 다음 카운트다운으로 간다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, shutter);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(freeze, findsOneWidget);
      expect(find.text('3'), findsNothing, reason: '정지 화면 동안은 카운트다운을 쉰다');
      await tester.pump(
          PhotoboothPage.freezeDuration - const Duration(milliseconds: 100));
      expect(freeze, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      expect(freeze, findsNothing);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('플래시는 켜졌다가 서서히 사라진다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, shutter);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      double opacity() => tester
          .widget<Opacity>(
              find.descendant(of: flash, matching: find.byType(Opacity)))
          .opacity;
      final start = opacity();
      await tester.pump(const Duration(milliseconds: 120));
      final mid = opacity();
      expect(start, closeTo(1, 0.01));
      expect(mid, inExclusiveRange(0, start));
      await tester.pump(const Duration(milliseconds: 300));
      expect(flash, findsNothing);
    });

    testWidgets('멈추기: 카운트다운을 멈추고 찍은 컷은 남긴 채 셔터로 이어 찍는다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, shutter);
      await tester.pump();
      await oneShot(tester); // 1컷 찍고 2번째 카운트다운 중
      expect(find.text('3'), findsOneWidget);
      await tap(tester, find.text('멈추기'));
      await tester.pump();
      expect(find.text('3'), findsNothing);
      expect(find.text('멈추기'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(cameras.single.calls, 1, reason: '멈춘 뒤에는 찍지 않는다');
      expect(find.text('1 / ${PhotoboothPage.shotCount}'), findsOneWidget);

      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester, done: 1);
      expect(cameras.single.calls, 8);
      await pickAndFinish(tester);
      expect(composed.single.shots, hasLength(4));
    });

    testWidgets('멈추기는 정지 화면 중에도 된다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, shutter);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(freeze, findsOneWidget);
      await tap(tester, find.text('멈추기'));
      await tester.pump();
      expect(freeze, findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(cameras.single.calls, 1);
      expect(find.text('3'), findsNothing);
    });
  });

  testWidgets('웹처럼 찍힌 사진이 이미 거울이면 저장본을 다시 뒤집지 않는다', (tester) async {
    makeCamera = () => FakeCamera(mirrored: true);
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
    expect(composed.single.mirror, isFalse);
  });

  testWidgets('Android처럼 원본이 거울이 아니면 저장본을 뒤집는다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
    expect(composed.single.mirror, isTrue);
  });

  testWidgets('한 컷이 실패하면 빈 칸으로 합성하지 않고 그 컷을 다시 찍는다', (tester) async {
    makeCamera = () => FakeCamera(failOn: {2});
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await oneShot(tester);
    await oneShot(tester); // 2번째 실패
    expect(find.text('2번째 컷을 못 찍었어요.'), findsOneWidget);
    expect(composed, isEmpty);
    // 실패한 뒤에는 카운트다운이 멈춘다.
    await tester.pump(const Duration(seconds: 5));
    expect(cameras.single.calls, 2);

    await tap(tester, find.text('이 컷 다시 찍기'));
    await tester.pump();
    await shootRemaining(tester, done: 1);
    expect(cameras.single.calls, 9);
    await pickAndFinish(tester);
    expect(composed.single.shots, hasLength(4));
    expect(find.text('사진 저장'), findsOneWidget);
  });

  testWidgets('카운트다운 중에 화면을 떠나면 타이머와 카메라를 정리한다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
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
    await tap(tester, shutter);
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
    await tap(tester, shutter);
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
    await tap(tester, shutter);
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

  testWidgets('카메라를 못 쓰면 안내 후 사진 4~8장 고르기, 정확히 4장이면 바로 결과', (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);
    expect(find.text('카메라를 쓸 수 없어요'), findsOneWidget);
    expect(shutter, findsNothing);

    for (final n in [3, 9]) {
      picker.pickCount = n;
      await tap(tester, find.text('사진 4~8장 고르기'));
      await tester.pump();
      await tester.pump();
      expect(find.text('사진을 4~8장 골라 주세요. 지금 $n장을 골랐어요.'), findsOneWidget);
      expect(composed, isEmpty);
    }

    picker.pickCount = 4;
    await tap(tester, find.text('사진 4~8장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(composed.single.shots, hasLength(4));
    // 고른 순서대로 1~4번 칸에 들어간다.
    expect(composed.single.shots.map((b) => b.last), [0, 1, 2, 3]);
    expect(composed.single.mirror, isFalse); // 고른 사진은 원래 방향 그대로
    expect(find.text('사진 저장'), findsOneWidget);
    // 찍은 경우와 같은 결과 화면: 배경지를 고르면 고른 사진으로 다시 합성한다.
    await tapFrame(tester, BoothPattern.hearts);
    await tester.pump();
    await tester.pump();
    expect(composed.last.pattern, BoothPattern.hearts);
    expect(composed.last.shots, composed.first.shots);
    expect(composed.last.mirror, isFalse);
  });

  testWidgets('카메라 없음: 5~8장을 고르면 같은 고르기 단계를 거친다', (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);
    picker.pickCount = 6;
    await tap(tester, find.text('사진 4~8장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(composed, isEmpty);
    for (var i = 0; i < 6; i++) {
      expect(takeTile(i), findsOneWidget);
    }
    expect(takeTile(6), findsNothing);
    await pickAndFinish(tester, [5, 0, 3, 1]);
    expect(composed.single.shots.map((b) => b.last), [5, 0, 3, 1]);
    expect(composed.single.mirror, isFalse);
    expect(find.text('사진 다시 고르기'), findsOneWidget);
  });

  group('여덟 장 중 네 장 고르기', () {
    Future<void> toPick(WidgetTester tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
    }

    String? badge(WidgetTester tester, int i) {
      final f = find.descendant(
          of: takeTile(i),
          matching: find.byKey(const Key('photobooth-take-badge')));
      if (f.evaluate().isEmpty) return null;
      return tester.widget<Text>(f).data;
    }

    bool doneEnabled(WidgetTester tester) =>
        tester.widget<BoothPrimaryButton>(pickDone).onPressed != null;

    testWidgets('여덟 장을 찍으면 카메라를 끄고 고르기 단계로 간다', (tester) async {
      await toPick(tester);
      expect(cameras.single.disposed, isTrue);
      expect(composed, isEmpty);
      for (var i = 0; i < 8; i++) {
        expect(takeTile(i), findsOneWidget);
        expect(badge(tester, i), isNull);
      }
      expect(find.text('0 / 4'), findsOneWidget);
      expect(doneEnabled(tester), isFalse);
      expect(shutter, findsNothing);
      expect(find.text('다시 찍기'), findsOneWidget);
    });

    testWidgets('탭한 순서가 칸 순서(배지 1~4), 다시 탭하면 빠지고 번호가 당겨진다', (tester) async {
      await toPick(tester);
      for (final i in [5, 2, 7]) {
        await tap(tester, takeTile(i));
        await tester.pump();
      }
      expect([badge(tester, 5), badge(tester, 2), badge(tester, 7)],
          ['1', '2', '3']);
      expect(tester.getSemantics(takeTile(2)), isSemantics(isSelected: true));
      await tap(tester, takeTile(2));
      await tester.pump();
      expect(badge(tester, 2), isNull);
      expect([badge(tester, 5), badge(tester, 7)], ['1', '2']);
      expect(doneEnabled(tester), isFalse);
      await tap(tester, takeTile(0));
      await tester.pump();
      await tap(tester, takeTile(3));
      await tester.pump();
      expect(find.text('4 / 4'), findsOneWidget);
      expect(doneEnabled(tester), isTrue);
      await tap(tester, pickDone);
      await tester.pump();
      await tester.pump();
      // 컷 순번은 1부터(첫 컷이 1).
      expect(composed.single.shots.map((b) => b.last), [6, 8, 1, 4]);
    });

    testWidgets('네 장을 고른 뒤 다른 사진을 누르면 더 고르지 않고 안내한다', (tester) async {
      await toPick(tester);
      for (final i in [0, 1, 2, 3]) {
        await tap(tester, takeTile(i));
        await tester.pump();
      }
      await tap(tester, takeTile(6));
      await tester.pump();
      expect(badge(tester, 6), isNull);
      expect(find.text('네 장까지 고를 수 있어요. 고른 사진을 눌러 빼고 골라요.'), findsOneWidget);
      expect(find.text('4 / 4'), findsOneWidget);
    });

    testWidgets('길게 누르거나 확대 버튼으로 크게 보고, 거기서 고르거나 뺀다', (tester) async {
      await toPick(tester);
      final viewer = find.byKey(const Key('photobooth-take-viewer'));
      await tester.ensureVisible(takeTile(3));
      await tester.pump();
      await tester.longPress(takeTile(3));
      await tester.pumpAndSettle();
      expect(viewer, findsOneWidget);
      expect(find.text('4번째 사진'), findsOneWidget);
      await tap(tester, find.text('이 사진 고르기'));
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
      expect(badge(tester, 3), '1');

      await tap(tester, find.byKey(const Key('photobooth-take-zoom-3')));
      await tester.pumpAndSettle();
      expect(find.text('고른 사진에서 빼기'), findsOneWidget);
      await tap(tester, find.text('고른 사진에서 빼기'));
      await tester.pumpAndSettle();
      expect(badge(tester, 3), isNull);

      // 크게 보기에서 옆 사진으로 넘긴다.
      await tap(tester, find.byKey(const Key('photobooth-take-zoom-0')));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('photobooth-viewer-next')));
      await tester.pumpAndSettle();
      expect(find.text('2번째 사진'), findsOneWidget);
      await tap(tester, find.byKey(const Key('photobooth-viewer-close')));
      await tester.pumpAndSettle();
      expect(viewer, findsNothing);
    });

    testWidgets('고르기 썸네일은 줄여서 디코드하고, 화면을 떠나면 이미지 캐시에서 뺀다', (tester) async {
      await toPick(tester);
      final images = tester
          .widgetList<Image>(
              find.descendant(of: takeTile(0), matching: find.byType(Image)))
          .toList();
      expect(images, isNotEmpty);
      final provider = images.first.image;
      expect(provider, isA<ResizeImage>());
      expect((provider as ResizeImage).width, lessThanOrEqualTo(480));
      final cache = PaintingBinding.instance.imageCache;
      final key = await provider.obtainKey(ImageConfiguration.empty);
      expect(cache.containsKey(key), isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(cache.containsKey(key), isFalse);
    });

    testWidgets('다시 찍기를 누르면 찍은 여덟 장을 버리고 캐시에서도 뺀다', (tester) async {
      await toPick(tester);
      final provider = tester
          .widget<Image>(
              find.descendant(of: takeTile(0), matching: find.byType(Image)))
          .image;
      final key = await provider.obtainKey(ImageConfiguration.empty);
      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await tester.pump();
      expect(PaintingBinding.instance.imageCache.containsKey(key), isFalse);
      expect(find.text('0 / 8'), findsOneWidget);
      expect(cameras, hasLength(2));
    });

    testWidgets('결과에서 사진 다시 고르기: 배경·스티커·문구를 그대로 두고 사진만 바꿔 다시 합성한다',
        (tester) async {
      await toPick(tester);
      await pickAndFinish(tester, [0, 1, 2, 3]);
      await tapFrame(tester, BoothPattern.hearts);
      await tester.pump();
      await tester.pump();
      await tester.enterText(
          find.byKey(const Key('photobooth-caption')), '둘이서');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tap(tester, find.byKey(const Key('photobooth-sticker-star')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      final before = composed.last.style;
      final n = composed.length;

      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      // 지금 칸에 들어간 순서가 골라져 있다.
      expect(
          [for (var i = 0; i < 4; i++) badge(tester, i)], ['1', '2', '3', '4']);
      // 그대로 완성하면 다시 합성하지 않는다.
      await tap(tester, pickDone);
      await tester.pump();
      await tester.pump();
      expect(composed, hasLength(n));
      expect(find.text('사진 저장'), findsOneWidget);

      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      await tap(tester, takeTile(1)); // 2번 칸을 빼고
      await tester.pump();
      await tap(tester, takeTile(6)); // 7번째 사진을 넣는다(4번째로)
      await tester.pump();
      await tap(tester, pickDone);
      await tester.pump();
      await tester.pump();
      expect(composed.last.shots.map((b) => b.last), [1, 3, 4, 7]);
      final after = composed.last.style;
      expect(after.pattern, before.pattern);
      expect(after.caption, '둘이서');
      expect(after.stickers, before.stickers,
          reason: '스티커는 칸 기준이라 사진이 바뀌어도 칸 자리에 남는다');
      expect(find.text('사진 저장'), findsOneWidget);
      expect(cameras, hasLength(1), reason: '카메라를 다시 켜지 않는다');
    });

    testWidgets('다시 고른 사진으로 합성하다 실패하면 이전 사진으로 되돌리고 알린다', (tester) async {
      await toPick(tester);
      await pickAndFinish(tester, [0, 1, 2, 3]);
      final first = shownStrip(tester);
      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      await tap(tester, takeTile(0));
      await tester.pump();
      await tap(tester, takeTile(7));
      await tester.pump();
      composeHolds = [];
      await tap(tester, pickDone);
      await tester.pump();
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      expect(shownStrip(tester), first);
      expect(find.text('사진을 바꾸지 못했어요. 다시 골라 주세요.'), findsOneWidget);
      composeHolds = null;
      // 다음 꾸미기 합성은 원래 사진으로 한다.
      await tapFrame(tester, BoothPattern.dots);
      await tester.pump();
      await tester.pump();
      expect(composed.last.shots.map((b) => b.last), [1, 2, 3, 4]);
      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      expect(
          [for (var i = 0; i < 4; i++) badge(tester, i)], ['1', '2', '3', '4']);
      expect(badge(tester, 7), isNull);
    });

    testWidgets('다시 고른 사진을 합성하는 동안에는 사진 다시 고르기를 누를 수 없다(칸 순서가 어긋나지 않게)',
        (tester) async {
      await toPick(tester);
      await pickAndFinish(tester, [0, 1, 2, 3]);
      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      await tap(tester, takeTile(0));
      await tester.pump();
      await tap(tester, takeTile(6));
      await tester.pump();
      composeHolds = [];
      await tap(tester, pickDone);
      await tester.pump();
      final repick = tester.widget<BoothSecondaryButton>(
          find.byKey(const Key('photobooth-repick')));
      expect(repick.onPressed, isNull);
      composeHolds!.single.complete(Uint8List.fromList([..._png, 99]));
      await tester.pump();
      await tester.pump();
      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      expect([
        for (var i = 0; i < 8; i++) badge(tester, i)
      ], [
        null,
        '1',
        '2',
        '3',
        null,
        null,
        '4',
        null
      ], reason: '칸에 들어간 사진과 같은 순서가 골라져 있다');
    });

    testWidgets('고르는 동안 밀린 문구 합성이 실패해도 고르던 선택은 그대로다', (tester) async {
      await toPick(tester);
      await pickAndFinish(tester, [0, 1, 2, 3]);
      await tester.enterText(
          find.byKey(const Key('photobooth-caption')), '둘이서');
      await tester.pump();
      composeHolds = [];
      await tap(tester, find.text('사진 다시 고르기'));
      await tester.pump();
      await tap(tester, takeTile(2));
      await tester.pump();
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      expect([for (var i = 0; i < 4; i++) badge(tester, i)],
          ['1', '2', null, '3']);
    });

    testWidgets('아주 긴 사진도 고르기 썸네일은 긴 쪽 480 안으로 디코드한다', (tester) async {
      await toPick(tester);
      final provider = tester
          .widget<Image>(
              find.descendant(of: takeTile(0), matching: find.byType(Image)))
          .image as ResizeImage;
      expect(provider.width, lessThanOrEqualTo(480));
      expect(provider.height, lessThanOrEqualTo(480));
      expect(provider.policy, ResizeImagePolicy.fit);
    });

    testWidgets('정확히 네 장(카메라 없음)이면 사진 다시 고르기가 없다', (tester) async {
      makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
      await pump(tester);
      await startCapture(tester);
      await tap(tester, find.text('사진 4~8장 고르기'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.text('사진 저장'), findsOneWidget);
      expect(find.text('사진 다시 고르기'), findsNothing);
    });
  });

  group('카메라 오류는 원인별로 무엇을 하면 되는지 알려 준다', () {
    const cases = {
      'CameraAccessDenied': '카메라 권한이 꺼져 있어요',
      'cameraNotReadable': '다른 앱이 카메라를 쓰고 있어요',
      cameraCodeNoCamera: '카메라를 찾지 못했어요',
      cameraCodeInsecure: '이 주소에서는 카메라를 켤 수 없어요',
    };
    cases.forEach((code, title) {
      testWidgets(code, (tester) async {
        makeCamera = () => FakeCamera(initError: CameraException(code, 'x'));
        await pump(tester);
        await startCapture(tester);
        expect(find.text(title), findsOneWidget);
        // 어떤 원인이든 사진 고르기 대체 경로는 남는다.
        expect(find.text('사진 4~8장 고르기'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  });

  testWidgets('고른 파일은 메모리에 통째로 올리지 않고 스트림으로 읽은 뒤 임시 사본을 지운다', (tester) async {
    makeCamera = () => FakeCamera(initError: StateError('NotAllowedError'));
    await pump(tester);
    await startCapture(tester);
    await tap(tester, find.text('사진 4~8장 고르기'));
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
    await tap(tester, find.text('사진 4~8장 고르기'));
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
    await tap(tester, find.text('사진 4~8장 고르기'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('해상도가 너무 큰 사진이에요. 5천만 화소 이하로 골라 주세요.'), findsOneWidget);
    expect(composed, isEmpty);
  });

  testWidgets('저장은 PNG 바이트를 파일로 내보낸다(Android 경로)', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
    await tap(tester, find.text('사진 저장'));
    await tester.pump();
    await tester.pump();
    expect(picker.savedBytes, isNotNull);
    expect(picker.savedName, 'newyear-4cut-20261225-200509.png');
    expect(find.text('저장했어요'), findsOneWidget);
  });

  Future<void> shootAll(WidgetTester tester) async {
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
  }

  testWidgets('결과 화면에서 배경지를 바꾸면 다시 찍지 않고 같은 사진·꾸미기로 다시 합성한다', (tester) async {
    await pump(tester);
    await shootAll(tester);
    expect(composed, hasLength(1));
    expect(shownStrip(tester).last, 1);
    // 필터·문구를 먼저 바꿔 둔다.
    await tap(tester, find.byKey(const Key('photobooth-filter-candle')));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('photobooth-caption')), '둘이서');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(composed, hasLength(3));

    await tapFrame(tester, BoothPattern.snowflake);
    await tester.pump();
    await tester.pump();
    expect(composed, hasLength(4));
    expect(composed.last.pattern, BoothPattern.snowflake);
    expect(composed.last.style.filter, PhotoFilter.candle);
    expect(composed.last.caption, '둘이서');
    expect(composed.last.style.effectSeed, composed.first.style.effectSeed);
    expect(tester.getSemantics(frameThumb(BoothPattern.snowflake)),
        isSemantics(isSelected: true));
    expect(find.text(BoothPattern.snowflake.label), findsOneWidget);
    expect(composed.last.shots, composed.first.shots, reason: '같은 사진');
    expect(composed.last.mirror, composed.first.mirror);
    expect(composed.last.date, composed.first.date, reason: '날짜도 그대로');
    expect(cameras, hasLength(1), reason: '카메라를 다시 켜지 않는다');
    expect(shownStrip(tester).last, 4);
    expect(find.text('사진 저장'), findsOneWidget);
  });

  testWidgets('그림 패턴 3종(눈사람·몽글 친구들·크레용 낙서)은 지난 시즌 묶음의 하트 뒤에 있고 고르면 다시 합성한다',
      (tester) async {
    await pump(tester);
    await shootAll(tester);
    await showPast(tester, pastSeason);
    final order = [
      BoothPattern.hearts,
      BoothPattern.snowman,
      BoothPattern.mongle,
      BoothPattern.crayon,
    ].map((p) => tester.getRect(frameThumb(p))).toList();
    for (var i = 1; i < order.length; i++) {
      final a = order[i - 1], b = order[i];
      expect(b.top > a.top + 1 || (b.top - a.top).abs() < 1 && b.left > a.left,
          isTrue,
          reason: '$i번째 타일이 앞 타일 다음 자리');
    }
    var n = composed.length;
    for (final p in [
      BoothPattern.snowman,
      BoothPattern.mongle,
      BoothPattern.crayon
    ]) {
      await tapFrame(tester, p);
      await tester.pump();
      await tester.pump();
      expect(composed, hasLength(++n), reason: p.label);
      expect(composed.last.pattern, p);
      expect(composed.last.shots, composed.first.shots);
      expect(tester.getSemantics(frameThumb(p)), isSemantics(isSelected: true));
      expect(find.text(p.label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('새해 배경지·색·내 이미지가 앞에 있고, 크리스마스 배경지·색은 지난 시즌 묶음을 펴야 보인다',
      (tester) async {
    await pump(tester);
    await shootAll(tester);
    final palette = find.byKey(Key('photobooth-palette-${BoothPalette.red.name}'));
    final mine = find.byKey(const Key('photobooth-pattern-my-image'));
    for (final c in BoothPalette.newYear) {
      expect(find.byKey(Key('photobooth-palette-${c.name}')), findsOneWidget);
    }
    expect(palette, findsNothing, reason: '크리스마스 색은 접혀 있다');
    expect(mine, findsOneWidget);
    expect(find.textContaining('지난 시즌 크리스마스'), findsWidgets);
    expect(tester.widget<PastSeasonToggle>(pastSeason).expanded, isFalse);

    await showPast(tester, pastSeason);
    expect(tester.widget<PastSeasonToggle>(pastSeason).expanded, isTrue);
    for (final f in BoothPattern.christmas) {
      expect(frameThumb(f), findsOneWidget, reason: f.label);
      // 지난 시즌 묶음은 새해 배경지와 내 이미지 뒤(아래)에 놓인다.
      expect(tester.getRect(frameThumb(f)).top,
          greaterThan(tester.getRect(mine).bottom - 1));
    }
    for (final c in BoothPalette.christmas) {
      expect(find.byKey(Key('photobooth-palette-${c.name}')), findsOneWidget);
    }

    // 크리스마스 배경지·색을 골라도 그대로 합성하고, 고른 동안은 묶음을 접지 않는다.
    await tapFrame(tester, BoothPattern.nordic);
    await tester.pump();
    await tester.pump();
    await tap(tester, palette);
    await tester.pump();
    await tester.pump();
    expect(composed.last.style.pattern, BoothPattern.nordic);
    expect(composed.last.style.palette, BoothPalette.red);
    await tap(tester, pastSeason);
    await tester.pump();
    expect(frameThumb(BoothPattern.nordic), findsOneWidget,
        reason: '고른 배경지가 숨지 않는다');

    // 새해 배경지·색으로 돌아가면 접을 수 있다.
    await tapFrame(tester, BoothPattern.sunrise);
    await tester.pump();
    await tester.pump();
    await tap(tester,
        find.byKey(Key('photobooth-palette-${BoothPalette.hong.name}')));
    await tester.pump();
    await tester.pump();
    await tap(tester, pastSeason);
    await tester.pump();
    expect(frameThumb(BoothPattern.nordic), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('배경지를 빠르게 바꾸면 마지막 선택만 화면에 남고, 합성 중에는 표시와 저장 잠금', (tester) async {
    await pump(tester);
    await shootAll(tester);
    final first = shownStrip(tester);
    composeHolds = [];

    await tapFrame(tester, BoothPattern.candy);
    await tester.pump();
    await tapFrame(tester, BoothPattern.dots);
    await tester.pump();
    expect(composeHolds, hasLength(2));
    expect(find.byKey(const Key('photobooth-recomposing')), findsOneWidget);
    final save = tester
        .widget<BoothPrimaryButton>(find.byKey(const Key('photobooth-save')));
    expect(save.onPressed, isNull, reason: '합성 중에는 이전 결과를 저장하지 않는다');

    // 나중 선택이 먼저 끝나고, 앞 선택이 늦게 끝나도 나중 선택이 남는다.
    final white = Uint8List.fromList([..._png, 77]);
    final red = Uint8List.fromList([..._png, 66]);
    composeHolds![1].complete(white);
    await tester.pump();
    composeHolds![0].complete(red);
    await tester.pump();
    expect(shownStrip(tester), white);
    expect(shownStrip(tester), isNot(first));
    expect(find.byKey(const Key('photobooth-recomposing')), findsNothing);
    expect(composed.last.pattern, BoothPattern.dots);
  });

  testWidgets('합성 중에 원래 배경지로 돌아가면 다시 합성하지 않고 늦게 온 결과도 버린다', (tester) async {
    await pump(tester);
    await shootAll(tester);
    final first = shownStrip(tester);
    composeHolds = [];
    await tapFrame(tester, BoothPattern.candy);
    await tester.pump();
    await tapFrame(tester, BoothPattern.fireworks);
    await tester.pump();
    expect(composeHolds, hasLength(1), reason: '화면과 같은 꾸미기라 합성할 것이 없다');
    composeHolds!.single.complete(Uint8List.fromList([..._png, 55]));
    await tester.pump();
    expect(shownStrip(tester), first);
    expect(find.byKey(const Key('photobooth-recomposing')), findsNothing);
  });

  testWidgets('다시 합성이 실패하면 이전 결과를 남기고 알린다', (tester) async {
    await pump(tester);
    await shootAll(tester);
    final first = shownStrip(tester);
    composeHolds = [];
    await tapFrame(tester, BoothPattern.candy);
    await tester.pump();
    composeHolds!.single.completeError(StateError('decode'));
    await tester.pump();
    await tester.pump();
    expect(shownStrip(tester), first);
    expect(find.text('배경지를 바꾸지 못했어요. 다시 골라 주세요.'), findsOneWidget);
    expect(find.byKey(const Key('photobooth-recomposing')), findsNothing);
    // 선택도 이전 배경지로 돌아가서, 같은 배경지를 다시 누르면 다시 합성한다.
    composeHolds = null;
    await tapFrame(tester, BoothPattern.candy);
    await tester.pump();
    await tester.pump();
    expect(composed, hasLength(3));
    expect(composed.last.pattern, BoothPattern.candy);
  });

  group('패턴 × 색 × 출력 형식', () {
    Finder paletteSwatch(BoothPalette c) =>
        find.byKey(Key('photobooth-palette-${c.name}'));
    Finder formatChip(StripFormat f) =>
        find.byKey(Key('photobooth-format-${f.name}'));

    testWidgets('처음 결과는 불꽃놀이 · 밤하늘 · 스토리(새해), 고른 값이 표시된다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      final s = composed.single.style;
      expect([s.pattern, s.palette, s.format],
          [BoothPattern.fireworks, BoothPalette.midnight, StripFormat.story]);
      expect(tester.getSemantics(paletteSwatch(BoothPalette.midnight)),
          isSemantics(isSelected: true));
      expect(tester.getSemantics(formatChip(StripFormat.story)),
          isSemantics(isSelected: true));
      expect(find.text('밤하늘'), findsOneWidget);
      expect(find.text('1080×1920'), findsOneWidget);
    });

    testWidgets('색을 바꾸면 패턴은 그대로 두고 같은 사진·꾸미기로 다시 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tapFrame(tester, BoothPattern.tartan);
      await tester.pump();
      await tester.pump();
      await tap(tester, paletteSwatch(BoothPalette.navy));
      await tester.pump();
      await tester.pump();
      expect(composed, hasLength(3));
      expect(composed.last.style.palette, BoothPalette.navy);
      expect(composed.last.style.pattern, BoothPattern.tartan);
      expect(composed.last.shots, composed.first.shots);
      expect(tester.getSemantics(paletteSwatch(BoothPalette.navy)),
          isSemantics(isSelected: true));
      expect(find.text('네이비'), findsOneWidget);
      // 패턴 견본도 고른 색으로 다시 그린다(같은 색을 다시 누르면 합성하지 않는다).
      await tap(tester, paletteSwatch(BoothPalette.navy));
      await tester.pump();
      expect(composed, hasLength(3));
    });

    testWidgets('출력 형식을 바꾸면 다시 합성하고 미리보기 비율이 저장본과 같다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, find.byKey(const Key('photobooth-sticker-star')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      final sticker = composed.last.style.stickers.single;
      for (final f in [
        StripFormat.twin,
        StripFormat.strip,
        StripFormat.story
      ]) {
        await tap(tester, formatChip(f));
        await tester.pump();
        await tester.pump();
        expect(composed.last.style.format, f);
        expect(composed.last.style.stickers.single, sticker,
            reason: '스티커는 칸 기준이라 형식을 바꿔도 같은 칸 같은 자리');
        final r = tester.getRect(resultStrip);
        expect(r.width / r.height, closeTo(f.size.width / f.size.height, 0.01));
        expect(find.text('${f.size.width.toInt()}×${f.size.height.toInt()}'),
            findsOneWidget);
      }
      expect(find.text('같은 스트립 두 줄이에요. 인화해서 가운데를 잘라 나눠 가져요.'), findsNothing);
      await tap(tester, formatChip(StripFormat.twin));
      await tester.pump();
      await tester.pump();
      expect(find.text('같은 스트립 두 줄이에요. 인화해서 가운데를 잘라 나눠 가져요.'), findsOneWidget);
    });

    testWidgets('형식을 바꾸다 실패하면 이전 형식과 미리보기를 남기고 알린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      final first = shownStrip(tester);
      composeHolds = [];
      await tap(tester, formatChip(StripFormat.twin));
      await tester.pump();
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      expect(shownStrip(tester), first);
      expect(find.text('출력 형식을 바꾸지 못했어요. 다시 골라 주세요.'), findsOneWidget);
      expect(tester.getSemantics(formatChip(StripFormat.story)),
          isSemantics(isSelected: true));
      final r = tester.getRect(resultStrip);
      expect(r.width / r.height, closeTo(1080 / 1920, 0.01));
    });
  });

  testWidgets('고르기·결과 화면의 버튼은 화면 읽기 프로그램으로도 누를 수 있다(누르기 동작이 있다)',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    expect(tester.getSemantics(find.byKey(const Key('photobooth-take-zoom-0'))),
        isSemantics(hasTapAction: true));
    expect(tester.getSemantics(takeTile(0)), isSemantics(hasTapAction: true));
    await pickAndFinish(tester);
    for (final f in [
      frameThumb(BoothPattern.sunrise),
      find.byKey(const Key('photobooth-pattern-my-image')),
      find.byKey(const Key('photobooth-palette-hong')),
      pastSeason,
      find.byKey(const Key('photobooth-format-twin')),
      find.byKey(const Key('photobooth-save')),
    ]) {
      expect(tester.getSemantics(f), isSemantics(hasTapAction: true),
          reason: '$f');
    }
    handle.dispose();
  });

  group('한 줄 메모', () {
    final memoField = find.byKey(const Key('photobooth-memo'));

    testWidgets('비워 두면 촬영 날짜(입력칸 힌트도 날짜), 16px 이상 입력칸', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(composed.single.style.memo, '');
      expect(normalizeMemo(composed.single.style.memo, composed.single.date),
          '2026.12.25');
      final field = tester.widget<TextField>(memoField);
      expect(field.decoration!.hintText, '2026.12.25');
      expect(field.decoration!.labelText, '날짜·한 줄 메모');
      expect(field.style!.fontSize, greaterThanOrEqualTo(16));
      expect(field.maxLength, memoMaxChars);
    });

    testWidgets('메모를 고치면 입력이 멈춘 뒤 같은 사진으로 다시 합성하고, 그동안 저장을 잠근다',
        (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tester.enterText(memoField, '  첫눈 온 날 ');
      await tester.pump();
      expect(
          tester
              .widget<BoothPrimaryButton>(
                  find.byKey(const Key('photobooth-save')))
              .onPressed,
          isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(composed, hasLength(2));
      expect(composed.last.style.memo, '첫눈 온 날');
      expect(composed.last.shots, composed.first.shots);
      expect(
          tester
              .widget<BoothPrimaryButton>(
                  find.byKey(const Key('photobooth-save')))
              .onPressed,
          isNotNull);
    });

    testWidgets('메모 때문에 다시 합성하다 실패하면 입력칸을 결과와 같은 메모로 되돌린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      composeHolds = [];
      await tester.enterText(memoField, '첫눈');
      await tester.pump(const Duration(seconds: 1));
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      final editable = tester.widget<EditableText>(
          find.descendant(of: memoField, matching: find.byType(EditableText)));
      expect(editable.controller.text, '');
      expect(find.text('메모를 바꾸지 못했어요. 다시 입력해 주세요.'), findsOneWidget);
    });
  });

  testWidgets('고른 네 장으로 합성하다 실패하면 고르기 단계에 남아 다시 완성할 수 있다', (tester) async {
    await pump(tester);
    composeHolds = [];
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester, [4, 5, 6, 7]);
    composeHolds!.single.completeError(StateError('decode'));
    await tester.pump();
    await tester.pump();
    expect(find.text('네컷을 만들지 못했어요. 다시 눌러 주세요.'), findsOneWidget);
    expect(takeTile(0), findsOneWidget, reason: '찍은 여덟 장과 고른 순서가 남는다');
    composeHolds = null;
    await tap(tester, pickDone);
    await tester.pump();
    await tester.pump();
    expect(composed, hasLength(2));
    expect(composed.last.shots.map((b) => b.last), [5, 6, 7, 8]);
    expect(find.text('사진 저장'), findsOneWidget);
  });

  group('하단 문구', () {
    final captionField = find.byKey(const Key('photobooth-caption'));

    testWidgets('비워 두면 기본 문구로 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(composed.single.caption, '새해 복 많이 받으세요');
    });

    testWidgets('결과 화면 문구 입력칸은 16px 이상이고 앞뒤 공백을 지워 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(captionField, findsOneWidget);
      final editable = tester.widget<EditableText>(find.descendant(
          of: captionField, matching: find.byType(EditableText)));
      expect(editable.style.fontSize, greaterThanOrEqualTo(16),
          reason: 'iOS Safari가 16px 미만 입력칸을 확대한다');
      await tester.enterText(captionField, '  우리의 첫 크리스마스 ');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(composed.last.caption, '우리의 첫 크리스마스');
    });

    testWidgets('글자 수 상한을 넘겨 입력할 수 없다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tester.enterText(captionField, '가' * 40);
      await tester.pump();
      final editable = tester.widget<EditableText>(find.descendant(
          of: captionField, matching: find.byType(EditableText)));
      expect(editable.controller.text, '가' * captionMaxChars);
    });

    testWidgets('결과 화면에서 문구를 고치면 같은 사진으로 다시 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(captionField, findsOneWidget);
      await tester.enterText(captionField, '눈사람 둘');
      await tester.pump();
      // 입력이 멈출 때까지 기다렸다가 한 번만 합성한다.
      await tester.pump(const Duration(milliseconds: 100));
      expect(composed, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(composed, hasLength(2));
      expect(composed.last.caption, '눈사람 둘');
      expect(composed.last.shots, composed.first.shots);
      expect(cameras, hasLength(1));
      expect(shownStrip(tester).last, 2);
    });

    BoothPrimaryButton saveButton(WidgetTester tester) => tester
        .widget<BoothPrimaryButton>(find.byKey(const Key('photobooth-save')));

    testWidgets('문구를 고친 직후(다시 합성 전)에는 예전 문구 결과를 저장하지 않는다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tester.enterText(captionField, '눈사람 둘');
      await tester.pump();
      expect(saveButton(tester).onPressed, isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(composed.last.caption, '눈사람 둘');
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('문구 때문에 다시 합성하다 실패하면 입력칸을 결과와 같은 문구로 되돌린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      composeHolds = [];
      await tester.enterText(captionField, '눈사람 둘');
      await tester.pump(const Duration(seconds: 1));
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      final editable = tester.widget<EditableText>(find.descendant(
          of: captionField, matching: find.byType(EditableText)));
      expect(editable.controller.text, '', reason: '결과에 들어간 문구(기본값) 그대로');
      expect(find.text('문구를 바꾸지 못했어요. 다시 입력해 주세요.'), findsOneWidget);
    });

    testWidgets('문구를 고치고 바로 다시 찍기를 누르면 이전 사진으로 합성하지 않는다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tester.enterText(captionField, '눈사람 둘');
      await tester.pump();
      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(composed, hasLength(1));
      expect(find.text('문구를 바꾸지 못했어요. 다시 입력해 주세요.'), findsNothing);
    });
  });

  group('저장 결과 안내', () {
    const cases = <SaveOutcome?, String?>{
      SaveOutcome.saved: '저장했어요',
      SaveOutcome.shared: '공유했어요',
      SaveOutcome.downloaded: '내려받기를 시작했어요',
      null: null, // 저장 위치 고르기를 취소
    };
    cases.forEach((outcome, message) {
      testWidgets('$outcome', (tester) async {
        Uint8List? got;
        await pump(tester, saver: (bytes, name) async {
          got = bytes;
          return outcome;
        });
        await shootAll(tester);
        await tap(tester, find.text('사진 저장'));
        await tester.pump();
        await tester.pump();
        expect(got, shownStrip(tester));
        for (final m in cases.values.whereType<String>()) {
          expect(find.text(m), m == message ? findsOneWidget : findsNothing);
        }
        expect(find.text('저장하지 못했어요. 다시 눌러 주세요.'), findsNothing);
      });
    });

    testWidgets('저장이 실패하면 다시 누르라고 안내한다', (tester) async {
      await pump(tester, saver: (bytes, name) async => throw StateError('x'));
      await shootAll(tester);
      await tap(tester, find.text('사진 저장'));
      await tester.pump();
      await tester.pump();
      expect(find.text('저장하지 못했어요. 다시 눌러 주세요.'), findsOneWidget);
    });
  });

  testWidgets('다시 찍으면 마지막에 고른 배경지로 새 결과를 만든다', (tester) async {
    await pump(tester);
    await shootAll(tester);
    await tapFrame(tester, BoothPattern.trees);
    await tester.pump();
    await tester.pump();
    final before = composed.length;
    await tap(tester, find.text('다시 찍기'));
    await tester.pump();
    await tester.pump();
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
    expect(composed.length, before + 1, reason: '다시 찍은 사진으로 새로 합성했다');
    expect(composed.last.pattern, BoothPattern.trees);
    expect(tester.getSemantics(frameThumb(BoothPattern.trees)),
        isSemantics(isSelected: true));
  });

  testWidgets('다시 찍기는 카메라를 새로 켜고 여덟 장을 처음부터 찍는다', (tester) async {
    await pump(tester);
    await startCapture(tester);
    await tap(tester, shutter);
    await tester.pump();
    await shootRemaining(tester);
    await pickAndFinish(tester);
    await tap(tester, find.text('다시 찍기'));
    await tester.pump();
    await tester.pump();
    expect(cameras, hasLength(2));
    expect(cameras.last.initialized, isTrue);
    expect(shutter, findsOneWidget);
    expect(find.text('0 / 8'), findsOneWidget);
  });

  group('필터', () {
    ColorFilter? filterAround(WidgetTester tester, Finder f) {
      final cf = find.ancestor(of: f, matching: find.byType(ColorFiltered));
      if (cf.evaluate().isEmpty) return null;
      return tester.widget<ColorFiltered>(cf.first).colorFilter;
    }

    testWidgets('촬영 화면에서 고른 필터가 미리보기·정지 화면·합성에 같이 들어간다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      expect(cameras.single.lastFilter, PhotoFilter.original);
      for (final f in PhotoFilter.values) {
        expect(find.byKey(Key('photobooth-filter-${f.name}')), findsOneWidget);
      }
      await tap(tester, find.byKey(const Key('photobooth-filter-mono')));
      await tester.pump();
      expect(cameras.single.lastFilter, PhotoFilter.mono);

      await tap(tester, shutter);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(filterAround(tester, find.byKey(const Key('photobooth-freeze'))),
          PhotoFilter.mono.colorFilter);
      await tester.pump(PhotoboothPage.freezeDuration);
      await shootRemaining(tester, done: 1);
      await pickAndFinish(tester);
      expect(composed.single.style.filter, PhotoFilter.mono);
    });

    testWidgets('결과 화면에서 필터를 바꾸면 같은 사진으로 다시 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(composed.single.style.filter, PhotoFilter.original);
      await tap(tester, find.byKey(const Key('photobooth-filter-winter')));
      await tester.pump();
      await tester.pump();
      expect(composed, hasLength(2));
      expect(composed.last.style.filter, PhotoFilter.winter);
      expect(composed.last.shots, composed.first.shots);
      expect(composed.last.pattern, composed.first.pattern);
      expect(shownStrip(tester).last, 2);
    });

    testWidgets('필터를 빠르게 바꾸면 마지막 것만 남고, 실패하면 이전 필터로 되돌린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      composeHolds = [];
      await tap(tester, find.byKey(const Key('photobooth-filter-candle')));
      await tester.pump();
      await tap(tester, find.byKey(const Key('photobooth-filter-winter')));
      await tester.pump();
      final winter = Uint8List.fromList([..._png, 91]);
      composeHolds![1].complete(winter);
      await tester.pump();
      composeHolds![0].complete(Uint8List.fromList([..._png, 90]));
      await tester.pump();
      expect(shownStrip(tester), winter);

      await tap(tester, find.byKey(const Key('photobooth-filter-mono')));
      await tester.pump();
      composeHolds![2].completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      expect(shownStrip(tester), winter);
      expect(find.text('필터를 바꾸지 못했어요. 다시 골라 주세요.'), findsOneWidget);
      composeHolds = null;
      await tap(tester, find.byKey(const Key('photobooth-filter-mono')));
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.filter, PhotoFilter.mono,
          reason: '선택이 겨울로 돌아가 있어 흑백을 다시 누르면 다시 합성한다');
    });
  });

  group('새해 효과(반짝이가 기본, 눈도 고를 수 있다)', () {
    Finder previewEffect(BoothEffect e) =>
        find.byKey(Key('photobooth-effect-${e.name}'));
    Finder stripEffect(BoothEffect e) =>
        find.byKey(Key('photobooth-strip-effect-${e.name}'));
    BoothEffect? overlay(WidgetTester tester) {
      final f = find.byType(EffectOverlay);
      return f.evaluate().isEmpty ? null : tester.widget<EffectOverlay>(f).effect;
    }

    testWidgets('촬영 미리보기에 기본으로 반짝이가 내리고, 눈으로 바꾸거나 끌 수 있다', (tester) async {
      await pump(tester);
      await startCapture(tester);
      expect(overlay(tester), BoothEffect.sparkle);
      expect(find.byType(EffectOverlay), findsOneWidget);
      await tap(tester, previewEffect(BoothEffect.snow));
      await tester.pump();
      expect(overlay(tester), BoothEffect.snow);
      await tap(tester, previewEffect(BoothEffect.snow));
      await tester.pump();
      expect(overlay(tester), isNull, reason: '고른 효과를 다시 누르면 끈다');
      await tap(tester, previewEffect(BoothEffect.sparkle));
      await tester.pump();
      expect(overlay(tester), BoothEffect.sparkle);
    });

    testWidgets('결과에도 반짝이를 뿌리고, 눈으로 바꾸거나 꺼도 같은 시드로 다시 합성한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      expect(composed.single.style.effectSeed, 4242);
      expect(composed.single.style.effect, BoothEffect.sparkle);
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.effect, BoothEffect.snow);
      expect(composed.last.style.effectSeed, 4242);
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.effectSeed, isNull);
      expect(composed.last.shots, composed.first.shots);
      await tap(tester, stripEffect(BoothEffect.sparkle));
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.effect, BoothEffect.sparkle);
      expect(composed.last.style.effectSeed, 4242);
      // 다른 꾸미기를 바꿔도 효과와 시드는 그대로다.
      await tapFrame(tester, BoothPattern.candy);
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.effect, BoothEffect.sparkle);
      expect(composed.last.style.effectSeed, 4242);
    });

    testWidgets('결과는 처음엔 미리보기 효과를 따른다(끄면 없음, 눈이면 눈)', (tester) async {
      await pump(tester);
      await startCapture(tester);
      await tap(tester, previewEffect(BoothEffect.sparkle));
      await tester.pump();
      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
      await pickAndFinish(tester);
      expect(composed.single.style.effectSeed, isNull);

      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await tester.pump();
      await tap(tester, previewEffect(BoothEffect.snow));
      await tester.pump();
      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
      await pickAndFinish(tester);
      expect(composed.last.style.effect, BoothEffect.snow);
      expect(composed.last.style.effectSeed, 4242);
    });

    testWidgets('효과를 바꾼 합성이 실패하면 앞 효과로 되돌리고 알린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      composeHolds = [];
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      composeHolds!.single.completeError(StateError('x'));
      await tester.pump();
      await tester.pump();
      expect(find.text('효과를 바꾸지 못했어요. 다시 눌러 주세요.'), findsOneWidget);
      composeHolds = null;
      // 선택이 반짝이로 돌아가 있어 눈을 다시 누르면 다시 합성한다.
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.effect, BoothEffect.snow);
    });

    testWidgets('효과를 끈 합성이 실패하면 켜져 있던 효과로 되돌린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      await tester.pump();
      composeHolds = [];
      await tap(tester, stripEffect(BoothEffect.snow));
      await tester.pump();
      expect(composeHolds!.single, isNotNull);
      expect(composed.last.style.effectSeed, isNull);
      composeHolds!.single.completeError(StateError('x'));
      await tester.pump();
      await tester.pump();
      expect(find.text('효과를 바꾸지 못했어요. 다시 눌러 주세요.'), findsOneWidget);
      expect(tester.widget<EffectToggle>(stripEffect(BoothEffect.snow)).on,
          isTrue,
          reason: '눈이 다시 켜져 있다');
    });
  });

  group('스티커', () {
    final canvas = find.byKey(const Key('photobooth-sticker-canvas'));
    Finder palette(StickerKind k) =>
        find.byKey(Key('photobooth-sticker-${k.name}'));
    final deleteButton = find.byKey(const Key('photobooth-sticker-delete'));
    final handle = find.byKey(const Key('photobooth-sticker-handle'));
    const debounce = Duration(milliseconds: 700);

    BoothPrimaryButton saveButton(WidgetTester tester) => tester
        .widget<BoothPrimaryButton>(find.byKey(const Key('photobooth-save')));

    /// 캔버스가 보여 주는 출력 좌표(기본 형식 스토리 1080x1920)의 점을 화면 좌표로.
    /// 캔버스는 캔버스 전체(또는 크게 보기에서는 칸 하나)를 보여 준다.
    const format = StripFormat.story;
    Offset onScreen(WidgetTester tester, Offset point, {Rect? region}) {
      region ??= Offset.zero & format.size;
      final r = tester.getRect(canvas);
      final k = r.width / region.width;
      return r.topLeft + (point - region.topLeft) * k;
    }

    Offset stickerCenter(WidgetTester tester, PlacedSticker s,
            {Rect? region}) =>
        onScreen(tester, s.centerIn(format.cellRect(s.cell)), region: region);

    testWidgets('새해 스티커·별·하트가 앞에 보이고, 크리스마스 스티커는 지난 시즌 묶음을 펴면 붙일 수 있다',
        (tester) async {
      await pump(tester);
      await shootAll(tester);
      for (final k in StickerKind.current) {
        expect(palette(k), findsOneWidget, reason: k.label);
      }
      for (final k in StickerKind.past) {
        expect(palette(k), findsNothing, reason: '${k.label}은 접혀 있다');
      }
      expect(tester.widget<PastSeasonToggle>(pastStickers).expanded, isFalse);
      // 내 이미지 버튼은 지금 시즌 스티커 바로 뒤, 지난 시즌 묶음보다 앞.
      final mine = find.byKey(const Key('photobooth-sticker-my-image'));
      expect(tester.getRect(pastStickers).top,
          greaterThanOrEqualTo(tester.getRect(mine).bottom - 1));

      await tap(tester, palette(StickerKind.luckyPouch));
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers.single.kind, StickerKind.luckyPouch);

      await showPast(tester, pastStickers);
      for (final k in StickerKind.past) {
        expect(palette(k), findsOneWidget, reason: k.label);
      }
      await tap(tester, palette(StickerKind.santaHat));
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers.map((s) => s.kind),
          [StickerKind.luckyPouch, StickerKind.santaHat]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('스티커를 누르면 첫 칸 가운데에 놓이고, 저장본에만 그려 넣는다', (tester) async {
      Uint8List? saved;
      await pump(tester, saver: (b, n) async {
        saved = b;
        return SaveOutcome.saved;
      });
      await shootAll(tester);
      final base = shownStrip(tester);
      await tap(tester, palette(StickerKind.rudolphNose));
      await tester.pump();
      expect(saveButton(tester).onPressed, isNull, reason: '저장본에 넣기 전');
      await tester.pump(debounce);
      await tester.pump();
      expect(composed, hasLength(2));
      final s = composed.last.style.stickers.single;
      expect(s.kind, StickerKind.rudolphNose);
      expect(s.cell, 0);
      expect(s.center, const Offset(0.5, 0.5));
      expect(composed.last.shots, composed.first.shots);
      // 화면은 스티커 없는 바탕 위에 스티커를 따로 그려 움직이고, 저장은 스티커가 들어간 PNG.
      expect(shownStrip(tester), base);
      await tap(tester, find.text('사진 저장'));
      await tester.pump();
      await tester.pump();
      expect(saved, Uint8List.fromList([..._png, 2]));
    });

    testWidgets('끌어서 옮기고, 지우면 다시 합성하지 않고 바탕으로 돌아간다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.star));
      await tester.pump(debounce);
      await tester.pump();
      final placed = composed.last.style.stickers.single;
      await tester.dragFrom(
          stickerCenter(tester, placed), const Offset(24, 10));
      await tester.pump();
      expect(saveButton(tester).onPressed, isNull, reason: '옮긴 뒤 다시 합성 전');
      await tester.pump(debounce);
      await tester.pump();
      final moved = composed.last.style.stickers.single;
      expect(moved.cell, 0);
      expect(moved.center.dx, greaterThan(placed.center.dx));
      expect(moved.center.dy, greaterThan(placed.center.dy));
      expect(saveButton(tester).onPressed, isNotNull);

      final count = composed.length;
      await tap(tester, deleteButton);
      await tester.pump(debounce);
      await tester.pump();
      expect(composed, hasLength(count), reason: '스티커가 없으면 바탕이 곧 저장본');
      expect(deleteButton, findsNothing);
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('두 손가락으로 확대·회전한다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.santaHat));
      await tester.pump(debounce);
      await tester.pump();
      final before = composed.last.style.stickers.single;
      final c = stickerCenter(tester, before);
      final a = await tester.startGesture(c - const Offset(10, 0));
      final b = await tester.startGesture(c + const Offset(10, 0), pointer: 7);
      await tester.pump();
      // 두 손가락 사이를 세 배로 벌리면서 90도 돌린다(20px → 60px).
      for (var i = 1; i <= 10; i++) {
        final t = i / 10 * math.pi / 2;
        final r = 10 + 20 * i / 10;
        final v = Offset(math.cos(t) * r, math.sin(t) * r);
        await b.moveTo(c + v);
        await a.moveTo(c - v);
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pump(debounce);
      await tester.pump();
      final after = composed.last.style.stickers.single;
      expect(after.width, greaterThan(before.width * 1.3));
      expect(after.rotation.abs(), greaterThan(0.5));
    });

    testWidgets('모서리 손잡이를 끌면 크기와 각도가 바뀐다(마우스·펜)', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.antlers));
      await tester.pump(debounce);
      await tester.pump();
      final before = composed.last.style.stickers.single;
      final h = tester.getCenter(handle);
      final c = stickerCenter(tester, before);
      await tester.dragFrom(h, (h - c) * 0.6);
      await tester.pump(debounce);
      await tester.pump();
      final after = composed.last.style.stickers.single;
      expect(after.width, greaterThan(before.width * 1.3));
    });

    testWidgets('배경지·필터를 바꿔 다시 합성해도 스티커는 같은 칸 같은 자리에 남는다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.ribbon));
      await tester.pump(debounce);
      await tester.pump();
      final placed = composed.last.style.stickers;
      await tapFrame(tester, BoothPattern.candy);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final base = composed[composed.length - 2];
      expect(base.style.stickers, isEmpty, reason: '화면용 바탕');
      expect(base.pattern, BoothPattern.candy);
      expect(composed.last.pattern, BoothPattern.candy);
      expect(composed.last.style.stickers, placed);
    });

    testWidgets('스티커가 있어도 바뀐 것이 없으면 저장본을 다시 만들지 않는다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.star));
      await tester.pump(debounce);
      await tester.pump();
      composeHolds = [];
      await tapFrame(tester, BoothPattern.candy);
      await tester.pump();
      await tapFrame(tester, BoothPattern.fireworks);
      await tester.pump();
      expect(composeHolds, hasLength(1));
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('스티커 합성이 실패하면 스티커를 저장본과 같은 상태로 되돌린다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      composeHolds = [];
      await tap(tester, palette(StickerKind.star));
      await tester.pump(debounce);
      composeHolds!.single.completeError(StateError('x'));
      await tester.pump();
      await tester.pump();
      expect(find.text('스티커를 바꾸지 못했어요. 다시 해 주세요.'), findsOneWidget);
      expect(deleteButton, findsNothing);
      expect(saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('다시 찍으면 스티커를 비운다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, palette(StickerKind.star));
      await tester.pump(debounce);
      await tester.pump();
      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await tester.pump();
      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
      await pickAndFinish(tester);
      expect(composed.last.style.stickers, isEmpty);
    });

    testWidgets('폰에서는 칸 하나를 크게 보고 붙일 수 있다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      await tap(tester, find.byKey(const Key('photobooth-sticker-zoom')));
      await tester.pump();
      final r = tester.getRect(canvas);
      expect(r.width, greaterThan(300));
      expect(r.width / r.height, closeTo(4 / 3, 0.02));
      await tap(tester, find.byKey(const Key('photobooth-zoom-cell-2')));
      await tester.pump();
      await tap(tester, palette(StickerKind.rudolphNose));
      await tester.pump(debounce);
      await tester.pump();
      final s = composed.last.style.stickers.single;
      expect(s.cell, 2);
      final region = format.cellRect(2);
      await tester.dragFrom(
          stickerCenter(tester, s, region: region), const Offset(-60, 0));
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers.single.center.dx, lessThan(0.4));
      await tap(tester, find.text('다 붙였어요'));
      await tester.pump();
      expect(resultStrip, findsOneWidget);
    });

    group('얼굴에 맞춰 자동으로 놓기', () {
      // 400x300(칸과 같은 4:3) 원본에서 (100,75) 100x100 얼굴.
      const face = Rect.fromLTWH(100, 75, 100, 100);
      DetectedFaces? oneFaceOnEven(int i) =>
          DetectedFaces(const Size(400, 300), i.isEven ? [face] : const []);

      testWidgets('찾은 얼굴마다 붙이고, 인식은 처음 누를 때 한 번만 한다', (tester) async {
        final finder = _FakeFaces(oneFaceOnEven);
        await pump(tester, faces: finder);
        await shootAll(tester);
        expect(finder.calls, 0, reason: '결과가 떠도 모델을 미리 부르지 않는다');
        await tap(tester, palette(StickerKind.rudolphNose));
        await tester.pump();
        await tester.pump();
        await tester.pump(debounce);
        await tester.pump();
        expect(finder.calls, 4);
        final stickers = composed.last.style.stickers;
        expect(stickers.map((s) => s.cell), [0, 2]);
        // Android 경로(거울 합성)라 얼굴 x(0.25~0.5)가 0.5~0.75로 뒤집힌다.
        expect(stickers.first.center.dx, closeTo(0.625, 0.02));
        expect(find.text('얼굴 2곳에 붙였어요. 끌어서 옮길 수 있어요.'), findsOneWidget);

        await tap(tester, palette(StickerKind.santaHat));
        await tester.pump();
        await tester.pump();
        expect(finder.calls, 4, reason: '같은 사진은 다시 인식하지 않는다');
      });

      testWidgets('인식이 실패했으면 다음에 누를 때 다시 찾는다(모델 받기 실패 등)', (tester) async {
        final finder = _FakeFaces((i) => i < 4 ? null : oneFaceOnEven(i));
        await pump(tester, faces: finder);
        await shootAll(tester);
        await tap(tester, palette(StickerKind.star));
        await tester.pump();
        await tester.pump();
        await tester.pump(debounce);
        await tester.pump();
        expect(
            composed.last.style.stickers.single.center, const Offset(0.5, 0.5));
        await tap(tester, palette(StickerKind.rudolphNose));
        await tester.pump();
        await tester.pump();
        await tester.pump(debounce);
        await tester.pump();
        expect(finder.calls, 8);
        expect(composed.last.style.stickers, hasLength(3));
      });

      testWidgets('얼굴을 못 찾거나 인식기가 실패하면 칸 가운데에 놓는다', (tester) async {
        await pump(tester, faces: _FakeFaces((i) => null));
        await shootAll(tester);
        await tap(tester, palette(StickerKind.star));
        await tester.pump();
        await tester.pump();
        await tester.pump(debounce);
        await tester.pump();
        final s = composed.last.style.stickers.single;
        expect(s.center, const Offset(0.5, 0.5));
        expect(find.text('얼굴을 찾지 못해 가운데에 놓았어요. 끌어서 옮겨 주세요.'), findsOneWidget);
      });

      testWidgets('얼굴에 맞추기를 끄면 인식하지 않고 가운데에 놓는다', (tester) async {
        final finder = _FakeFaces(oneFaceOnEven);
        await pump(tester, faces: finder);
        await shootAll(tester);
        await tap(tester, find.byKey(const Key('photobooth-sticker-auto')));
        await tester.pump();
        await tap(tester, palette(StickerKind.star));
        await tester.pump(debounce);
        await tester.pump();
        expect(finder.calls, 0);
        expect(
            composed.last.style.stickers.single.center, const Offset(0.5, 0.5));
      });

      testWidgets('인식이 끝나기 전에 다시 찍으면 늦게 온 결과로 스티커를 붙이지 않는다', (tester) async {
        final finder = _FakeFaces(oneFaceOnEven)..hold = Completer<void>();
        await pump(tester, faces: finder);
        await shootAll(tester);
        await tap(tester, palette(StickerKind.rudolphNose));
        await tester.pump();
        expect(find.text('얼굴 찾는 중'), findsOneWidget);
        expect(saveButton(tester).onPressed, isNotNull,
            reason: '인식을 기다리는 동안에도 지금 결과는 저장할 수 있다');
        await tap(tester, find.text('다시 찍기'));
        await tester.pump();
        finder.hold!.complete();
        await tester.pump();
        await tester.pump(debounce);
        expect(composed, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    });
  });

  for (final dark in [false, true]) {
    testWidgets(
        '폰 세로(390x664, ${dark ? '다크' : '라이트'})에서 넘치지 않고 결과 스트립이 한 화면에 보인다',
        (tester) async {
      // iPhone Safari 주소창·툴바를 뺀 정도의 높이.
      await pump(tester,
          size: const Size(390, 664),
          theme: dark ? AppTheme.dark : AppTheme.light);
      await startCapture(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('10초')).bottom, lessThanOrEqualTo(664),
          reason: '타이머도 스크롤 없이 보인다');
      final preview = tester.getRect(find.byKey(const Key('fake-preview')));
      expect(preview.width / preview.height, closeTo(4 / 3, 0.01));
      expect(preview.width, greaterThan(300));
      expect(tester.getRect(shutter).bottom, lessThanOrEqualTo(664));

      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
      await pickAndFinish(tester);
      expect(tester.takeException(), isNull);
      final strip = tester.getRect(find.byKey(const Key('photobooth-result')));
      expect(strip.top, greaterThanOrEqualTo(0));
      expect(strip.bottom, lessThanOrEqualTo(664));
      expect(strip.height / strip.width, closeTo(1920 / 1080, 0.01),
          reason: '기본 형식(스토리 9:16) 그대로');
      expect(tester.getRect(find.text('사진 저장')).bottom, lessThanOrEqualTo(664));
    });
  }

  group('내 이미지(스티커·배경지)', () {
    final myImageButton = find.byKey(const Key('photobooth-sticker-my-image'));
    Finder thumb(int i) => find.byKey(Key('photobooth-my-image-$i'));
    final deleteButton = find.byKey(const Key('photobooth-sticker-delete'));
    const debounce = Duration(milliseconds: 700);

    late List<ui.Image> made;
    late List<int> maxSides;
    late bool decodeFails;
    Completer<void>? decodeHold;

    setUp(() {
      made = [];
      maxSides = [];
      decodeFails = false;
      decodeHold = null;
    });

    /// 도형을 그린 테스트 이미지를 디코드 결과로 돌려준다(실제 디코드는 user_images_test).
    /// 이미지는 위젯 테스트 시계 밖에서 미리 만들어 둔다.
    Future<UserImageDecoder> fakeDecoder(WidgetTester tester) async {
      final pool = (await tester.runAsync(() async => [
            for (var i = 0; i < 10; i++)
              await createTestImage(width: 60, height: 40, cache: false)
          ]))!;
      addTearDown(() {
        for (final i in pool) {
          if (!made.contains(i)) i.dispose();
        }
      });
      return (bytes, maxSide) async {
        maxSides.add(maxSide);
        if (decodeHold != null) await decodeHold!.future;
        if (decodeFails) throw Exception('codec');
        final img = pool[made.length];
        made.add(img);
        return img;
      };
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    Future<void> pickMine(WidgetTester tester) async {
      await tester.ensureVisible(myImageButton);
      await tap(tester, myImageButton);
      await settle(tester);
    }

    testWidgets('기기에서 고른 이미지 한 장을 스티커로 붙이고, 배경지를 바꿔도 같은 자리·같은 이미지',
        (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await pickMine(tester);
      expect(picker.lastAllowMultiple, isFalse);
      expect(picker.lastWithData, isFalse, reason: '스트림으로 상한까지만 읽는다');
      expect(picker.lastWithReadStream, isTrue);
      expect(picker.clearCount, 1, reason: '임시 사본을 지운다');
      expect(maxSides, [userImageMaxSide]);
      await tester.pump(debounce);
      await tester.pump();
      final s = composed.last.style.stickers.single;
      expect(s.kind, StickerKind.myImage);
      expect(s.image, same(made.single));
      expect(s.cell, 0);
      expect(thumb(0), findsOneWidget, reason: '세션 썸네일로 남는다');

      await tapFrame(tester, BoothPattern.snowflake);
      await tester.pump();
      await tester.pump();
      expect(composed.last.pattern, BoothPattern.snowflake);
      expect(composed.last.style.stickers.single, s, reason: '같은 자리·같은 이미지');

      // 썸네일을 누르면 다시 고르지 않고 같은 이미지를 한 번 더 붙인다.
      await tester.ensureVisible(thumb(0));
      await tap(tester, thumb(0));
      await tester.pump(debounce);
      await tester.pump();
      expect(picker.pickCalls, 1);
      final both = composed.last.style.stickers;
      expect(both, hasLength(2));
      expect(both.every((x) => identical(x.image, made.single)), isTrue);
    });

    testWidgets('고르기를 취소하면 조용히 아무것도 하지 않는다', (tester) async {
      picker.cancel = true;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await pickMine(tester);
      expect(picker.pickCalls, 1);
      expect(maxSides, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(thumb(0), findsNothing);
      await tester.pump(debounce);
      expect(composed, hasLength(1));
    });

    testWidgets('HEIC·이미지가 아닌 파일·거대 화소·디코드 실패는 안내하고 붙이지 않는다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);

      Future<void> expectNotice(String text) async {
        await pickMine(tester);
        expect(find.text(text), findsOneWidget);
        expect(tester.takeException(), isNull);
        ScaffoldMessenger.of(tester.element(resultStrip)).clearSnackBars();
        await tester.pump();
      }

      picker.content =
          (i) => [0, 0, 0, 0x18, ...ascii.encode('ftypheic'), 0, 0, 0, 0];
      await expectNotice('JPG·PNG·WebP·GIF 사진만 쓸 수 있어요.');
      picker.content = (i) => utf8.encode('<html></html>');
      await expectNotice('JPG·PNG·WebP·GIF 사진만 쓸 수 있어요.');
      final bomb = Uint8List.fromList(_png);
      bomb.buffer.asByteData()
        ..setUint32(16, 20000)
        ..setUint32(20, 20000);
      picker.content = (i) => bomb;
      await expectNotice('해상도가 너무 큰 사진이에요. 5천만 화소 이하로 골라 주세요.');
      expect(maxSides, isEmpty, reason: '검증에서 걸리면 디코드하지 않는다');

      picker.content = (i) => [..._png, i];
      decodeFails = true;
      await expectNotice('이미지를 읽지 못했어요. 다른 이미지를 골라 주세요.');
      expect(picker.clearCount, 4, reason: '실패해도 임시 사본을 지운다');
      await tester.pump(debounce);
      expect(composed, hasLength(1), reason: '스티커를 붙이지 않았다');
      expect(thumb(0), findsNothing);
    });

    testWidgets('얼굴에 맞추기를 켜면 내 이미지도 얼굴 옆에 놓는다', (tester) async {
      picker.pickCount = 1;
      const face = Rect.fromLTWH(60, 75, 100, 100);
      final finder = _FakeFaces((i) =>
          DetectedFaces(const Size(400, 300), i == 1 ? [face] : const []));
      await pump(tester, faces: finder, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await pickMine(tester);
      await tester.pump(debounce);
      await tester.pump();
      final s = composed.last.style.stickers.single;
      expect(s.cell, 1);
      expect(s.image, same(made.single));
      expect(s.center, isNot(const Offset(0.5, 0.5)));
    });

    testWidgets('화면을 떠나면 고른 이미지를 모두 놓아준다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await pickMine(tester);
      await pickMine(tester);
      expect(made, hasLength(2));
      expect(made.any((i) => i.debugDisposed), isFalse);
      await tester.pumpWidget(const SizedBox());
      expect(made.every((i) => i.debugDisposed), isTrue);
    });

    testWidgets('세션 썸네일은 최근 8장까지, 넘치면 붙이지 않은 오래된 것부터 놓아준다', (tester) async {
      picker.pickCount = 1;
      await pump(tester,
          size: const Size(1366, 1024), decoder: await fakeDecoder(tester));
      await shootAll(tester);
      for (var i = 0; i < 9; i++) {
        await pickMine(tester);
        // 붙은 스티커를 바로 지워 '쓰지 않는 이미지'로 만든다.
        await tap(tester, deleteButton);
        await tester.pump(debounce);
        await tester.pump();
      }
      expect(made, hasLength(9));
      expect(thumb(7), findsOneWidget);
      expect(thumb(8), findsNothing);
      expect(made.first.debugDisposed, isTrue, reason: '가장 오래된 것');
      expect(made.skip(1).any((i) => i.debugDisposed), isFalse);
    });

    testWidgets('붙어 있는 이미지는 상한을 넘어도 놓아주지 않는다', (tester) async {
      picker.pickCount = 1;
      await pump(tester,
          size: const Size(1366, 1024), decoder: await fakeDecoder(tester));
      await shootAll(tester);
      for (var i = 0; i < 9; i++) {
        await pickMine(tester);
      }
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers, hasLength(9));
      expect(made.any((i) => i.debugDisposed), isFalse);
    });

    testWidgets('얼굴을 찾는 동안 다른 합성이 끝나 상한을 정리해도 붙이고 있는 이미지는 놓아주지 않는다',
        (tester) async {
      picker.pickCount = 1;
      // 인식이 늘 실패해 얼굴을 기억하지 않는다(누를 때마다 다시 찾는다).
      final finder = _FakeFaces((i) => null);
      await pump(tester,
          size: const Size(1366, 1024),
          faces: finder,
          decoder: await fakeDecoder(tester));
      await shootAll(tester);
      for (var i = 0; i < 8; i++) {
        await pickMine(tester);
      }
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers, hasLength(8));
      // 8장이 붙은 채 마지막 것을 옮겨 디바운스 합성을 걸어 두고, 9번째를 고른다.
      final last = composed.last.style.stickers.last;
      final r =
          tester.getRect(find.byKey(const Key('photobooth-sticker-canvas')));
      await tester.dragFrom(
          r.topLeft +
              last.centerIn(StripFormat.story.cellRect(last.cell)) *
                  (r.width / StripFormat.story.size.width),
          const Offset(40, 0));
      finder.hold = Completer<void>();
      final before = composed.length;
      await pickMine(tester);
      await tester.pump(debounce); // 옮긴 것을 넣는 합성이 끝나고 상한 정리
      await tester.pump();
      expect(composed.length, before + 1, reason: '옮긴 것을 넣는 합성이 끝났다');
      expect(made.last.debugDisposed, isFalse, reason: '붙이는 중인 이미지');
      finder.hold!.complete();
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pump(debounce);
      await tester.pump();
      expect(composed.last.style.stickers, hasLength(9));
      expect(made.any((i) => i.debugDisposed), isFalse);
    });

    testWidgets('다시 찍으면 스티커는 비우고 세션 썸네일은 남긴다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await pickMine(tester);
      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await shootAll(tester);
      expect(composed.last.style.stickers, isEmpty);
      expect(thumb(0), findsOneWidget);
      expect(made.single.debugDisposed, isFalse);
    });

    final mineFrame = find.byKey(const Key('photobooth-pattern-my-image'));
    Future<void> tapMineFrame(WidgetTester tester) async {
      await tester.ensureVisible(mineFrame);
      await tap(tester, mineFrame);
      await settle(tester);
    }

    testWidgets('크리스마스 배경지에서 내 이미지로 바꾸면 지난 시즌 묶음을 접을 수 있고, 되돌림이 실패하면 다시 펼친다',
        (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await tapFrame(tester, BoothPattern.nordic);
      await settle(tester);
      expect(tester.widget<PastSeasonToggle>(pastSeason).onTap, isNull,
          reason: '크리스마스 배경지를 고른 동안은 접지 않는다');
      await tapMineFrame(tester);
      expect(tester.widget<PastSeasonToggle>(pastSeason).onTap, isNotNull);
      await tap(tester, pastSeason);
      await tester.pump();
      expect(frameThumb(BoothPattern.nordic), findsNothing);

      // 노르딕으로 돌아갔다가, 내 이미지로 바꾸는 합성 중에 묶음을 접고 그 합성이
      // 실패하면 노르딕으로 되돌아가며 묶음이 다시 펼쳐진다(고른 값이 숨지 않는다).
      await tapFrame(tester, BoothPattern.nordic);
      await settle(tester);
      composeHolds = [];
      await tapMineFrame(tester);
      await tap(tester, pastSeason);
      await tester.pump();
      expect(frameThumb(BoothPattern.nordic), findsNothing);
      composeHolds!.single.completeError(StateError('x'));
      await settle(tester);
      expect(frameThumb(BoothPattern.nordic), findsOneWidget);
      expect(tester.getSemantics(frameThumb(BoothPattern.nordic)),
          isSemantics(isSelected: true));
      composeHolds = null;
      expect(tester.takeException(), isNull);
    });

    testWidgets('배경지 끝 "내 이미지"를 고르면 그 이미지로 다시 합성하고 필터·문구·스티커는 그대로',
        (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await tap(tester, find.byKey(const Key('photobooth-filter-winter')));
      await tap(tester, find.byKey(const Key('photobooth-sticker-star')));
      await tester.pump(debounce);
      await tester.pump();
      final star = composed.last.style.stickers.single;

      await tapMineFrame(tester);
      expect(maxSides, [decodeMaxSide], reason: '배경지는 스트립 크기에 맞춰 크게 디코드');
      expect(picker.clearCount, 1);
      final style = composed.last.style;
      expect(style.backdrop, same(made.single));
      expect(style.filter, PhotoFilter.winter);
      expect(style.stickers.single, star);
      expect(composed.last.shots, composed.first.shots);
      expect(tester.getSemantics(mineFrame), isSemantics(isSelected: true));
      expect(tester.getSemantics(frameThumb(BoothPattern.fireworks)),
          isSemantics(isSelected: false));
      expect(find.text('내 이미지'), findsWidgets);

      // 다른 배경지로 갔다가 돌아오면 다시 고르지 않고 같은 이미지를 쓴다.
      await tapFrame(tester, BoothPattern.snowflake);
      await tester.pump();
      await tester.pump();
      expect(composed.last.style.backdrop, isNull);
      expect(composed.last.pattern, BoothPattern.snowflake);
      await tapMineFrame(tester);
      expect(picker.pickCalls, 1);
      expect(composed.last.style.backdrop, same(made.single));
      expect(made.single.debugDisposed, isFalse);
    });

    testWidgets('고른 상태에서 다시 누르면 이미지를 바꾸고, 앞 이미지는 화면에서 내려간 뒤 놓아준다',
        (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await tapMineFrame(tester);
      await tapMineFrame(tester);
      expect(picker.pickCalls, 2);
      expect(composed.last.style.backdrop, same(made[1]));
      expect(made[0].debugDisposed, isTrue);
      expect(made[1].debugDisposed, isFalse);
    });

    testWidgets('처음 고르다 취소하거나 실패하면 배경지는 그대로다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      picker.cancel = true;
      await tapMineFrame(tester);
      expect(composed, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.getSemantics(frameThumb(BoothPattern.fireworks)),
          isSemantics(isSelected: true));
      picker.cancel = false;
      picker.content =
          (i) => [0, 0, 0, 0x18, ...ascii.encode('ftypheic'), 0, 0, 0, 0];
      await tapMineFrame(tester);
      expect(find.text('JPG·PNG·WebP·GIF 사진만 쓸 수 있어요.'), findsOneWidget);
      expect(composed, hasLength(1));
      expect(tester.getSemantics(mineFrame), isSemantics(isSelected: false));
    });

    testWidgets('다시 합성이 실패하면 앞 배경지로 되돌리고 알린다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      composeHolds = [];
      await tapMineFrame(tester);
      composeHolds!.single.completeError(StateError('decode'));
      await tester.pump();
      await tester.pump();
      expect(find.text('배경지를 바꾸지 못했어요. 다시 골라 주세요.'), findsOneWidget);
      expect(tester.getSemantics(frameThumb(BoothPattern.fireworks)),
          isSemantics(isSelected: true));
      expect(made.single.debugDisposed, isFalse, reason: '다시 누르면 고른 이미지를 쓴다');
      composeHolds = null;
      await tapMineFrame(tester);
      expect(picker.pickCalls, 1);
      expect(composed.last.style.backdrop, same(made.single));
    });

    testWidgets('내 이미지를 읽는 동안에는 다른 배경지를 누를 수 없다(끝난 뒤 선택이 뒤집히지 않게)',
        (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      decodeHold = Completer<void>();
      await tapMineFrame(tester);
      await tapFrame(tester, BoothPattern.snowflake);
      await tester.pump();
      expect(composed, hasLength(1), reason: '읽는 중에는 배경지를 바꾸지 않는다');
      decodeHold!.complete();
      await settle(tester);
      expect(composed.last.style.backdrop, same(made.single));
      expect(tester.getSemantics(mineFrame), isSemantics(isSelected: true));
    });

    testWidgets('다시 찍어도 고른 내 이미지 배경지로 새 결과를 만들고, 떠나면 놓아준다', (tester) async {
      picker.pickCount = 1;
      await pump(tester, decoder: await fakeDecoder(tester));
      await shootAll(tester);
      await tapMineFrame(tester);
      await tap(tester, find.text('다시 찍기'));
      await tester.pump();
      await shootAll(tester);
      expect(composed.last.style.backdrop, same(made.single));
      expect(tester.getSemantics(mineFrame), isSemantics(isSelected: true));
      await tester.pumpWidget(const SizedBox());
      expect(made.single.debugDisposed, isTrue);
    });
  });

  group('화면 크기별 배치', () {
    const tablets = [
      Size(1024, 1366), // iPad 세로
      Size(1366, 1024), // iPad 가로
      Size(800, 1280), // 갤럭시탭 세로
      Size(1280, 800), // 갤럭시탭 가로
      Size(600, 960), // 넓은 화면 문턱(세로)
      Size(950, 1100), // 정사각형에 가까운 분할 창
    ];
    const phones = [Size(390, 664), Size(390, 844)];

    Future<void> walk(WidgetTester tester, Size size,
        {required bool wide}) async {
      await pump(tester, size: size);
      await startCapture(tester);
      expect(tester.takeException(), isNull, reason: '$size 촬영');
      final timer = tester.getRect(find.text('10초'));
      expect(timer.bottom, lessThanOrEqualTo(size.height));
      expect(timer.right, lessThanOrEqualTo(size.width));
      final preview = tester.getRect(find.byKey(const Key('fake-preview')));
      final shutterRect = tester.getRect(shutter);
      expect(preview.width / preview.height, closeTo(4 / 3, 0.01),
          reason: '미리보기는 저장 칸과 같은 4:3');
      expect(shutterRect.bottom, lessThanOrEqualTo(size.height));
      expect(preview.right, lessThanOrEqualTo(size.width));
      final mono =
          tester.getRect(find.byKey(const Key('photobooth-filter-mono')));
      if (wide && size.width > size.height) {
        expect(shutterRect.left, greaterThanOrEqualTo(preview.right),
            reason: '$size: 셔터·설정은 미리보기 오른쪽');
        expect(preview.width, greaterThan(size.width * 0.45));
        expect(mono.left, greaterThanOrEqualTo(preview.right));
      } else if (wide) {
        // 세로 태블릿: 화면 폭 미리보기, 그 아래 설정(왼쪽)과 셔터(오른쪽).
        expect(preview.width, greaterThan(size.width * 0.85));
        expect(shutterRect.top, greaterThanOrEqualTo(preview.bottom));
        expect(mono.top, greaterThanOrEqualTo(preview.bottom));
        expect(shutterRect.left, greaterThanOrEqualTo(mono.right),
            reason: '$size: 설정 오른쪽에 셔터');
      } else {
        expect(shutterRect.top, greaterThanOrEqualTo(preview.bottom));
      }

      await tap(tester, shutter);
      await tester.pump();
      await shootRemaining(tester);
      // 고르기 화면: 넘침 없이 첫 줄 사진과 완성 버튼이 보인다.
      expect(tester.takeException(), isNull, reason: '$size 고르기');
      final firstTake = tester.getRect(takeTile(0));
      expect(firstTake.right, lessThanOrEqualTo(size.width));
      expect(firstTake.top, greaterThanOrEqualTo(0));
      expect(firstTake.width / firstTake.height, closeTo(4 / 3, 0.02));
      final done = tester.getRect(pickDone);
      expect(done.bottom, lessThanOrEqualTo(size.height), reason: '$size 완성');
      expect(done.right, lessThanOrEqualTo(size.width));
      await pickAndFinish(tester);
      expect(tester.takeException(), isNull, reason: '$size 결과');
      Rect previewRect() => tester.getRect(resultStrip);
      void previewFits(StripFormat f) {
        final r = previewRect();
        expect(r.top, greaterThanOrEqualTo(0), reason: '$size ${f.name}');
        expect(r.left, greaterThanOrEqualTo(0), reason: '$size ${f.name}');
        expect(r.bottom, lessThanOrEqualTo(size.height),
            reason: '$size ${f.name}');
        expect(r.right, lessThanOrEqualTo(size.width),
            reason: '$size ${f.name}');
        expect(r.width / r.height, closeTo(f.size.width / f.size.height, 0.01),
            reason: '$size: 미리보기 비율 = ${f.name} 저장본 비율');
      }

      previewFits(StripFormat.story);
      final strip = previewRect();
      final save = tester.getRect(find.text('사진 저장'));
      expect(save.bottom, lessThanOrEqualTo(size.height));
      final pattern = frameThumb(BoothPattern.values.first);
      // 패널 순서: 배경지 → 색 → 출력 형식 → 문구·메모 → 필터 → 스티커.
      final order = [
        pattern,
        find.byKey(const Key('photobooth-palette-midnight')),
        find.byKey(const Key('photobooth-format-story')),
        find.byKey(const Key('photobooth-caption')),
        find.byKey(const Key('photobooth-memo')),
        find.byKey(const Key('photobooth-filter-mono')),
        find.byKey(const Key('photobooth-sticker-star')),
      ].map(tester.getRect).toList();
      for (var i = 1; i < order.length; i++) {
        expect(order[i].top, greaterThanOrEqualTo(order[i - 1].bottom - 1),
            reason: '$size: 패널 $i번째가 앞 항목 아래');
      }
      if (isSideBySideResult(size)) {
        expect(order.first.left, greaterThanOrEqualTo(strip.right),
            reason: '$size: 편집 패널은 미리보기 오른쪽');
        expect(order.first.top, greaterThanOrEqualTo(0));
        expect(save.left, greaterThanOrEqualTo(strip.right));
        expect(strip.height, greaterThan(size.height * 0.55));
        expect(find.byKey(const Key('photobooth-sticker-zoom')), findsNothing,
            reason: '큰 화면은 미리보기에서 바로 붙인다');
      } else {
        expect(order.first.top, greaterThanOrEqualTo(strip.bottom),
            reason: '$size: 편집 패널은 미리보기 아래');
        expect(save.top, greaterThanOrEqualTo(strip.bottom));
        if (wide) {
          expect(strip.height, greaterThan(size.height * 0.4),
              reason: '$size: 좁은 세로 태블릿은 위아래로 놓고 미리보기를 크게');
        }
      }
      final mine = find.byKey(const Key('photobooth-sticker-my-image'));
      await tester.ensureVisible(mine);
      await tester.pump();
      expect(tester.getRect(mine).right, lessThanOrEqualTo(size.width),
          reason: '$size: 내 이미지 스티커 버튼');
      final mineFrame = find.byKey(const Key('photobooth-pattern-my-image'));
      await tester.ensureVisible(mineFrame);
      await tester.pump();
      expect(tester.getRect(mineFrame).right, lessThanOrEqualTo(size.width),
          reason: '$size: 내 이미지 배경지');
      // 배경지 타일: 접힌 상태는 새해 6개 + 내 이미지 2줄 이내, 편 상태는 17개가
      // 서로 겹치지 않고 누르기 쉬운 크기이며 화면 밖으로 넘치지 않는다.
      List<Rect> tiles() => [
            for (final p in BoothPattern.values)
              if (frameThumb(p).evaluate().isNotEmpty)
                tester.getRect(frameThumb(p)),
            tester.getRect(mineFrame),
          ];
      void checkTiles(List<Rect> ts) {
        for (var i = 0; i < ts.length; i++) {
          final t = ts[i];
          expect(t.width, greaterThanOrEqualTo(48), reason: '$size 타일 $i 폭');
          expect(t.height, greaterThanOrEqualTo(40), reason: '$size 타일 $i 높이');
          expect(t.right, lessThanOrEqualTo(size.width), reason: '$size 타일 $i');
          for (var j = 0; j < i; j++) {
            expect(t.overlaps(ts[j]), isFalse, reason: '$size 타일 $i·$j 겹침');
          }
        }
      }

      final folded = tiles();
      expect(folded, hasLength(7));
      checkTiles(folded);
      expect(folded.map((t) => t.top.round()).toSet().length,
          lessThanOrEqualTo(2),
          reason: '$size 배경지 줄 수');
      await showPast(tester, pastSeason);
      final open = tiles();
      expect(open, hasLength(17));
      checkTiles(open);
      await showPast(tester, pastStickers);
      for (final k in StickerKind.presets) {
        final f = find.byKey(Key('photobooth-sticker-${k.name}'));
        expect(tester.getRect(f).right, lessThanOrEqualTo(size.width),
            reason: '$size 스티커 ${k.label}');
      }
      expect(tester.takeException(), isNull);
      // 형식을 바꾸면 미리보기도 그 비율로 바뀌고 화면 안에 남는다.
      for (final f in [StripFormat.strip, StripFormat.twin]) {
        await tap(tester, find.byKey(Key('photobooth-format-${f.name}')));
        await tester.pump();
        await tester.pump();
        expect(composed.last.style.format, f);
        previewFits(f);
      }
      expect(tester.getRect(find.text('사진 저장')).bottom,
          lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
    }

    for (final size in tablets) {
      testWidgets('태블릿 ${size.width.toInt()}x${size.height.toInt()}: 배치, 넘침 없음',
          (tester) => walk(tester, size, wide: true));
    }
    for (final size in phones) {
      testWidgets(
          '폰 ${size.width.toInt()}x${size.height.toInt()}: 위아래 배치, 넘침 없음',
          (tester) => walk(tester, size, wide: false));
    }

    testWidgets('태블릿에서는 큰 스트립 위에서 바로 스티커를 옮긴다', (tester) async {
      await pump(tester, size: const Size(1366, 1024));
      await shootAll(tester);
      await tap(tester, find.byKey(const Key('photobooth-sticker-star')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      final placed = composed.last.style.stickers.single;
      final r =
          tester.getRect(find.byKey(const Key('photobooth-sticker-canvas')));
      final format = composed.last.style.format;
      final k = r.width / format.size.width;
      final c = r.topLeft + placed.centerIn(format.cellRect(0)) * k;
      await tester.dragFrom(c, const Offset(-60, 40));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      final moved = composed.last.style.stickers.single;
      expect(moved.center.dx, lessThan(placed.center.dx));
      expect(moved.center.dy, greaterThan(placed.center.dy));
    });

    testWidgets('폰에서 키보드를 띄워도 결과 화면이 넘치지 않고 입력칸이 보인다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      expect(tester.takeException(), isNull);
      final caption = find.byKey(const Key('photobooth-caption'));
      await tester.ensureVisible(caption);
      await tester.pump();
      final r = tester.getRect(caption);
      expect(r.bottom, lessThanOrEqualTo(844 - 336));
      expect(r.height, greaterThan(40));
    });

    testWidgets('가로로 든 폰(844x390)에서도 결과 화면이 넘치지 않는다', (tester) async {
      await pump(tester);
      await shootAll(tester);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text('사진 저장')).bottom, lessThanOrEqualTo(390));
    });

    test('결과 좌우 배치: 폭 900 이상이거나 가로로 놓인 태블릿', () {
      expect(isSideBySideResult(const Size(1024, 1366)), isTrue);
      expect(isSideBySideResult(const Size(1280, 800)), isTrue);
      expect(isSideBySideResult(const Size(950, 1100)), isTrue);
      expect(isSideBySideResult(const Size(800, 1280)), isFalse);
      expect(isSideBySideResult(const Size(600, 960)), isFalse);
      expect(isSideBySideResult(const Size(390, 844)), isFalse);
    });

    test('넓은 화면 기준: 짧은 변 600 이상이거나 폭 900 이상', () {
      expect(isWideBooth(const Size(390, 844)), isFalse);
      expect(isWideBooth(const Size(844, 390)), isFalse);
      expect(isWideBooth(const Size(600, 960)), isTrue);
      expect(isWideBooth(const Size(932, 430)), isTrue);
    });
  });
}
