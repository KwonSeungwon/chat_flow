import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/photo_input.dart';
import 'package:gossiplog/features/photobooth/user_images.dart';

/// 왼쪽 절반은 불투명 자홍, 오른쪽 절반은 투명인 PNG.
Future<Uint8List> _halfTransparentPng(int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w / 2, h.toDouble()),
      Paint()..color = const Color(0xFFFF00FF));
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Future<List<int>> _rgba(ui.Image img, int x, int y) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * img.width + x) * 4;
  return [for (var k = 0; k < 4; k++) data.getUint8(i + k)];
}

/// 1x1 GIF 두 프레임: 첫 프레임 빨강(팔레트 0), 둘째 프레임 파랑(팔레트 1).
final _twoFrameGif = Uint8List.fromList([
  ...ascii.encode('GIF89a'),
  1, 0, 1, 0, 0x80, 0, 0, // 화면 1x1, 전역 팔레트 2색
  0xFF, 0, 0, 0, 0, 0xFF, // 빨강, 파랑
  for (final data in [0x44, 0x4C]) ...[
    0x21, 0xF9, 4, 0, 10, 0, 0, 0, // 프레임 지연 0.1초
    0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, // 1x1 이미지
    2, 2, data, 1, 0, // LZW: clear, 색 번호, EOI
  ],
  0x3B,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('decodeUserImage', () {
    test('긴 변을 1024로 줄여 디코드하고 비율은 그대로', () async {
      final img = await decodeUserImage(await _halfTransparentPng(3000, 1500));
      expect([img.width, img.height], [1024, 512]);
      img.dispose();
      final tall = await decodeUserImage(await _halfTransparentPng(600, 2400));
      expect([tall.width, tall.height], [256, 1024]);
      tall.dispose();
    });

    test('작은 이미지는 키우지 않는다', () async {
      final img = await decodeUserImage(await _halfTransparentPng(200, 100));
      expect([img.width, img.height], [200, 100]);
      img.dispose();
    });

    test('투명 PNG는 알파를 그대로 남긴다', () async {
      final img = await decodeUserImage(await _halfTransparentPng(200, 100));
      expect((await _rgba(img, 20, 50))[3], 255);
      expect((await _rgba(img, 180, 50))[3], 0);
      img.dispose();
    });

    test('GIF는 첫 프레임을 쓴다', () async {
      final img = await decodeUserImage(_twoFrameGif);
      final p = await _rgba(img, 0, 0);
      expect(p[0], greaterThan(200));
      expect(p[2], lessThan(50));
      img.dispose();
    });

    test('maxSide를 주면 그 길이로 줄인다(배경지용)', () async {
      final img = await decodeUserImage(await _halfTransparentPng(3000, 1500),
          maxSide: 2400);
      expect([img.width, img.height], [2400, 1200]);
      img.dispose();
    });

    test('HEIC·이미지가 아닌 바이트·거대 화소는 디코드하기 전에 거절한다', () async {
      final heic = Uint8List.fromList(
          [0, 0, 0, 0x18, ...ascii.encode('ftypheic'), 0, 0, 0, 0]);
      await expectLater(decodeUserImage(heic), throwsA(isA<PhotoRejected>()));
      await expectLater(decodeUserImage(Uint8List.fromList(utf8.encode('<svg/>'))),
          throwsA(isA<PhotoRejected>()));
      final bomb = Uint8List.fromList(await _halfTransparentPng(4, 4));
      bomb.buffer.asByteData()
        ..setUint32(16, 20000)
        ..setUint32(20, 20000);
      await expectLater(decodeUserImage(bomb), throwsA(isA<PhotoRejected>()));
    });
  });

  group('UserImageShelf', () {
    Future<ui.Image> img() async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 2, 2), Paint());
      final p = r.endRecording();
      final i = await p.toImage(2, 2);
      p.dispose();
      return i;
    }

    test('최근 것이 앞, 상한을 넘으면 가장 오래된 것부터 놓아준다', () async {
      final shelf = UserImageShelf(capacity: 3);
      final all = [for (var i = 0; i < 4; i++) await img()];
      for (final i in all) {
        shelf.add(i);
      }
      expect(shelf.images, [all[3], all[2], all[1]]);
      expect(all[0].debugDisposed, isTrue);
      expect(all.skip(1).any((i) => i.debugDisposed), isFalse);
    });

    test('쓰고 있는 이미지는 놓아주지 않고 그다음 오래된 것을 놓아준다', () async {
      final shelf = UserImageShelf(capacity: 2);
      final all = [for (var i = 0; i < 3; i++) await img()];
      shelf.add(all[0]);
      shelf.add(all[1]);
      shelf.add(all[2], inUse: {all[0]});
      expect(shelf.images, [all[2], all[0]]);
      expect(all[1].debugDisposed, isTrue);
      expect(all[0].debugDisposed, isFalse);
    });

    test('모두 쓰고 있으면 잠시 상한을 넘기고, 나중에 trim하면 줄인다', () async {
      final shelf = UserImageShelf(capacity: 1);
      final a = await img(), b = await img();
      shelf.add(a);
      shelf.add(b, inUse: {a, b});
      expect(shelf.images, hasLength(2));
      shelf.trim({b});
      expect(shelf.images, [b]);
      expect(a.debugDisposed, isTrue);
    });

    test('나머지가 모두 쓰이는 중이어도 방금 넣은 이미지는 놓아주지 않는다', () async {
      final shelf = UserImageShelf(capacity: 1);
      final a = await img(), b = await img();
      shelf.add(a);
      shelf.add(b, inUse: {a});
      expect(shelf.images, [b, a]);
      expect(b.debugDisposed, isFalse);
    });

    test('disposeAll은 남은 이미지를 모두 놓아준다', () async {
      final shelf = UserImageShelf();
      final a = await img(), b = await img();
      shelf
        ..add(a)
        ..add(b)
        ..disposeAll();
      expect(shelf.images, isEmpty);
      expect(a.debugDisposed && b.debugDisposed, isTrue);
    });
  });
}
