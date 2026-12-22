import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'state/game_models.dart';
import 'world_theme.dart';

/// 기지에 처음 들어올 때(또는 기지 메뉴의 "캐릭터 바꾸기") 뜨는 요원 선택
/// 카드(입소 신고서). 화면 전체를 덮어 뒤의 기지가 탭을 받지 않게 한다.
class LookPicker extends StatefulWidget {
  const LookPicker({
    super.key,
    required this.initial,
    required this.onPick,
    this.saving = false,
    this.onCancel,
  });

  final StudentLook initial;
  final ValueChanged<StudentLook> onPick;

  /// 저장 중이면 입소 버튼을 막는다.
  final bool saving;

  /// 있으면 닫기 버튼을 보인다(이미 고른 사람이 다시 열었을 때).
  final VoidCallback? onCancel;

  @override
  State<LookPicker> createState() => _LookPickerState();
}

class _LookPickerState extends State<LookPicker> {
  late StudentLook _look = widget.initial;

  @override
  Widget build(BuildContext context) {
    final c = MilColors.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(color: Color(0x8C14150F), dismissible: false),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: c.line),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x59000000),
                        blurRadius: 40,
                        offset: Offset(0, 12)),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 신고서 머리 띠.
                    Container(
                      color: Mil.olive,
                      padding: EdgeInsets.fromLTRB(
                          22, 14, widget.onCancel != null ? 6 : 22, 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '어떤 요원으로 입소할까요?',
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: Mil.sand),
                            ),
                          ),
                          if (widget.onCancel != null)
                            IconButton(
                              icon: const Icon(Icons.close_rounded),
                              color: Mil.sand,
                              tooltip: '닫기',
                              onPressed: widget.onCancel,
                            ),
                        ],
                      ),
                    ),
                    Container(height: 4, color: Mil.amber),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '나중에 기지 메뉴에서 바꿀 수 있어요.',
                            style: TextStyle(fontSize: 13, color: c.muted),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              for (final look in StudentLook.values) ...[
                                if (look != StudentLook.values.first)
                                  const SizedBox(width: 14),
                                Expanded(
                                  child: _LookCard(
                                    look: look,
                                    selected: look == _look,
                                    onTap: () => setState(() => _look = look),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1),
                            ),
                            onPressed: widget.saving
                                ? null
                                : () => widget.onPick(_look),
                            child: const Text('이 요원으로 입소'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LookCard extends StatelessWidget {
  const _LookCard(
      {required this.look, required this.selected, required this.onTap});

  final StudentLook look;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = MilColors.of(context);
    final (label, halo) = switch (look) {
      StudentLook.boy => ('남자 요원', const Color(0xFFD3DAB2)),
      StudentLook.girl => ('여자 요원', const Color(0xFFE3D5B0)),
    };
    final picked = Theme.of(context).brightness == Brightness.dark
        ? Mil.oliveSoft
        : Mil.olive;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
          decoration: BoxDecoration(
            color: c.page,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: selected ? picked : c.line,
              width: selected ? 2.5 : 1.5,
            ),
          ),
          child: Column(
            children: [
              // 증명사진 칸.
              Container(
                width: 104,
                height: 104,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: halo,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                      color: selected ? Mil.amber : Colors.transparent,
                      width: 2),
                ),
                child: SvgPicture.asset(
                  'assets/world/student_${look.name}_down.svg',
                  height: 84,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: 0.4,
                  color: selected ? picked : c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
