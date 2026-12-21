// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

import 'photo_filter.dart';

const _filterId = 'gossiplog-booth-filter';
const _styleId = 'gossiplog-booth-filter-style';

/// 웹 카메라 미리보기는 플랫폼 뷰(video 요소)라 Flutter의 ColorFiltered가 닿지 않는다.
/// 합성과 같은 색행렬을 SVG feColorMatrix로 만들어 CSS filter로 video에 입힌다.
/// color-interpolation-filters를 sRGB로 둬야 캔버스 ColorFilter와 같은 색이 나온다.
void applyWebPreviewFilter(PhotoFilter filter) {
  final doc = html.document;
  var svg = doc.getElementById(_filterId);
  if (svg == null) {
    final holder = html.DivElement()
      ..style.position = 'absolute'
      ..style.width = '0'
      ..style.height = '0'
      ..style.overflow = 'hidden'
      ..setInnerHtml(
          '<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" aria-hidden="true">'
          '<filter id="$_filterId" color-interpolation-filters="sRGB">'
          '<feColorMatrix type="matrix" values=""/></filter></svg>',
          treeSanitizer: html.NodeTreeSanitizer.trusted);
    doc.body!.append(holder);
    svg = doc.getElementById(_filterId);
  }
  svg!
      .querySelector('feColorMatrix')!
      .setAttribute('values', filter.svgMatrixValues);
  var style = doc.getElementById(_styleId);
  if (style == null) {
    style = html.StyleElement()..id = _styleId;
    doc.head!.append(style);
  }
  style.text = filter.matrix == null
      ? ''
      : 'video { filter: url(#$_filterId); -webkit-filter: url(#$_filterId); }';
}
