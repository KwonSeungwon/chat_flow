import 'package:flutter/material.dart';

import 'photo_filter.dart';

/// 필터 고르기. 견본 원(살구·빨강·초록·파랑 네 조각)에 실제 색행렬을 입혀 보여 준다.
class FilterPicker extends StatelessWidget {
  const FilterPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.ink,
    required this.subInk,
  });

  final PhotoFilter selected;
  final ValueChanged<PhotoFilter> onChanged;
  final Color ink;
  final Color subInk;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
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
