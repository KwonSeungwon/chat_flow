import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'photo_input.dart';

// 사용자가 기기에서 고른 이미지(내 이미지 스티커·배경지). 앱에 들어 있는 그림이 아니고
// 서버로 보내지도 않는다. 이 화면에서 디코드해 쓰고 화면을 떠나면 놓아준다.

/// 스티커로 쓸 이미지의 긴 변 상한. 칸(1020px) 폭보다 조금 크게 두면 키워도 흐려지지 않는다.
const userImageMaxSide = 1024;

/// 고른 이미지 바이트를 [checkPhoto]로 확인하고 긴 변을 [maxSide]로 줄여 디코드한다.
/// GIF·움직이는 WebP는 첫 프레임만 쓴다. 투명 배경은 그대로 남는다.
Future<ui.Image> decodeUserImage(Uint8List bytes,
    {int maxSide = userImageMaxSide}) async {
  final t = decodeTarget(checkPhoto(bytes), maxSide: maxSide);
  final codec = await ui.instantiateImageCodec(bytes,
      targetWidth: t.width, targetHeight: t.height, allowUpscaling: false);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

typedef UserImageDecoder = Future<ui.Image> Function(
    Uint8List bytes, int maxSide);

final userImageDecoderProvider = Provider<UserImageDecoder>(
    (ref) => (bytes, maxSide) => decodeUserImage(bytes, maxSide: maxSide));

/// 이번 세션에 고른 이미지를 최근 것부터 [capacity]장까지 들고 있다. 넘치면 가장 오래된
/// 것부터 놓아주되, 지금 스트립에 쓰고 있는 이미지는 남긴다(그동안은 상한을 잠시 넘는다).
class UserImageShelf {
  UserImageShelf({this.capacity = 8});

  final int capacity;
  final List<ui.Image> _images = [];

  /// 최근 것이 앞.
  List<ui.Image> get images => List.unmodifiable(_images);

  /// 방금 넣은 [image]는 아직 어디에도 붙지 않았어도 놓아주지 않는다.
  void add(ui.Image image, {Set<ui.Image> inUse = const {}}) {
    _images.insert(0, image);
    trim({...inUse, image});
  }

  void trim(Set<ui.Image> inUse) {
    for (var i = _images.length - 1;
        i >= 0 && _images.length > capacity;
        i--) {
      if (!inUse.contains(_images[i])) _images.removeAt(i).dispose();
    }
  }

  void disposeAll() {
    for (final i in _images) {
      i.dispose();
    }
    _images.clear();
  }
}
