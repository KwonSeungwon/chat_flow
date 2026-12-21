import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'photo_input.dart';
import 'strip_composer.dart';
import 'temp_file.dart';

/// 포토부스가 쓰는 카메라. 위젯 테스트에서는 가짜로 바꾼다.
abstract class BoothCamera {
  /// 전면 카메라를 연다. 권한 거부·카메라 없음이면 던진다.
  Future<void> initialize();

  /// 놓인 상자를 가운데 잘라 꽉 채우는 셀카(거울) 미리보기.
  Widget buildPreview();

  /// 한 장 찍어 인코딩된 이미지 바이트를 돌려준다.
  Future<Uint8List> takePicture();

  /// 찍힌 사진이 이미 미리보기처럼 좌우 반전돼 있는지.
  /// camera_web은 전면 카메라 사진을 뒤집어 주고, Android는 원래 방향으로 준다.
  bool get capturesMirrored;

  Future<void> dispose();
}

class PluginBoothCamera implements BoothCamera {
  CameraController? _controller;

  @override
  bool get capturesMirrored => kIsWeb;

  @override
  Future<void> initialize() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw StateError('카메라 없음');
    final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first);
    final controller =
        CameraController(camera, ResolutionPreset.high, enableAudio: false);
    _controller = controller;
    await controller.initialize();
  }

  @override
  Widget buildPreview() {
    final controller = _controller!;
    // 웹: video 요소가 object-fit: cover로 상자를 채우고 전면 카메라는 플러그인이 뒤집는다.
    if (kIsWeb) return SizedBox.expand(child: controller.buildPreview());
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
    await controller?.dispose();
  }
}

final boothCameraFactoryProvider =
    Provider<BoothCamera Function()>((ref) => PluginBoothCamera.new);

typedef StripComposer = Future<Uint8List> Function(
    List<Uint8List> shots, XmasFrame frame, DateTime date,
    {required bool mirror});

final stripComposerProvider =
    Provider<StripComposer>((ref) => composeStripFromBytes);

final photoboothNowProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// 인코딩된 사진 네 장을 디코드해 합성한다. 디코드 전에 헤더로 형식과 해상도를
/// 확인하고([checkPhoto]), 큰 원본은 긴 변을 [decodeMaxSide]로 줄여 디코드한다.
Future<Uint8List> composeStripFromBytes(
    List<Uint8List> shots, XmasFrame frame, DateTime date,
    {required bool mirror}) async {
  final targets = [for (final bytes in shots) decodeTarget(checkPhoto(bytes))];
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
    return await composeStrip(images, frame, date,
        mirror: mirror, fontFamily: await _stripFont());
  } finally {
    for (final i in images) {
      i.dispose();
    }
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
