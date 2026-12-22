import 'package:flutter/material.dart';

/// 앱의 네 놀거리. 로그인 소개, 로비 카드, 채팅 앱바 진입점이 같은 이름·아이콘·색을 쓰도록 한곳에 둔다.
enum Play {
  chat(
    title: '새 채팅방',
    tag: '💬 채팅',
    blurb: '방을 열고 친구를 불러요',
    icon: Icons.add_comment_outlined,
    route: null,
    color: Color(0xFF4F6EE6),
    darkColor: Color(0xFF8EA4FF),
  ),
  dungeon(
    title: '개발 위키던전',
    tag: '🪖 개발 위키던전',
    blurb: '퀴즈 풀며 작전 구역 8곳을 돌파해요',
    icon: Icons.military_tech_outlined,
    route: '/world',
    color: Color(0xFFD64B3F),
    darkColor: Color(0xFFFF8A7D),
  ),
  ledger(
    title: '공동 장부',
    tag: '📒 공동 장부',
    blurb: '누가 뭘 냈는지 같이 봐요',
    icon: Icons.account_balance_wallet_outlined,
    route: '/ledger',
    color: Color(0xFF3E8A5D),
    darkColor: Color(0xFF7CC79A),
  ),
  photobooth(
    title: '크리스마스 네컷',
    tag: '📸 크리스마스 네컷',
    blurb: '8장 찍고 4장 골라 꾸며요',
    icon: Icons.photo_camera_front_outlined,
    route: '/photobooth',
    color: Color(0xFFB3242D),
    darkColor: Color(0xFFF07A80),
    badge: '12월 한정',
  );

  const Play({
    required this.title,
    required this.tag,
    required this.blurb,
    required this.icon,
    required this.route,
    required this.color,
    required this.darkColor,
    this.badge,
  });

  final String title;

  /// 로그인 소개 태그(이모지 + 이름).
  final String tag;
  final String blurb;
  final IconData icon;

  /// 채팅은 화면 이동 대신 새 방 만들기 창을 띄우므로 null.
  final String? route;
  final Color color;
  final Color darkColor;
  final String? badge;

  Color accent(Brightness b) => b == Brightness.dark ? darkColor : color;

  /// 앱바·메뉴에서 화면을 옮겨 들어가는 놀거리(채팅은 지금 화면이라 빠진다).
  static const routed = [dungeon, ledger, photobooth];
}
