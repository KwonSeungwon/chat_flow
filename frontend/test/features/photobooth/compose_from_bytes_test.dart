import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/booth_camera.dart';
import 'package:gossiplog/features/photobooth/photo_input.dart';
import 'package:gossiplog/features/photobooth/stickers.dart';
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
        composeStripFromBytes([ok, ok, ok, bomb], const StripStyle(), date,
            mirror: false),
        throwsA(isA<PhotoRejected>()));
  });

  test('이미지가 아닌 바이트는 거절한다', () async {
    final ok = await _encodedPng(4, 3);
    await expectLater(
        composeStripFromBytes([
          ok,
          ok,
          ok,
          Uint8List.fromList('<html>'.codeUnits)
        ], const StripStyle(), date, mirror: false),
        throwsA(isA<PhotoRejected>()));
  });

  test('세로로 긴 사진도 긴 변을 줄여 디코드해 합성한다', () async {
    final tall = await _encodedPng(40, decodeMaxSide * 2);
    final png = await composeStripFromBytes(
        [tall, tall, tall, tall], const StripStyle(), date,
        mirror: false);
    final codec = await ui.instantiateImageCodec(png);
    final img = (await codec.getNextFrame()).image;
    expect([img.width, img.height], [1080, 1920]);
    img.dispose();
  });

  test('합성을 시작한 뒤 원본 내 이미지를 놓아줘도 그 이미지로 합성한다(clone)', () async {
    final ok = await _encodedPng(40, 30);
    final r = ui.PictureRecorder();
    Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 10, 10),
        Paint()..color = const Color(0xFF00FF00));
    final p = r.endRecording();
    final mine = await p.toImage(10, 10);
    p.dispose();
    final style = StripStyle(stickers: [
      PlacedSticker(
          id: 1,
          kind: StickerKind.myImage,
          image: mine,
          cell: 0,
          center: const Offset(0.5, 0.5),
          width: 0.5)
    ]);
    final future =
        composeStripFromBytes([ok, ok, ok, ok], style, date, mirror: false);
    mine.dispose(); // 화면을 떠나 원본을 놓아준 경우
    final png = await future;
    final codec = await ui.instantiateImageCodec(png);
    final img = (await codec.getNextFrame()).image;
    final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final c = StripFormat.story.cellRect(0).center;
    final i = (c.dy.round() * 1080 + c.dx.round()) * 4;
    expect([data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)],
        [0, 255, 0]);
    img.dispose();
  });
}
