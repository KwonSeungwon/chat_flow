import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'face_finder_platform.dart';
import 'strip_composer.dart';

/// 사진 한 장에서 찾은 얼굴. [faces]는 [imageSize] 픽셀 좌표(사진을 바로 세운 방향).
class DetectedFaces {
  const DetectedFaces(this.imageSize, this.faces);

  final Size imageSize;
  final List<Rect> faces;
}

/// 기기 안에서 얼굴을 찾는다. 사진을 밖으로 보내지 않는다.
/// 웹은 MediaPipe FaceDetector, Android는 ML Kit. 못 쓰는 환경이면 provider가 null이다.
abstract class FaceFinder {
  Future<DetectedFaces> find(Uint8List encodedPhoto);
}

final faceFinderProvider =
    Provider<FaceFinder?>((ref) => createPlatformFaceFinder());

/// 원본 사진의 얼굴 [face]를 칸 정규 좌표(0..1)로 옮긴다. 칸은 원본 가운데를 잘라 채우므로
/// [coverSrcRect]와 같은 기준으로 자르고, [mirror]면 합성과 같이 좌우를 뒤집는다.
/// 얼굴 가운데가 잘려 나간 쪽에 있으면 null.
Rect? faceToCell(Rect face, Size image, {required bool mirror}) {
  final crop = coverSrcRect(image, const Size(StripLayout.cellAspect, 1));
  var left = (face.left - crop.left) / crop.width;
  final top = (face.top - crop.top) / crop.height;
  final w = face.width / crop.width;
  final h = face.height / crop.height;
  if (mirror) left = 1 - left - w;
  final r = Rect.fromLTWH(left, top, w, h);
  final c = r.center;
  if (c.dx < 0 || c.dx > 1 || c.dy < 0 || c.dy > 1) return null;
  return r;
}
