import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/booth_camera.dart';

void main() {
  group('cameraIssueOf: 카메라 오류 코드를 원인별로 나눈다', () {
    const cases = {
      // camera_web(CameraErrorCode.toString()) / 브라우저 DOMException 이름
      'CameraAccessDenied': CameraIssue.permissionDenied,
      'NotAllowedError': CameraIssue.permissionDenied,
      'cameraSecurity': CameraIssue.permissionDenied,
      'cameraNotReadable': CameraIssue.inUse,
      'NotReadableError': CameraIssue.inUse,
      'NotFoundError': CameraIssue.notFound,
      'cameraNotSupported': CameraIssue.insecure,
      // Android(camera_android_camerax)
      'CameraAccessDeniedWithoutPrompt': CameraIssue.permissionDenied,
      'CameraAccessRestricted': CameraIssue.permissionDenied,
      'cameraPermission': CameraIssue.permissionDenied,
      // 앱이 직접 던지는 코드(카메라 없음은 camera_web의 cameraNotFound와 같은 값)
      cameraCodeNoCamera: CameraIssue.notFound,
      cameraCodeInsecure: CameraIssue.insecure,
      'somethingElse': CameraIssue.unknown,
    };
    cases.forEach((code, issue) {
      test(code, () {
        expect(cameraIssueOf(CameraException(code, 'x')), issue);
      });
    });

    test('PlatformException 코드도 같은 기준으로 나눈다', () {
      expect(cameraIssueOf(PlatformException(code: 'NotAllowedError')),
          CameraIssue.permissionDenied);
    });

    test('모르는 오류는 unknown', () {
      expect(cameraIssueOf(StateError('boom')), CameraIssue.unknown);
    });
  });

  group('isInsecureWebOrigin: https가 아니면 웹 카메라를 켤 수 없다', () {
    test('https는 안전', () {
      expect(isInsecureWebOrigin(Uri.parse('https://app.gossiplog.com/')),
          isFalse);
    });
    test('http 공개 주소는 안전하지 않다', () {
      expect(
          isInsecureWebOrigin(Uri.parse('http://192.168.0.5:8080/')), isTrue);
    });
    test('localhost는 http여도 브라우저가 안전한 출처로 본다', () {
      expect(isInsecureWebOrigin(Uri.parse('http://localhost:5000/')), isFalse);
      expect(isInsecureWebOrigin(Uri.parse('http://127.0.0.1:5000/')), isFalse);
    });
  });
}
