import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'photo_filter.dart';
import 'photo_input.dart';
import 'preview_filter.dart';
import 'strip_composer.dart';
import 'strip_saver.dart';
import 'strip_share.dart';
import 'temp_file.dart';

/// 포토부스가 쓰는 카메라. 위젯 테스트에서는 가짜로 바꾼다.
abstract class BoothCamera {
  /// 전면 카메라를 연다. 권한 거부·카메라 없음이면 던진다([cameraIssueOf]로 원인을 나눈다).
  Future<void> initialize();

  /// 놓인 상자를 가운데 잘라 꽉 채우는 셀카(거울) 미리보기. [filter]는 합성과 같은 색으로 입힌다.
  Widget buildPreview(PhotoFilter filter);

  /// 한 장 찍어 인코딩된 이미지 바이트를 돌려준다.
  Future<Uint8List> takePicture();

  /// 찍힌 사진이 이미 미리보기처럼 좌우 반전돼 있는지.
  /// camera_web은 전면 카메라 사진을 뒤집어 주고, Android는 원래 방향으로 준다.
  bool get capturesMirrored;

  Future<void> dispose();
}

/// 카메라를 못 켠 원인. 원인마다 사용자에게 할 일을 다르게 안내한다.
enum CameraIssue { permissionDenied, inUse, notFound, insecure, unknown }

/// 기기에 카메라가 하나도 없을 때 앱이 던지는 코드.
const cameraCodeNoCamera = 'cameraNotFound';

/// 웹이 https(보안 출처)가 아닐 때 앱이 던지는 코드. 이때 브라우저는
/// navigator.mediaDevices를 주지 않아 camera_web이 원인을 알 수 없는 오류를 낸다.
const cameraCodeInsecure = 'insecureContext';

/// [CameraException.code]·[PlatformException.code]로 원인을 나눈다.
/// 웹은 camera_web의 CameraErrorCode 문자열이나 DOMException 이름이 온다.
CameraIssue cameraIssueOf(Object error) {
  final code = switch (error) {
    CameraException e => e.code,
    PlatformException e => e.code,
    _ => null,
  };
  return switch (code) {
    'CameraAccessDenied' ||
    'CameraAccessDeniedWithoutPrompt' ||
    'CameraAccessRestricted' ||
    'cameraPermission' ||
    'NotAllowedError' ||
    'cameraSecurity' =>
      CameraIssue.permissionDenied,
    'cameraNotReadable' || 'NotReadableError' => CameraIssue.inUse,
    'cameraNotFound' ||
    'NotFoundError' ||
    'DevicesNotFoundError' =>
      CameraIssue.notFound,
    'cameraNotSupported' || cameraCodeInsecure => CameraIssue.insecure,
    _ => CameraIssue.unknown,
  };
}

/// 브라우저가 카메라를 막는 출처인지. localhost는 http여도 보안 출처로 본다.
bool isInsecureWebOrigin(Uri origin) =>
    origin.scheme != 'https' &&
    origin.host != 'localhost' &&
    origin.host != '127.0.0.1';

class PluginBoothCamera implements BoothCamera {
  CameraController? _controller;

  @override
  bool get capturesMirrored => kIsWeb;

  @override
  Future<void> initialize() async {
    if (kIsWeb && isInsecureWebOrigin(Uri.base)) {
      throw CameraException(cameraCodeInsecure, 'https가 아닌 주소');
    }
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw CameraException(cameraCodeNoCamera, '카메라 없음');
    final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first);
    final controller =
        CameraController(camera, ResolutionPreset.high, enableAudio: false);
    _controller = controller;
    await controller.initialize();
  }

  @override
  Widget buildPreview(PhotoFilter filter) {
    final controller = _controller!;
    // 웹: video 요소가 object-fit: cover로 상자를 채우고 전면 카메라는 플러그인이 뒤집는다.
    // 플랫폼 뷰라 ColorFiltered 대신 CSS 필터로 같은 색행렬을 입힌다.
    if (kIsWeb) {
      applyWebPreviewFilter(filter, owner: this);
      return SizedBox.expand(child: controller.buildPreview());
    }
    final colorFilter = filter.colorFilter;
    final preview = _nativePreview(controller);
    return colorFilter == null
        ? preview
        : ColorFiltered(colorFilter: colorFilter, child: preview);
  }

  Widget _nativePreview(CameraController controller) {
    // Android: CameraPreview가 세로 비율로 돌려 주므로 그 비율 그대로 상자에 cover로 맞춘다.
    final size = controller.value.previewSize ?? const Size(1280, 720);
    return Builder(builder: (context) {
      // 폰을 눕히면 CameraPreview도 가로 비율이 되므로 상자도 같이 돌린다.
      // CameraPreview가 쓰는 기기 방향과 같은 기준으로 정한다.
      final o = controller.value.deviceOrientation;
      final portrait = o == DeviceOrientation.portraitUp ||
          o == DeviceOrientation.portraitDown;
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: portrait ? size.shortestSide : size.longestSide,
            height: portrait ? size.longestSide : size.shortestSide,
            child: CameraPreview(controller),
          ),
        ),
      );
    });
  }

  @override
  Future<Uint8List> takePicture() async {
    final file = await _controller!.takePicture();
    try {
      return await file.readAsBytes();
    } finally {
      // Android CameraX는 찍은 사진을 앱 캐시의 임시 JPEG로 넘기고 지우지 않는다.
      if (!kIsWeb) await deleteTempFile(file.path);
    }
  }

  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (kIsWeb) clearWebPreviewFilter(this);
    await controller?.dispose();
  }
}

final boothCameraFactoryProvider =
    Provider<BoothCamera Function()>((ref) => PluginBoothCamera.new);

typedef StripComposer = Future<Uint8List> Function(
    List<Uint8List> shots, StripStyle style, DateTime date,
    {required bool mirror});

final stripComposerProvider =
    Provider<StripComposer>((ref) => composeStripFromBytes);

/// 결과 PNG 저장. 웹은 공유 시트 우선·내려받기 대체, Android는 파일 저장.
final stripSaverProvider = Provider<StripSaver>((ref) => saveStripPng);

final photoboothNowProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// 결과마다 하나씩 뽑는 꾸미기 시드(눈 배치). 테스트에서 고정한다.
final photoboothSeedProvider =
    Provider<int Function()>((ref) => () => math.Random().nextInt(1 << 31));

/// 인코딩된 사진 네 장을 디코드해 합성한다. 디코드 전에 헤더로 형식과 해상도를
/// 확인하고([checkPhoto]), 큰 원본은 긴 변을 [decodeMaxSide]로 줄여 디코드한다.
Future<Uint8List> composeStripFromBytes(
    List<Uint8List> shots, StripStyle style, DateTime date,
    {required bool mirror}) async {
  final targets = [for (final bytes in shots) decodeTarget(checkPhoto(bytes))];
  // 첫 await 전에 내 이미지를 clone한다(합성 도중 화면이 원본을 놓아줄 수 있다).
  style = style.withClonedImages();
  final images = <ui.Image>[];
  try {
    for (var i = 0; i < shots.length; i++) {
      final codec = await ui.instantiateImageCodec(shots[i],
          targetWidth: targets[i].width,
          targetHeight: targets[i].height,
          allowUpscaling: false);
      images.add((await codec.getNextFrame()).image);
      codec.dispose();
    }
    return await composeStrip(images, style.frame, date,
        mirror: mirror,
        fontFamily: await _stripFont(),
        caption: style.caption,
        filter: style.filter,
        snowSeed: style.snowSeed,
        stickers: style.stickers,
        backdrop: style.backdrop);
  } finally {
    for (final i in images) {
      i.dispose();
    }
    style.disposeImages();
  }
}

Future<String?> _stripFont() async {
  try {
    final style = GoogleFonts.notoSansKr(fontWeight: FontWeight.w700);
    await GoogleFonts.pendingFonts([style]);
    return style.fontFamily;
  } catch (_) {
    return null; // 폰트를 못 불러오면 기본 글꼴로 그린다.
  }
}
