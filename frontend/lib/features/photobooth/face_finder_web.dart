import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui';

import 'face_finder.dart';

/// MediaPipe Tasks Vision. 버전과 모델을 고정한다(설계 문서 "외부 의존" 참고).
const mediapipeVisionVersion = '0.10.35';
const _vision =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@$mediapipeVisionVersion';
const _model =
    'https://storage.googleapis.com/mediapipe-models/face_detector/blaze_face_short_range/float16/1/blaze_face_short_range.tflite';

FaceFinder? createPlatformFaceFinder() => MediaPipeFaceFinder();

/// 브라우저 안에서 얼굴을 찾는다(wasm). 스크립트·wasm·모델은 처음 찾을 때만 받고,
/// 사진은 어디에도 보내지 않는다.
class MediaPipeFaceFinder implements FaceFinder {
  Future<JSObject>? _detector;

  Future<JSObject> _load() {
    final pending = _detector ??= _create();
    // 받기에 실패하면 다음에 다시 시도한다.
    pending.catchError((Object _) {
      if (identical(_detector, pending)) _detector = null;
      return JSObject();
    });
    return pending;
  }

  static Future<JSObject> _create() async {
    final module = await importModule('$_vision/vision_bundle.mjs'.toJS).toDart;
    final resolver = module['FilesetResolver'] as JSObject;
    final fileset = await resolver
        .callMethod<JSPromise<JSObject>>(
            'forVisionTasks'.toJS, '$_vision/wasm'.toJS)
        .toDart;
    final options = {
      'baseOptions': {'modelAssetPath': _model, 'delegate': 'CPU'},
      'runningMode': 'IMAGE',
      'minDetectionConfidence': 0.5,
    }.jsify();
    final detectorClass = module['FaceDetector'] as JSObject;
    return detectorClass
        .callMethod<JSPromise<JSObject>>(
            'createFromOptions'.toJS, fileset, options)
        .toDart;
  }

  @override
  Future<DetectedFaces> find(Uint8List encodedPhoto) async {
    final detector = await _load();
    final url = (globalContext['URL'] as JSObject).callMethod<JSString>(
        'createObjectURL'.toJS,
        (globalContext['Blob'] as JSFunction)
            .callAsConstructor<JSObject>([encodedPhoto.toJS].toJS));
    try {
      final img =
          (globalContext['Image'] as JSFunction).callAsConstructor<JSObject>();
      img['src'] = url;
      await img.callMethod<JSPromise<JSAny?>>('decode'.toJS).toDart;
      final size = Size((img['naturalWidth'] as JSNumber).toDartDouble,
          (img['naturalHeight'] as JSNumber).toDartDouble);
      final result = detector.callMethod<JSObject>('detect'.toJS, img);
      final detections = (result['detections'] as JSArray<JSObject>).toDart;
      return DetectedFaces(size, [
        for (final d in detections) _rect(d['boundingBox'] as JSObject),
      ]);
    } finally {
      (globalContext['URL'] as JSObject)
          .callMethod<JSAny?>('revokeObjectURL'.toJS, url);
    }
  }
}

Rect _rect(JSObject box) => Rect.fromLTWH(
      (box['originX'] as JSNumber).toDartDouble,
      (box['originY'] as JSNumber).toDartDouble,
      (box['width'] as JSNumber).toDartDouble,
      (box['height'] as JSNumber).toDartDouble,
    );
