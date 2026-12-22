import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/playground/play_art.dart';
import '../../../shared/playground/plays.dart';
import 'bubbles/chat_bubble.dart' show bubbleRadius;
import 'create_room_dialog.dart';

/// 방을 고르지 않았을 때 보이는 로비. 네 놀거리를 같은 크기 카드 2x2로 놓는다.
/// 폰에서는 엄지가 닿는 아래쪽에 붙이고, 넓은 화면에서는 가운데에 둔다.
class LobbyPlaceholder extends StatelessWidget {
  const LobbyPlaceholder({super.key});

  void _open(BuildContext context, Play play) {
    final route = play.route;
    if (route == null) {
      showDialog(context: context, builder: (_) => const CreateRoomDialog());
    } else {
      context.push(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // chat_page의 isWide(768)와 같은 기준: 사이드바 없이 로비만 보이는 화면이면 아래로 붙인다.
    final compact = MediaQuery.sizeOf(context).width < 768;
    return LayoutBuilder(builder: (context, c) {
      const vPad = 24.0;
      const gap = 10.0;
      final gridWidth = (c.maxWidth - 32).clamp(0.0, 560.0);
      final cardWidth = (gridWidth - gap) / 2;
      final artHeight = (cardWidth * 0.42).clamp(64.0, 112.0);
      // 위쪽에 남는 자리가 넉넉하면 로그인 화면과 같은 광장 그림을 얹는다(낮은 화면에서는 뺀다).
      final scale = MediaQuery.textScalerOf(context);
      final cardHeight = artHeight + 33 + scale.scale(16) * 1.5 + scale.scale(13) * 1.35 * 2;
      final contentHeight = 72 + cardHeight * 2 + gap;
      final sceneWidth = gridWidth.clamp(0.0, 360.0);
      final showScene =
          c.maxHeight - vPad * 2 >= contentHeight + sceneWidth / 2 + 40;
      Widget cardFor(Play p) => Expanded(
            child: _PlayCard(
                play: p, artHeight: artHeight, onTap: () => _open(context, p)),
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: vPad),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: (c.maxHeight - vPad * 2).clamp(0, double.infinity)),
          child: Align(
            alignment: compact ? Alignment.bottomCenter : Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showScene) ...[
                    Center(
                      child: SizedBox(width: sceneWidth, child: const PlazaScene()),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '오늘은 뭐 하고 놀까요?',
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '친구를 불러 같이 하는 놀거리 네 가지예요',
                          style: TextStyle(
                            color: dark ? AppColors.darkTextSoft : AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    cardFor(Play.chat),
                    const SizedBox(width: gap),
                    cardFor(Play.dungeon),
                  ]),
                  const SizedBox(height: gap),
                  Row(children: [
                    cardFor(Play.ledger),
                    const SizedBox(width: gap),
                    cardFor(Play.photobooth),
                  ]),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _PlayCard extends StatelessWidget {
  final Play play;
  final double artHeight;
  final VoidCallback onTap;

  const _PlayCard({required this.play, required this.artHeight, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = ChatPalette.of(context);
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final accent = play.accent(brightness);
    // 채팅방의 상대 말풍선과 같은 모양·색(왼쪽 위만 뾰족).
    final radius = bubbleRadius(isMine: false, isFirstInGroup: true);
    const blurbSize = 13.0;
    const blurbHeight = 1.35;
    // 설명은 늘 두 줄 자리를 잡아 네 카드 높이를 맞춘다.
    final blurbBox =
        MediaQuery.textScalerOf(context).scale(blurbSize) * blurbHeight * 2;
    final badge = play.badge;
    return MergeSemantics(
      child: Semantics(
        container: true,
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                  color: palette.bubbleShadow,
                  blurRadius: 8,
                  offset: const Offset(0, 2)),
            ],
          ),
          child: Material(
            color: palette.otherBubble,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: artHeight,
                      decoration: BoxDecoration(
                        color: accent.withAlpha(dark ? 40 : 28),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: PlayMotif(play),
                            ),
                          ),
                          if (badge != null)
                            Positioned(
                              top: 6,
                              right: 6,
                              // 스크린리더는 배지를 설명 뒤에 읽는다(아래 Semantics).
                              child: ExcludeSemantics(child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: play.color,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  badge,
                                  style: const TextStyle(
                                      color: Color(0xFFFFF8EC),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700),
                                ),
                              )),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Icon(play.icon, size: 17, color: accent),
                          const SizedBox(width: 5),
                          // 글자를 키운 좁은 폰에서도 이름이 잘리지 않게 줄여서 맞춘다.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                play.title,
                                maxLines: 1,
                                style: TextStyle(
                                    color: palette.onOtherBubble,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SizedBox(
                        height: blurbBox,
                        child: Text(
                          play.blurb,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: dark ? AppColors.darkTextSoft : AppColors.muted,
                              fontSize: blurbSize,
                              height: blurbHeight),
                        ),
                      ),
                    ),
                    if (badge != null) Semantics(label: badge),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
