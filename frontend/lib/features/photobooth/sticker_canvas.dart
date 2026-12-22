import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'stickers.dart';
import 'strip_composer.dart';

/// 출력 캔버스([format] 크기)의 [region](캔버스 전체나 칸 하나)을 상자에 꽉 채워 보여 주고
/// 그 위에서 스티커를 고르고 옮긴다. 바탕은 스티커 없는 합성본([base])이고, 스티커는 저장본과
/// 같은 페인터로 그려 손가락을 따라 바로 움직인다. 상자는 [region]과 같은 비율이어야 한다.
/// 두 줄 형식이면 두 장 모두에 그리고, 손으로는 첫 장에서 꾸민다.
class StickerCanvas extends StatefulWidget {
  const StickerCanvas({
    super.key,
    required this.base,
    required this.format,
    required this.region,
    required this.stickers,
    required this.selectedId,
    required this.targetCell,
    required this.accent,
    required this.onSelect,
    required this.onCellTap,
    required this.onChanged,
    required this.onChangeEnd,
    required this.onDelete,
  });

  final Uint8List base;
  final StripFormat format;
  final Rect region;
  final List<PlacedSticker> stickers;
  final int? selectedId;

  /// 스티커를 가운데에 놓을 칸(빈 곳을 눌러 바꾼다). 옅은 테두리로 보여 준다.
  final int? targetCell;
  final Color accent;
  final ValueChanged<int?> onSelect;
  final ValueChanged<int> onCellTap;
  final ValueChanged<PlacedSticker> onChanged;
  final VoidCallback onChangeEnd;
  final ValueChanged<int> onDelete;

  @override
  State<StickerCanvas> createState() => _StickerCanvasState();
}

class _StickerCanvasState extends State<StickerCanvas> {
  // 지금 손가락으로 바꾸는 스티커의 시작 상태와 시작 지점(상자 좌표).
  PlacedSticker? _start;
  Offset _startFocal = Offset.zero;
  Offset? _downAt;
  // 모서리 손잡이: 시작 때 가운데에서 손잡이까지의 벡터.
  Offset _handleStart = Offset.zero;

  double _k(double boxWidth) => boxWidth / widget.region.width;

  Offset _toStrip(Offset local, double k) => widget.region.topLeft + local / k;

  Rect _cell(int i) => widget.format.cellRect(i);

  Offset _toLocal(Offset strip, double k) =>
      (strip - widget.region.topLeft) * k;

  PlacedSticker? get _selected {
    for (final s in widget.stickers) {
      if (s.id == widget.selectedId) return s;
    }
    return null;
  }

  bool _visible(PlacedSticker s) => widget.region.overlaps(_cell(s.cell));

  /// 손가락 아래 맨 위 스티커. 작은 스티커도 누르기 쉽게 최소 44px 상자로 본다.
  PlacedSticker? _hit(Offset local, double k) {
    final p = _toStrip(local, k);
    for (final s in widget.stickers.reversed) {
      if (!_visible(s)) continue;
      final cell = _cell(s.cell);
      final c = s.centerIn(cell);
      final size = s.sizeIn(cell);
      final d = _rotate(p - c, -s.rotation);
      final hw = math.max(size.width / 2, 22 / k);
      final hh = math.max(size.height / 2, 22 / k);
      if (d.dx.abs() <= hw && d.dy.abs() <= hh) return s;
    }
    return null;
  }

  int? _cellAt(Offset local, double k) {
    final p = _toStrip(local, k);
    for (var i = 0; i < StripLayout.cells.length; i++) {
      if (_cell(i).contains(p)) return i;
    }
    return null;
  }

  void _onTapUp(TapUpDetails d, double k) {
    final hit = _hit(d.localPosition, k);
    if (hit != null) {
      widget.onSelect(hit.id);
      return;
    }
    widget.onSelect(null);
    final cell = _cellAt(d.localPosition, k);
    if (cell != null) widget.onCellTap(cell);
  }

  void _onScaleStart(ScaleStartDetails d, double k) {
    // 한 손가락이면 누른 자리에서부터 따라가게(인식 문턱만큼 밀린 거리를 버리지 않게).
    final focal = d.pointerCount == 1
        ? (_downAt ?? d.localFocalPoint)
        : d.localFocalPoint;
    var target = _hit(focal, k);
    // 두 손가락은 고른 스티커 바깥에서 벌려도 그 스티커를 바꾼다(작은 스티커 위에 두 손가락을 올리기 어렵다).
    if (target == null && d.pointerCount >= 2) target = _selected;
    if (target == null) {
      _start = null;
      return;
    }
    if (target.id != widget.selectedId) widget.onSelect(target.id);
    _start = target;
    _startFocal = focal;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, double k) {
    final start = _start;
    if (start == null) return;
    final cell = _cell(start.cell);
    final delta = (d.localFocalPoint - _startFocal) / k;
    widget.onChanged(start
        .moveBy(Offset(delta.dx / cell.width, delta.dy / cell.height))
        .withTransform(
            width: start.width * d.scale,
            rotation: start.rotation + d.rotation));
  }

  void _onScaleEnd() {
    if (_start == null) return;
    _start = null;
    widget.onChangeEnd();
  }

  Offset _centerLocal(PlacedSticker s, double k) =>
      _toLocal(s.centerIn(_cell(s.cell)), k);

  void _onHandleStart(DragStartDetails d, double k, Offset handleCenter) {
    final s = _selected;
    if (s == null) return;
    _start = s;
    // 손잡이 가운데가 아니라 실제 누른 자리를 기준으로 삼는다.
    _handleStart = handleCenter +
        d.localPosition -
        const Offset(16, 16) -
        _centerLocal(s, k);
  }

  void _onHandleUpdate(DragUpdateDetails d, double k, Offset handleCenter) {
    final start = _start;
    if (start == null) return;
    final box = context.findRenderObject() as RenderBox;
    final now = box.globalToLocal(d.globalPosition) - _centerLocal(start, k);
    if (_handleStart.distance < 1 || now.distance < 1) return;
    widget.onChanged(start.withTransform(
      width: start.width * now.distance / _handleStart.distance,
      rotation: start.rotation + now.direction - _handleStart.direction,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final k = _k(c.maxWidth);
      final region = widget.region;
      final selected = _selected;
      final corners = selected != null && _visible(selected)
          ? _cornersLocal(selected, k)
          : null;
      Offset place(Offset p) => Offset(
          p.dx.clamp(0.0, math.max(0.0, c.maxWidth - 32)),
          p.dy.clamp(0.0, math.max(0.0, c.maxHeight - 32)));
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: -region.left * k,
            top: -region.top * k,
            width: widget.format.size.width * k,
            height: widget.format.size.height * k,
            child: Image.memory(widget.base,
                fit: BoxFit.fill, gaplessPlayback: true),
          ),
          Positioned.fill(
            child: Listener(
              onPointerDown: (e) => _downAt = e.localPosition,
              child: GestureDetector(
                key: const Key('photobooth-sticker-canvas'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTapUp(d, k),
                onScaleStart: (d) => _onScaleStart(d, k),
                onScaleUpdate: (d) => _onScaleUpdate(d, k),
                onScaleEnd: (_) => _onScaleEnd(),
                child: CustomPaint(
                  painter: _StickerPainter(
                    stickers: widget.stickers,
                    format: widget.format,
                    region: region,
                    k: k,
                    selected: selected,
                    targetCell: selected == null ? widget.targetCell : null,
                    accent: widget.accent,
                  ),
                ),
              ),
            ),
          ),
          if (corners != null) ...[
            Positioned(
              left: place(corners.$1 - const Offset(16, 16)).dx,
              top: place(corners.$1 - const Offset(16, 16)).dy,
              child: _CornerButton(
                key: const Key('photobooth-sticker-delete'),
                color: widget.accent,
                icon: Icons.close_rounded,
                semanticLabel: '스티커 지우기',
                onTap: () => widget.onDelete(selected!.id),
              ),
            ),
            Positioned(
              left: place(corners.$2 - const Offset(16, 16)).dx,
              top: place(corners.$2 - const Offset(16, 16)).dy,
              child: GestureDetector(
                key: const Key('photobooth-sticker-handle'),
                dragStartBehavior: DragStartBehavior.down,
                onPanStart: (d) => _onHandleStart(
                    d,
                    k,
                    place(corners.$2 - const Offset(16, 16)) +
                        const Offset(16, 16)),
                onPanUpdate: (d) => _onHandleUpdate(
                    d,
                    k,
                    place(corners.$2 - const Offset(16, 16)) +
                        const Offset(16, 16)),
                onPanEnd: (_) => _onScaleEnd(),
                child: _CornerButton(
                  color: widget.accent,
                  icon: Icons.open_in_full_rounded,
                  semanticLabel: '스티커 크기·각도 바꾸기',
                ),
              ),
            ),
          ],
        ],
      );
    });
  }

  /// 고른 스티커 상자의 왼쪽 위(지우기)와 오른쪽 아래(손잡이) 꼭짓점, 상자 좌표.
  (Offset, Offset) _cornersLocal(PlacedSticker s, double k) {
    final cell = _cell(s.cell);
    final c = s.centerIn(cell);
    final size = s.sizeIn(cell);
    // 작은 스티커도 지우기·손잡이 버튼이 겹치지 않게 상자를 화면에서 최소 52px로 본다.
    final hw = math.max(size.width / 2 + 6 / k, 26 / k);
    final hh = math.max(size.height / 2 + 6 / k, 26 / k);
    final tl = c + _rotate(Offset(-hw, -hh), s.rotation);
    final br = c + _rotate(Offset(hw, hh), s.rotation);
    return (_toLocal(tl, k), _toLocal(br, k));
  }
}

Offset _rotate(Offset v, double a) {
  final cs = math.cos(a), sn = math.sin(a);
  return Offset(v.dx * cs - v.dy * sn, v.dx * sn + v.dy * cs);
}

class _CornerButton extends StatelessWidget {
  const _CornerButton({
    super.key,
    required this.color,
    required this.icon,
    required this.semanticLabel,
    this.onTap,
  });

  final Color color;
  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x40000000))],
      ),
      child: Icon(icon, size: 17, color: Colors.white),
    );
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: onTap == null
          ? body
          : GestureDetector(
              onTap: onTap, behavior: HitTestBehavior.opaque, child: body),
    );
  }
}

class _StickerPainter extends CustomPainter {
  _StickerPainter({
    required this.stickers,
    required this.format,
    required this.region,
    required this.k,
    required this.selected,
    required this.targetCell,
    required this.accent,
  });

  final List<PlacedSticker> stickers;
  final StripFormat format;
  final Rect region;
  final double k;
  final PlacedSticker? selected;
  final int? targetCell;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(k);
    canvas.translate(-region.left, -region.top);
    final papers = format.papers;
    for (var p = 0; p < papers.length; p++) {
      final place = papers[p];
      for (var i = 0; i < StripLayout.cells.length; i++) {
        final cell = place.map(StripLayout.cells[i]);
        if (!region.overlaps(cell)) continue;
        final rrect = RRect.fromRectAndRadius(
            cell, Radius.circular(StripLayout.cellRadius * place.scale));
        if (p == 0 && i == targetCell && region != cell) {
          canvas.drawRRect(
              rrect.deflate(3 / k),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2.5 / k
                ..color = accent.withValues(alpha: 0.7));
        }
        canvas.save();
        canvas.clipRRect(rrect);
        for (final s in stickers) {
          if (s.cell == i) paintPlacedSticker(canvas, s, cell);
        }
        canvas.restore();
      }
    }
    final s = selected;
    if (s != null) {
      final cell = format.cellRect(s.cell);
      final c = s.centerIn(cell);
      final sz = s.sizeIn(cell);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(s.rotation);
      final r = Rect.fromCenter(
          center: Offset.zero,
          width: sz.width + 12 / k,
          height: sz.height + 12 / k);
      canvas.drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5 / k
            ..color = const Color(0xB3FFFFFF));
      canvas.drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 / k
            ..color = accent);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StickerPainter old) =>
      old.stickers != stickers ||
      old.format != format ||
      old.region != region ||
      old.k != k ||
      old.selected != selected ||
      old.targetCell != targetCell ||
      old.accent != accent;
}
