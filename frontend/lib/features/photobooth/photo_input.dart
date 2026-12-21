import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// 고른 사진 한 장의 바이트 상한. 이보다 큰 파일은 읽지 않는다.
const maxPhotoBytes = 30 * 1024 * 1024;

/// 디코드를 허락하는 최대 화소 수. 웹은 원본 해상도로 먼저 디코드하므로 이걸 넘으면
/// 탭 메모리가 바닥난다(5천만 화소 RGBA ≈ 200MB).
const maxPhotoPixels = 50000000;

/// 합성용으로 디코드할 때 긴 변의 상한. 칸이 1020x765라 이 정도면 충분하다.
const decodeMaxSide = 2400;

class PhotoSize {
  const PhotoSize(this.width, this.height);
  final int width;
  final int height;
}

class PhotoRejected implements Exception {
  const PhotoRejected(this.message);
  final String message;
  @override
  String toString() => 'PhotoRejected: $message';
}

/// PNG·JPEG·GIF·WebP 헤더에서 해상도를 읽는다. 다른 형식이거나 헤더가 깨졌으면 null.
PhotoSize? readPhotoSize(Uint8List b) {
  int u8(int i) => b[i];
  int be16(int i) => b[i] << 8 | b[i + 1];
  int le16(int i) => b[i] | b[i + 1] << 8;
  int le24(int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16;
  int be32(int i) => be16(i) << 16 | be16(i + 2);
  bool tag(int i, String s) {
    if (b.length < i + s.length) return false;
    for (var k = 0; k < s.length; k++) {
      if (b[i + k] != s.codeUnitAt(k)) return false;
    }
    return true;
  }

  // PNG: 시그니처 뒤 첫 청크가 IHDR.
  if (b.length >= 24 && u8(0) == 0x89 && tag(1, 'PNG') && tag(12, 'IHDR')) {
    return PhotoSize(be32(16), be32(20));
  }
  if (b.length >= 10 && (tag(0, 'GIF87a') || tag(0, 'GIF89a'))) {
    return PhotoSize(le16(6), le16(8));
  }
  if (tag(0, 'RIFF') && tag(8, 'WEBP')) {
    if (tag(12, 'VP8L') && b.length >= 25) {
      final bits = b[21] | b[22] << 8 | b[23] << 16 | b[24] << 24;
      return PhotoSize((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1);
    }
    if (b.length < 30) return null;
    if (tag(12, 'VP8 ')) return PhotoSize(le16(26) & 0x3FFF, le16(28) & 0x3FFF);
    if (tag(12, 'VP8X')) return PhotoSize(le24(24) + 1, le24(27) + 1);
    return null;
  }
  if (b.length >= 4 && u8(0) == 0xFF && u8(1) == 0xD8) {
    var i = 2;
    while (i < b.length) {
      // 마커 앞 잡바이트는 libjpeg·브라우저처럼 건너뛴다.
      while (i < b.length && b[i] != 0xFF) {
        i++;
      }
      while (i < b.length && b[i] == 0xFF) {
        i++; // 채움 바이트
      }
      if (i >= b.length) return null;
      final m = b[i];
      if (m == 0x01 || (m >= 0xD0 && m <= 0xD8)) {
        i++;
        continue; // 길이 없는 마커
      }
      if (m == 0xD9 || m == 0xDA || i + 2 >= b.length) return null;
      final len = be16(i + 1);
      final sof = m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC;
      if (sof) {
        if (i + 8 > b.length) return null;
        return PhotoSize(be16(i + 6), be16(i + 4));
      }
      if (len < 2) return null;
      i += 1 + len;
    }
  }
  return null;
}

/// 디코드하기 전에 형식과 해상도를 확인한다. 통과하지 못하면 [PhotoRejected].
PhotoSize checkPhoto(Uint8List bytes) {
  final size = readPhotoSize(bytes);
  if (size == null) {
    throw const PhotoRejected('JPG·PNG·WebP·GIF 사진만 쓸 수 있어요.');
  }
  if (size.width <= 0 ||
      size.height <= 0 ||
      size.width * size.height > maxPhotoPixels) {
    throw const PhotoRejected('해상도가 너무 큰 사진이에요. 5천만 화소 이하로 골라 주세요.');
  }
  return size;
}

/// 긴 변이 [decodeMaxSide]를 넘으면 그 변만 지정해 비율대로 줄여 디코드한다.
/// 헤더 크기는 EXIF 회전 전 값이라 회전된 사진은 긴 변이 이보다 커질 수 있다
/// (메모리 상한은 [checkPhoto]의 화소 상한이 지킨다).
({int? width, int? height}) decodeTarget(PhotoSize s) {
  if (s.width >= s.height) {
    return (
      width: s.width > decodeMaxSide ? decodeMaxSide : null,
      height: null
    );
  }
  return (width: null, height: s.height > decodeMaxSide ? decodeMaxSide : null);
}

/// 고른 파일을 [maxBytes]까지만 읽고 [checkPhoto]로 확인한 바이트를 돌려준다.
Future<Uint8List> readPickedPhoto(PlatformFile f,
    {int maxBytes = maxPhotoBytes}) async {
  const tooBig = PhotoRejected('사진 한 장은 30MB까지 쓸 수 있어요.');
  if (f.size > maxBytes) throw tooBig;
  Uint8List bytes;
  if (f.bytes != null) {
    bytes = f.bytes!;
    if (bytes.length > maxBytes) throw tooBig;
  } else if (f.readStream != null) {
    final out = BytesBuilder(copy: false);
    await for (final chunk in f.readStream!) {
      if (out.length + chunk.length > maxBytes) throw tooBig;
      out.add(chunk);
    }
    bytes = out.takeBytes();
  } else {
    throw const PhotoRejected('사진을 읽지 못했어요. 다시 골라 주세요.');
  }
  checkPhoto(bytes);
  return bytes;
}
