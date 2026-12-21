import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import 'bubbles/chat_bubble.dart' show bubbleRadius;
import 'create_room_dialog.dart';

/// 방을 고르지 않았을 때 보이는 로비. 네 진입점을 채팅방 말풍선 모양 타일로 쌓는다.
/// 폰에서는 채팅방처럼 아래(엄지 쪽)에 붙이고, 넓은 화면에서는 가운데에 둔다.
class LobbyPlaceholder extends StatelessWidget {
  const LobbyPlaceholder({super.key});

  // 아이콘 색은 로그인 화면 마을 그림(파란 지붕, 빨간 지붕, 잔디)에서 가져왔다.
  static const _dungeonColor = Color(0xFFE85C50);
  static const _ledgerColor = Color(0xFF4E9A6C);
  // 크리스마스 네컷 프레임의 전구에서 가져온 금빛.
  static const _photoboothColor = Color(0xFFD9962B);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = ChatPalette.of(context);
    // chat_page의 isWide(768)와 같은 기준: 사이드바 없이 로비만 보이는 화면이면 아래로 붙인다.
    final compact = MediaQuery.sizeOf(context).width < 768;
    return LayoutBuilder(builder: (context, c) {
      const vPad = 24.0;
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: vPad),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: (c.maxHeight - vPad * 2).clamp(0, double.infinity)),
          child: Align(
            alignment: compact ? Alignment.bottomCenter : Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: palette.pill,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text('아직 들어간 방이 없어요',
                          style:
                              TextStyle(color: palette.onPill, fontSize: 12)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      '오늘은 뭐 할까요?',
                      style: TextStyle(
                        color: colorScheme.onSurface,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _EntryTile(
                    icon: Icons.add_comment_rounded,
                    iconColor: AppColors.blueDeep,
                    title: '새 채팅방 만들기',
                    subtitle: '방을 열고 친구를 불러 바로 떠들어요',
                    primary: true,
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => const CreateRoomDialog(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _EntryTile(
                    icon: Icons.castle_rounded,
                    iconColor: _dungeonColor,
                    title: '위키 던전',
                    subtitle: '문제를 풀면서 건물 8개를 졸업해요',
                    onTap: () => context.push('/world'),
                  ),
                  const SizedBox(height: 8),
                  _EntryTile(
                    icon: Icons.account_balance_wallet_rounded,
                    iconColor: _ledgerColor,
                    title: '공동 장부',
                    subtitle: '누가 무엇을 냈는지 둘이 같이 봐요',
                    onTap: () => context.push('/ledger'),
                  ),
                  const SizedBox(height: 8),
                  _EntryTile(
                    icon: Icons.photo_camera_front_rounded,
                    iconColor: _photoboothColor,
                    title: '크리스마스 네컷',
                    subtitle: '폰 하나로 둘이 네 장 찍고 크리스마스 프레임으로 저장해요',
                    onTap: () => context.push('/photobooth'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _EntryTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool primary;
  final VoidCallback onTap;

  const _EntryTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ChatPalette.of(context);
    final radius = bubbleRadius(isMine: false, isFirstInGroup: true);
    // 만들기는 내 말풍선 색, 나머지는 상대 말풍선 색. 채팅방과 같은 두 색만 쓴다.
    final bg = primary ? palette.myBubble : palette.otherBubble;
    final fg = primary ? palette.onMyBubble : palette.onOtherBubble;
    final sub = primary ? palette.onMyBubble.withAlpha(180) : palette.meta;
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
            color: bg,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primary
                            ? Colors.white.withAlpha(170)
                            : iconColor.withAlpha(30),
                      ),
                      child: Icon(icon, size: 21, color: iconColor),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: TextStyle(
                                  color: fg,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: sub, fontSize: 13, height: 1.35)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      primary ? Icons.add_rounded : Icons.chevron_right_rounded,
                      color: primary ? fg : palette.meta,
                      size: 22,
                    ),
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
