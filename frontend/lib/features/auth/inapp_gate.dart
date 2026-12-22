import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/inapp_browser.dart';
import 'browser_env_provider.dart';

/// 앱을 인앱 브라우저(인스타그램·카카오톡 등)로 처음 열었을 때 외부 브라우저로 보낸다.
///
/// 첫 로드에 한 번 자동으로 보내 보고(안드로이드 크롬 intent·카카오톡·LINE), 보낼 방법이 없거나
/// 1.5초 지나도 페이지가 그대로면 전체 화면 안내를 띄운다. 시도와 "여기서 계속"은 sessionStorage에
/// 남겨 같은 탭에서는 다시 보내거나 띄우지 않는다. 기록을 남길 수 없으면 무한 이동을 막으려고
/// 자동 이동을 하지 않는다. 일반 브라우저와 APK에서는 [child]만 그린다.
class InAppBrowserGate extends ConsumerStatefulWidget {
  final Widget child;
  const InAppBrowserGate({super.key, required this.child});

  @override
  ConsumerState<InAppBrowserGate> createState() => _InAppBrowserGateState();
}

class _InAppBrowserGateState extends ConsumerState<InAppBrowserGate> {
  static const _triedKey = 'gl_inapp_redirect_tried';
  static const _dismissedKey = 'gl_inapp_dismissed';
  static const _guideDelay = Duration(milliseconds: 1500);

  Timer? _timer;
  bool _showGuide = false;

  @override
  void initState() {
    super.initState();
    final env = ref.read(browserEnvProvider);
    final inApp = env.inApp;
    if (!inApp.isInApp) return;
    // 소셜 로그인 콜백은 일회용 code를 교환하는 중이다. 다른 브라우저로 넘기면 교환이 깨진다.
    final url = env.currentUrl();
    if (url.path == '/social-callback' || url.fragment.startsWith('/social-callback')) return;
    try {
      if (env.readSession(_dismissedKey) != null) return;
    } catch (_) {}
    final auto = autoRedirectUrl(inApp, url);
    if (auto != null && _markTried(env)) {
      env.navigate(auto);
      _timer = Timer(_guideDelay, () {
        if (mounted) setState(() => _showGuide = true);
      });
      return;
    }
    _showGuide = true;
  }

  /// 이 탭에서 처음 시도하는 것이고 그 사실을 남겼을 때만 true.
  bool _markTried(BrowserEnv env) {
    try {
      if (env.readSession(_triedKey) != null) return false;
      env.writeSession(_triedKey, '1');
      return true;
    } catch (_) {
      return false;
    }
  }

  void _dismiss() {
    _timer?.cancel();
    try {
      ref.read(browserEnvProvider).writeSession(_dismissedKey, '1');
    } catch (_) {}
    setState(() => _showGuide = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_showGuide) return widget.child;
    return Stack(children: [
      // 터치는 안내가 막는다. 스크린리더도 가려진 화면을 읽지 않게 한다.
      ExcludeSemantics(child: widget.child),
      Positioned.fill(
        child: _InAppGuide(env: ref.read(browserEnvProvider), onContinue: _dismiss),
      ),
    ]);
  }
}

// 로그인 화면(하늘→살구 파스텔)과 같은 톤. 다크는 같은 색상을 어둡게 눌렀다.
class _Palette {
  final List<Color> bg;
  final Color card, ink, muted, accent, accentInk, line, highlight;
  const _Palette({
    required this.bg,
    required this.card,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.accentInk,
    required this.line,
    required this.highlight,
  });

  static const light = _Palette(
    bg: [Color(0xFFEEF4FF), Color(0xFFFDF3E7)],
    card: Colors.white,
    ink: Color(0xFF24304D),
    muted: Color(0xFF5B6788),
    accent: Color(0xFF4F6EE6),
    accentInk: Colors.white,
    line: Color(0xFFE3E8F2),
    highlight: Color(0xFFFFB86B),
  );

  static const dark = _Palette(
    bg: [Color(0xFF161C2E), Color(0xFF2A2129)],
    card: Color(0xFF232A3F),
    ink: Color(0xFFEDF1FA),
    muted: Color(0xFFAEB8D0),
    accent: Color(0xFF8FA6FF),
    accentInk: Color(0xFF111827),
    line: Color(0xFF3A4360),
    highlight: Color(0xFFFFB86B),
  );
}

/// 앱별 메뉴 위치 안내. [glyph]는 메뉴 버튼 모양, [item]은 눌러야 할 메뉴 이름.
({IconData glyph, String where, String item}) _menuHint(InAppBrowser b) {
  if (b.platform == UaPlatform.android) {
    return (glyph: Icons.more_vert, where: '오른쪽 위 ⋮', item: '다른 브라우저로 열기');
  }
  return switch (b.kind) {
    InAppKind.instagram =>
      (glyph: Icons.more_horiz, where: '오른쪽 위 ⋯', item: '외부 브라우저로 열기'),
    InAppKind.kakaotalk =>
      (glyph: Icons.more_horiz, where: '오른쪽 아래 ⋯', item: '다른 브라우저로 열기'),
    _ => (glyph: Icons.more_horiz, where: '화면의 ⋯', item: '외부 브라우저로 열기'),
  };
}

class _InAppGuide extends StatefulWidget {
  final BrowserEnv env;
  final VoidCallback onContinue;
  const _InAppGuide({required this.env, required this.onContinue});

  @override
  State<_InAppGuide> createState() => _InAppGuideState();
}

class _InAppGuideState extends State<_InAppGuide> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(
        ClipboardData(text: stripTrackingParams(widget.env.currentUrl()).toString()));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).brightness == Brightness.dark ? _Palette.dark : _Palette.light;
    final inApp = widget.env.inApp;
    final openUrl = browserOpenUrl(inApp.platform, widget.env.currentUrl());
    final browserName = inApp.platform == UaPlatform.ios ? 'Safari' : 'Chrome';
    final hint = _menuHint(inApp);
    const big = Size.fromHeight(56);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

    return Material(
      key: const Key('inapp-guide'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.bg,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
                        child: Icon(Icons.open_in_new_rounded, size: 30, color: p.accent),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text('외부 브라우저에서 열어 주세요',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: p.ink, fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Text('앱 안 브라우저에서는 일부 로그인이 막혀요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 16, height: 1.5)),
                    const SizedBox(height: 24),
                    if (openUrl != null) ...[
                      FilledButton.icon(
                        onPressed: () => widget.env.navigate(openUrl),
                        style: FilledButton.styleFrom(
                            minimumSize: big,
                            shape: shape,
                            backgroundColor: p.accent,
                            foregroundColor: p.accentInk),
                        icon: const Icon(Icons.open_in_browser, size: 22),
                        label: Text(
                            inApp.platform == UaPlatform.ios ? 'Safari로 열기' : 'Chrome으로 열기',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 10),
                    ],
                    OutlinedButton.icon(
                      onPressed: _copy,
                      style: OutlinedButton.styleFrom(
                          minimumSize: big,
                          shape: shape,
                          backgroundColor: p.card,
                          foregroundColor: p.ink,
                          side: BorderSide(color: p.line)),
                      icon: Icon(_copied ? Icons.check_rounded : Icons.link, size: 22),
                      label: Text(_copied ? '복사했어요' : '링크 복사',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    ),
                    if (_copied) ...[
                      const SizedBox(height: 6),
                      Text('$browserName 주소창에 붙여 넣으세요.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 16)),
                    ],
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('버튼으로 안 열리면',
                              style: TextStyle(
                                  color: p.ink, fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          _MenuPicture(palette: p, glyph: hint.glyph, item: hint.item),
                          const SizedBox(height: 12),
                          Text('① ${hint.where} 메뉴를 누르고\n② "${hint.item}"를 고르세요.',
                              style: TextStyle(color: p.ink, fontSize: 16, height: 1.55)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextButton(
                      onPressed: widget.onContinue,
                      style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(52), foregroundColor: p.muted),
                      child: const Text('그냥 여기서 계속',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline)),
                    ),
                    Text('아이디 가입·로그인은 여기서도 돼요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 16)),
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

/// 인앱 브라우저 윗부분과 펼친 메뉴를 도형으로 그린 그림. 외부 이미지를 쓰지 않는다.
class _MenuPicture extends StatelessWidget {
  final _Palette palette;
  final IconData glyph;
  final String item;
  const _MenuPicture({required this.palette, required this.glyph, required this.item});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final screen = Color.alphaBlend(p.line.withValues(alpha: 0.35), p.card);
    Widget badge(String n) => Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.highlight, shape: BoxShape.circle),
          child: Text(n,
              style: const TextStyle(
                  color: Color(0xFF3A2A12), fontSize: 13, fontWeight: FontWeight.w800)),
        );

    return ExcludeSemantics(
      child: Container(
        height: 170,
        decoration: BoxDecoration(
          color: screen,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          // 인앱 브라우저 상단 바: 닫기, 주소, 메뉴 버튼
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 44,
            child: Container(
              color: p.card,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                Icon(Icons.close, size: 20, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 24,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                        color: screen, borderRadius: BorderRadius.circular(12)),
                    child: Text('app.gossiplog.com',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: p.highlight, width: 2.5),
                  ),
                  child: Icon(glyph, size: 20, color: p.ink),
                ),
              ]),
            ),
          ),
          Positioned(right: 36, top: 4, child: badge('1')),
          // 펼친 메뉴
          Positioned(
            right: 10,
            top: 52,
            width: 200,
            child: Container(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(color: Color(0x26000000), blurRadius: 10, offset: Offset(0, 3))
                ],
              ),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                _fakeRow(p, width: 90),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: p.highlight.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.highlight, width: 1.5),
                  ),
                  child: Row(children: [
                    Icon(Icons.open_in_browser, size: 18, color: p.ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(item,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: p.ink, fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
                _fakeRow(p, width: 70),
              ]),
            ),
          ),
          Positioned(right: 196, top: 92, child: badge('2')),
        ]),
      ),
    );
  }

  /// 다른 메뉴 항목 자리(회색 막대).
  Widget _fakeRow(_Palette p, {required double width}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(children: [
          Container(
            width: width,
            height: 10,
            decoration:
                BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(5)),
          ),
        ]),
      );
}
