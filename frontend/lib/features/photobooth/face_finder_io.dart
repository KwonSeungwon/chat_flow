import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart'
    as mlkit;

import 'face_finder.dart';
import 'photo_input.dart';

/// Android만 ML Kit(앱에 들어 있는 모델)로 찾는다. 다른 네이티브 환경은 쓰지 않는다.
FaceFinder? createPlatformFaceFinder() =>
    Platform.isAndroid ? MlKitFaceFinder() : null;

/// ML Kit 얼굴 인식. 사진은 앱 캐시의 임시 파일로만 넘기고 바로 지운다.
class MlKitFaceFinder implements FaceFinder {
  mlkit.FaceDetector? _detector;

  @override
  Future<DetectedFaces> find(Uint8List encodedPhoto) async {
    final detector = _detector ??= mlkit.FaceDetector(
        options: mlkit.FaceDetectorOptions(minFaceSize: 0.08));
    final upright = await _uprightSize(encodedPhoto);
    final dir = await Directory.systemTemp.createTemp('booth-face');
    try {
      final file = File('${dir.path}/shot');
      await file.writeAsBytes(encodedPhoto, flush: true);
      // fromFilePath는 EXIF 회전을 반영해 바로 세운 좌표로 돌려준다.
      final faces =
          await detector.processImage(mlkit.InputImage.fromFilePath(file.path));
      return DetectedFaces(upright, [for (final f in faces) f.boundingBox]);
    } finally {
      await dir.delete(recursive: true).catchError((_) => dir);
    }
  }

  /// 바로 세운 원본 크기. 헤더 크기는 EXIF 회전 전이라, 합성과 같은 방식으로 디코드한
  /// 방향(가로/세로)을 보고 맞춘다.
  static Future<ui.Size> _uprightSize(Uint8List bytes) async {
    final header = checkPhoto(bytes);
    final target = decodeTarget(header);
    final codec = await ui.instantiateImageCodec(bytes,
        targetWidth: target.width,
        targetHeight: target.height,
        allowUpscaling: false);
    final image = (await codec.getNextFrame()).image;
    final landscape = image.width > image.height;
    image.dispose();
    codec.dispose();
    final w = header.width.toDouble(), h = header.height.toDouble();
    return landscape == (w > h) ? ui.Size(w, h) : ui.Size(h, w);
  }
}
