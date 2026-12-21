import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/photo_input.dart';

final _realPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
    'hKmMIQAAAABJRU5ErkJggg==');

Uint8List _be32(int v) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.big);

Uint8List _png(int w, int h) => Uint8List.fromList([
      137, 80, 78, 71, 13, 10, 26, 10, //
      0, 0, 0, 13, ...ascii.encode('IHDR'), ..._be32(w), ..._be32(h),
      8, 6, 0, 0, 0, 0, 0, 0, 0,
    ]);

Uint8List _jpeg(int w, int h) => Uint8List.fromList([
      0xFF, 0xD8, // SOI
      0xFF, 0xE0, 0x00, 0x10, ...ascii.encode('JFIF'), 0, 1, 1, 0, 0, 1, 0, 1,
      0, 0, // APP0
      0xFF, 0xFF, // fill byte
      0xFF, 0xC2, 0x00, 0x11, 8, h >> 8, h & 0xFF, w >> 8, w & 0xFF, 3,
      1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1, // SOF2
    ]);

/// 실사진처럼 큰 EXIF(APP1), DQT·DHT 뒤에 SOF0이 오고, 세그먼트 사이에 잡바이트가 낀 JPEG.
Uint8List _realisticJpeg(int w, int h) {
  List<int> seg(int marker, int len) =>
      [0xFF, marker, len >> 8, len & 0xFF, ...List.filled(len - 2, 0xAB)];
  return Uint8List.fromList([
    0xFF, 0xD8,
    ...seg(0xE1, 60000), // APP1(EXIF + 썸네일)
    0x00, 0x00, // 마커 앞 잡바이트(libjpeg는 경고만 하고 디코드한다)
    ...seg(0xDB, 67), ...seg(0xDB, 67), // DQT
    ...seg(0xC4, 31), ...seg(0xC4, 181), // DHT
    0xFF, 0xC0, 0x00, 0x11, 8, h >> 8, h & 0xFF, w >> 8, w & 0xFF, 3,
    1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1, // SOF0
  ]);
}

Uint8List _gif(int w, int h) => Uint8List.fromList([
      ...ascii.encode('GIF89a'),
      w & 0xFF,
      w >> 8,
      h & 0xFF,
      h >> 8,
      0,
      0,
      0,
    ]);

Uint8List _riff(String chunk, List<int> payload) => Uint8List.fromList([
      ...ascii.encode('RIFF'),
      0,
      0,
      0,
      0,
      ...ascii.encode('WEBP'),
      ...ascii.encode(chunk),
      payload.length,
      0,
      0,
      0,
      ...payload,
    ]);

Uint8List _webpLossy(int w, int h) => _riff('VP8 ', [
      0, 0, 0, 0x9D, 0x01, 0x2A, //
      w & 0xFF, (w >> 8) & 0x3F, h & 0xFF, (h >> 8) & 0x3F,
    ]);

Uint8List _webpLossless(int w, int h) {
  final a = w - 1, b = h - 1;
  return _riff('VP8L', [
    0x2F,
    a & 0xFF,
    ((a >> 8) & 0x3F) | ((b & 0x03) << 6),
    (b >> 2) & 0xFF,
    (b >> 10) & 0x0F,
  ]);
}

Uint8List _webpExtended(int w, int h) {
  final a = w - 1, b = h - 1;
  return _riff('VP8X', [
    0,
    0,
    0,
    0,
    a & 0xFF,
    (a >> 8) & 0xFF,
    (a >> 16) & 0xFF,
    b & 0xFF,
    (b >> 8) & 0xFF,
    (b >> 16) & 0xFF,
  ]);
}

Uint8List _heic() => Uint8List.fromList([
      0,
      0,
      0,
      0x18,
      ...ascii.encode('ftypheic'),
      0,
      0,
      0,
      0,
      ...ascii.encode('mif1heic')
    ]);

void main() {
  group('readPhotoSize: 디코드하지 않고 헤더에서 해상도를 읽는다', () {
    test('실제 1x1 PNG', () {
      final s = readPhotoSize(_realPng)!;
      expect([s.width, s.height], [1, 1]);
    });
    test('PNG', () {
      final s = readPhotoSize(_png(4032, 3024))!;
      expect([s.width, s.height], [4032, 3024]);
    });
    test('JPEG(APP0과 채움 바이트 뒤의 SOF2)', () {
      final s = readPhotoSize(_jpeg(3024, 4032))!;
      expect([s.width, s.height], [3024, 4032]);
    });
    test('큰 EXIF·DQT·DHT·잡바이트 뒤의 SOF0', () {
      final s = readPhotoSize(_realisticJpeg(4032, 3024))!;
      expect([s.width, s.height], [4032, 3024]);
    });
    test('VP8L 높이 최상위 비트(16384)', () {
      final s = readPhotoSize(_webpLossless(16384, 16384))!;
      expect([s.width, s.height], [16384, 16384]);
    });
    test('GIF', () {
      final s = readPhotoSize(_gif(640, 480))!;
      expect([s.width, s.height], [640, 480]);
    });
    test('WebP 손실·무손실·확장', () {
      for (final b in [
        _webpLossy(1600, 1200),
        _webpLossless(1600, 1200),
        _webpExtended(1600, 1200),
      ]) {
        final s = readPhotoSize(b)!;
        expect([s.width, s.height], [1600, 1200]);
      }
    });
    test('HEIC, 텍스트, 잘린 헤더는 null', () {
      expect(readPhotoSize(_heic()), isNull);
      expect(readPhotoSize(Uint8List.fromList(utf8.encode('<svg></svg>'))),
          isNull);
      expect(readPhotoSize(_png(10, 10).sublist(0, 20)), isNull);
      expect(readPhotoSize(Uint8List.fromList([0xFF, 0xD8, 0xFF])), isNull);
      expect(readPhotoSize(Uint8List(0)), isNull);
    });
  });

  group('checkPhoto: 디코드 전에 거른다', () {
    test('보통 사진은 통과', () {
      final s = checkPhoto(_jpeg(4032, 3024));
      expect(s.width * s.height, 4032 * 3024);
    });
    test('HEIC나 이미지가 아닌 파일은 거절', () {
      expect(() => checkPhoto(_heic()), throwsA(isA<PhotoRejected>()));
      expect(() => checkPhoto(Uint8List.fromList([1, 2, 3])),
          throwsA(isA<PhotoRejected>()));
    });
    test('작은 파일이라도 해상도가 거대하면(디코드 폭탄) 거절', () {
      expect(
          () => checkPhoto(_png(20000, 20000)), throwsA(isA<PhotoRejected>()));
      expect(
          () => checkPhoto(_png(1, 0x7FFFFFFF)), throwsA(isA<PhotoRejected>()));
      expect(() => checkPhoto(_png(0, 100)), throwsA(isA<PhotoRejected>()));
    });
  });

  group('decodeTarget: 긴 변을 줄여 디코드한다', () {
    test('작은 사진은 그대로', () {
      final t = decodeTarget(const PhotoSize(1600, 1200));
      expect([t.width, t.height], [null, null]);
    });
    test('가로 사진은 폭을, 세로 사진은 높이를 제한한다', () {
      final l = decodeTarget(const PhotoSize(8000, 6000));
      expect([l.width, l.height], [decodeMaxSide, null]);
      final p = decodeTarget(const PhotoSize(1000, 40000));
      expect([p.width, p.height], [null, decodeMaxSide]);
    });
  });

  group('readPickedPhoto: 바이트 상한을 넘기기 전에 멈춘다', () {
    test('보고된 크기가 상한을 넘으면 읽지 않고 거절', () async {
      var read = false;
      final f = PlatformFile(
          name: 'big.jpg',
          size: 100,
          readStream: Stream.fromFuture(Future(() {
            read = true;
            return _jpeg(10, 10).toList();
          })));
      await expectLater(
          readPickedPhoto(f, maxBytes: 50), throwsA(isA<PhotoRejected>()));
      expect(read, isFalse);
    });
    test('보고된 크기를 속여도 스트림이 상한을 넘으면 거절', () async {
      final f = PlatformFile(
          name: 'lie.jpg',
          size: 10,
          readStream: Stream.fromIterable([
            _jpeg(10, 10).toList(),
            List.filled(40, 0),
          ]));
      await expectLater(
          readPickedPhoto(f, maxBytes: 50), throwsA(isA<PhotoRejected>()));
    });
    test('스트림을 이어 붙여 검사를 통과한 바이트를 돌려준다', () async {
      final png = _realPng;
      final f = PlatformFile(
          name: 'ok.png',
          size: png.length,
          readStream: Stream.fromIterable(
              [png.sublist(0, 10).toList(), png.sublist(10).toList()]));
      expect(await readPickedPhoto(f), png);
    });
    test('bytes로 들어온 파일도 같은 검사를 한다', () async {
      final f = PlatformFile(name: 'x.heic', size: 30, bytes: _heic());
      await expectLater(readPickedPhoto(f), throwsA(isA<PhotoRejected>()));
    });
  });
}
