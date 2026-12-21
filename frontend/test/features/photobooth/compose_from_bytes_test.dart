import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/booth_camera.dart';
import 'package:gossiplog/features/photobooth/photo_input.dart';
import 'package:gossiplog/features/photobooth/strip_composer.dart';

Future<Uint8List> _encodedPng(int w, int h) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = const Color(0xFFFF0000));
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final date = DateTime(2026, 12, 25);

  test('헤더 해상도가 거대한 사진은 디코드하기 전에 거절한다', () async {
    final ok = await _encodedPng(4, 3);
    final bomb = Uint8List.fromList(ok);
    bomb.buffer.asByteData()
      ..setUint32(16, 30000)
      ..setUint32(20, 30000);
    await expectLater(
        composeStripFromBytes([ok, ok, ok, bomb], XmasFrame.snowNight, date,
            mirror: false, caption: 'Merry Christmas'),
        throwsA(isA<PhotoRejected>()));
  });

  test('이미지가 아닌 바이트는 거절한다', () async {
    final ok = await _encodedPng(4, 3);
    await expectLater(
        composeStripFromBytes(
            [ok, ok, ok, Uint8List.fromList('<html>'.codeUnits)],
            XmasFrame.snowNight,
            date,
            mirror: false,
            caption: 'Merry Christmas'),
        throwsA(isA<PhotoRejected>()));
  });

  test('세로로 긴 사진도 긴 변을 줄여 디코드해 합성한다', () async {
    final tall = await _encodedPng(40, decodeMaxSide * 2);
    final png = await composeStripFromBytes(
        [tall, tall, tall, tall], XmasFrame.snowNight, date,
        mirror: false, caption: 'Merry Christmas');
    final codec = await ui.instantiateImageCodec(png);
    final img = (await codec.getNextFrame()).image;
    expect([img.width, img.height], [1200, 3600]);
    img.dispose();
  });
}
