import 'package:flutter/material.dart';

/// 개발 위키던전의 밀리터리 팔레트. 올리브 드랩·카키·샌드·차콜에 신호용 앰버와
/// 경보 빨강을 더한다. 게임 그림(Flame 캔버스, SVG)도 같은 값을 쓴다.
abstract final class Mil {
  static const olive = Color(0xFF4B5320);
  static const oliveDark = Color(0xFF3A4119);
  static const oliveLight = Color(0xFF6B7A3A);
  static const oliveSoft = Color(0xFFB5C27F);
  static const khaki = Color(0xFFC3B091);
  static const khakiDark = Color(0xFF8F7D5C);
  static const sand = Color(0xFFE6DCC0);
  static const paper = Color(0xFFF1EBDA);
  static const charcoal = Color(0xFF2A2D26);
  static const gunmetal = Color(0xFF3B4035);
  static const night = Color(0xFF1C1E19);
  static const amber = Color(0xFFE3A72F);
  static const alert = Color(0xFFC0462F);
  static const phosphor = Color(0xFF9FD18B);
}

/// 밝기별 화면 색. 라이트는 샌드 종이, 다크는 차콜 위 올리브.
@immutable
class MilColors {
  const MilColors._({
    required this.page,
    required this.card,
    required this.cardMuted,
    required this.ink,
    required this.muted,
    required this.line,
    required this.mark,
  });

  /// 페이지 바탕.
  final Color page;

  /// 카드·패널 표면.
  final Color card;

  /// 아직 못 잡은 버그처럼 한 단계 가라앉은 표면.
  final Color cardMuted;
  final Color ink;
  final Color muted;
  final Color line;

  /// 글자로 쓰는 강조색(정답 수 등). 표면 위에서 4.5:1 이상.
  final Color mark;

  static const light = MilColors._(
    page: Color(0xFFEAE2CB),
    card: Mil.paper,
    cardMuted: Color(0xFFD8CFB6),
    ink: Mil.charcoal,
    muted: Color(0xFF5E5A4B),
    line: Color(0xFFC9BE9F),
    mark: Mil.olive,
  );

  static const dark = MilColors._(
    page: Mil.night,
    card: Color(0xFF272A23),
    cardMuted: Color(0xFF20221D),
    ink: Color(0xFFEDE6D2),
    muted: Color(0xFFADA78F),
    line: Color(0xFF41453A),
    mark: Mil.oliveSoft,
  );

  static MilColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// 앱 테마(글꼴 포함)를 이어받아 색만 밀리터리로 바꾼다.
ThemeData worldTheme(ThemeData base) {
  final dark = base.brightness == Brightness.dark;
  final c = dark ? MilColors.dark : MilColors.light;
  final primary = dark ? Mil.oliveSoft : Mil.olive;
  final onPrimary = dark ? Mil.charcoal : Colors.white;
  final scheme = ColorScheme.fromSeed(
    seedColor: Mil.olive,
    brightness: base.brightness,
  ).copyWith(
    primary: primary,
    onPrimary: onPrimary,
    secondary: Mil.amber,
    onSecondary: Mil.charcoal,
    error: Mil.alert,
    surface: c.card,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    outline: c.line,
  );
  const radius = BorderRadius.all(Radius.circular(4));
  final barBg = dark ? const Color(0xFF262922) : Mil.olive;
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: c.page,
    appBarTheme: AppBarTheme(
      backgroundColor: barBg,
      foregroundColor: Mil.sand,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: const IconThemeData(color: Mil.sand),
      actionsIconTheme: const IconThemeData(color: Mil.sand),
      // 스텐실 표찰처럼: 굵게, 자간을 벌린다.
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        color: Mil.sand,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size(64, 44),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle:
            const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.6),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(48, 44),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(48, 44),
        side: BorderSide(color: c.line),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: radius),
    ),
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(6))),
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: c.ink, fontWeight: FontWeight.w800, letterSpacing: 0.8),
    ),
    snackBarTheme: base.snackBarTheme.copyWith(
      backgroundColor: Mil.charcoal,
      contentTextStyle: const TextStyle(color: Mil.sand),
      actionTextColor: Mil.amber,
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(8))),
    ),
    popupMenuTheme: base.popupMenuTheme.copyWith(
      color: c.card,
      surfaceTintColor: Colors.transparent,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Mil.amber),
  );
}

/// 감싼 화면에 [worldTheme]을 씌운다. 라우트 빌더에서 페이지를 감싸야 페이지가
/// 띄우는 대화상자·시트도 같은 테마를 받는다.
class WorldTheme extends StatelessWidget {
  const WorldTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: worldTheme(Theme.of(context)), child: child);
}
