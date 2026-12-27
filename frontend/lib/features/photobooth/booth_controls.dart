import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'booth_theme.dart';
import 'photo_filter.dart';
import 'stickers.dart';

/// 필터 고르기. 견본 원(살구·빨강·초록·파랑 네 조각)에 실제 색행렬을 입혀 보여 준다.
class FilterPicker extends StatelessWidget {
  const FilterPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.ink,
    required this.subInk,
    this.trailing = const [],
    this.alignment = WrapAlignment.center,
  });

  final PhotoFilter selected;
  final ValueChanged<PhotoFilter> onChanged;
  final Color ink;
  final Color subInk;

  /// 필터 뒤에 같은 줄로 붙이는 버튼(반짝이·눈 켜기).
  final List<Widget> trailing;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    // 좁은 칸에서는 두 줄로 접힌다.
    return Wrap(
      alignment: alignment,
      runSpacing: 4,
      children: [
        for (final f in PhotoFilter.values)
          _FilterOption(
            key: Key('photobooth-filter-${f.name}'),
            filter: f,
            selected: f == selected,
            ink: ink,
            subInk: subInk,
            onTap: () => onChanged(f),
          ),
        ...trailing,
      ],
    );
  }
}

class _FilterOption extends StatelessWidget {
  const _FilterOption({
    super.key,
    required this.filter,
    required this.selected,
    required this.ink,
    required this.subInk,
    required this.onTap,
  });

  final PhotoFilter filter;
  final bool selected;
  final Color ink;
  final Color subInk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget swatch = const DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(colors: [
          Color(0xFFEBB99C),
          Color(0xFFC8323C),
          Color(0xFF2F7D55),
          Color(0xFF3E64B0),
          Color(0xFFEBB99C),
        ]),
      ),
    );
    final cf = filter.colorFilter;
    if (cf != null) swatch = ColorFiltered(colorFilter: cf, child: swatch);
    return Semantics(
      button: true,
      selected: selected,
      label: '${filter.label} 필터',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 34,
                height: 34,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: selected ? ink : ink.withValues(alpha: 0.25),
                      width: selected ? 2.5 : 1),
                ),
                child: swatch,
              ),
              const SizedBox(height: 3),
              Text(filter.label,
                  style: TextStyle(
                      color: selected ? ink : subInk,
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      height: 1.1)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 촬영 타이머 고르기. 촬영 화면(어두운 바탕)에 맞춘 작은 알약 버튼 묶음.
class TimerPicker extends StatelessWidget {
  const TimerPicker({
    super.key,
    required this.choices,
    required this.selected,
    required this.enabled,
    required this.ink,
    required this.subInk,
    required this.onChanged,
  });

  final List<int> choices;
  final int selected;
  final bool enabled;
  final Color ink;
  final Color subInk;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final onInk = ThemeData.estimateBrightnessForColor(ink) == Brightness.dark
        ? Colors.white
        : const Color(0xFF17243F);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 18, color: subInk),
          const SizedBox(width: 4),
          for (final t in choices)
            Semantics(
              button: true,
              selected: t == selected,
              enabled: enabled,
              label: '타이머 $t초',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: InkWell(
                  onTap: enabled ? () => onChanged(t) : null,
                  borderRadius: BorderRadius.circular(22),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    // 손가락으로 누르기 쉽게 44 이상.
                    height: 44,
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t == selected ? ink : Colors.transparent,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: t == selected
                              ? ink
                              : ink.withValues(alpha: 0.35)),
                    ),
                    child: Text('$t초',
                        style: TextStyle(
                            color: t == selected ? onInk : ink,
                            fontSize: 15,
                            fontWeight: t == selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 효과(반짝이·눈) 켜기/끄기. 필터 견본과 같은 크기의 원에 효과 아이콘.
class EffectToggle extends StatelessWidget {
  const EffectToggle({
    super.key,
    required this.on,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.ink,
    required this.subInk,
    required this.onChanged,
  });

  final bool on;
  final IconData icon;
  final String label;
  final String semanticLabel;
  final Color ink;
  final Color subInk;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!on),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? ink : Colors.transparent,
                  border: Border.all(
                      color: on ? ink : ink.withValues(alpha: 0.35),
                      width: on ? 2.5 : 1),
                ),
                child: Icon(icon,
                    size: 19,
                    color: on
                        ? ThemeData.estimateBrightnessForColor(ink) ==
                                Brightness.dark
                            ? Colors.white
                            : const Color(0xFF17243F)
                        : subInk),
              ),
              const SizedBox(height: 3),
              Text(on ? '$label 켬' : '$label 끔',
                  style: TextStyle(
                      color: on ? ink : subInk,
                      fontSize: 12.5,
                      fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                      height: 1.1)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 스티커 고르기. 버튼마다 실제 스티커 그림을 그린다.
class StickerPalette extends StatelessWidget {
  const StickerPalette({
    super.key,
    required this.enabled,
    required this.accent,
    required this.border,
    required this.onPick,
    this.userImages = const [],
    this.onAddUserImage,
    this.onPickUserImage,
    this.pastExpanded = false,
    this.onTogglePast,
  });

  final bool enabled;
  final Color accent;
  final Color border;
  final ValueChanged<StickerKind> onPick;

  /// 이번 세션에 고른 내 이미지(최근 것이 앞). 눌러서 다시 붙인다.
  final List<ui.Image> userImages;

  /// 기기에서 이미지를 새로 고른다. null이면 내 이미지 버튼을 숨긴다.
  final VoidCallback? onAddUserImage;
  final ValueChanged<ui.Image>? onPickUserImage;

  /// 지난 시즌(크리스마스) 스티커 묶음을 폈는지와 펴기/접기.
  final bool pastExpanded;
  final VoidCallback? onTogglePast;

  Widget _tile({
    required Key key,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
    required Widget child,
    Color? outline,
  }) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
                color: outline ?? border, width: outline == null ? 1 : 1.5),
          ),
          child: InkWell(
            key: key,
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Opacity(opacity: enabled ? 1 : 0.4, child: child),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preset(StickerKind k) => _tile(
        key: Key('photobooth-sticker-${k.name}'),
        label: '${k.label} 스티커 붙이기',
        tooltip: k.label,
        onTap: () => onPick(k),
        child: CustomPaint(painter: _StickerIconPainter(k)),
      );

  @override
  Widget build(BuildContext context) {
    final add = onAddUserImage;
    final pickImage = onPickUserImage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _currentTiles(add, pickImage),
        const SizedBox(height: 10),
        PastSeasonToggle(
          key: const Key('photobooth-past-stickers'),
          label: '지난 시즌 크리스마스',
          detail: '스티커 ${StickerKind.past.length}개',
          expanded: pastExpanded,
          onTap: onTogglePast,
        ),
        if (pastExpanded) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final k in StickerKind.past) _preset(k)],
          ),
        ],
      ],
    );
  }

  Widget _currentTiles(
      VoidCallback? add, ValueChanged<ui.Image>? pickImage) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final k in StickerKind.current) _preset(k),
        if (add != null)
          _tile(
            key: const Key('photobooth-sticker-my-image'),
            label: '내 이미지 골라서 붙이기',
            tooltip: '내 이미지 (이 기기 안에서만 써요)',
            onTap: add,
            outline: accent,
            child: Icon(Icons.add_photo_alternate_rounded,
                color: accent, size: 24),
          ),
        if (pickImage != null)
          for (var i = 0; i < userImages.length; i++)
            _tile(
              key: Key('photobooth-my-image-$i'),
              label: '고른 내 이미지 ${i + 1} 붙이기',
              tooltip: '내 이미지',
              onTap: () => pickImage(userImages[i]),
              child: CustomPaint(painter: _UserImageIconPainter(userImages[i])),
            ),
      ],
    );
  }
}

/// 내 이미지 썸네일. 투명한 곳이 보이게 옅은 체크무늬 위에 비율을 지켜 그린다.
class _UserImageIconPainter extends CustomPainter {
  _UserImageIconPainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 6.0;
    final light = Paint()..color = const Color(0xFFF1F2F5);
    final dark = Paint()..color = const Color(0xFFDADDE3);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell),
            (x + y).isEven ? light : dark);
      }
    }
    final src =
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final fit = applyBoxFit(BoxFit.contain, src.size, size * 0.84);
    final dst = Alignment.center.inscribe(fit.destination, Offset.zero & size);
    canvas.drawImageRect(
        image, src, dst, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_UserImageIconPainter old) =>
      !identical(old.image, image);
}

class _StickerIconPainter extends CustomPainter {
  _StickerIconPainter(this.kind);

  final StickerKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.74;
    final h = w * kind.aspect;
    paintSticker(canvas, kind,
        Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h));
  }

  @override
  bool shouldRepaint(_StickerIconPainter old) => old.kind != kind;
}
