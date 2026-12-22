import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/api_response.dart';
import '../../core/network/dio_client.dart';
import '../../core/utils/apk_downloader.dart';
import '../../core/utils/inapp_browser.dart';
import '../../shared/playground/play_art.dart';
import '../../shared/playground/plays.dart';
import 'auth_provider.dart';
import 'browser_env_provider.dart';
import 'social_login_buttons.dart';

/// Gateway sign-up rule for usernames (after trim, 2–20 chars).
final _usernamePattern = RegExp(r'^[A-Za-z0-9가-힣_.\-]+$');

/// 로그인 화면은 앱 테마(다크/라이트)와 관계없이 파스텔 브랜드 팔레트로 고정한다.
class _P {
  static const ink = Color(0xFF24304D);
  static const inkSoft = Color(0xFF5B6788);
  static const muted = Color(0xFF6B7896);
  static const hint = Color(0xFF9AA6C2);
  static const line = Color(0xFFE3E8F2);
  static const tabBg = Color(0xFFF1F4FB);
  static const blue = Color(0xFF6C8CFF);
  static const blueDeep = Color(0xFF4F6EE6);
  static const violet = Color(0xFFA07BFF);
  static const error = Color(0xFFE5484D);
  static const shadow = Color(0x2E3B4A6B);
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  Uint8List? _profileImageBytes;
  String? _profileImageName;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _switchTab(bool register) {
    if (register == _isRegister) return;
    _formKey.currentState?.reset();
    _usernameCtrl.clear();
    _passwordCtrl.clear();
    _confirmCtrl.clear();
    setState(() => _isRegister = register);
  }

  Future<void> _pickProfileImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'gif', 'webp'],
      withData: true,
    );
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      if (file.bytes != null) {
        setState(() {
          _profileImageBytes = file.bytes;
          _profileImageName = file.name;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final notifier = ref.read(authProvider.notifier);
    if (_isRegister) {
      await notifier.register(username, password);
      // Upload profile image after successful registration.
      // 가입이 실패했으면 토큰이 없다 → 업로드가 401을 받고, 그 401이 authProvider를
      // 리셋해 방금 띄운 실패 사유까지 지워버린다. 반드시 성공을 먼저 확인한다.
      if (ref.read(authProvider).isAuthenticated &&
          _profileImageBytes != null &&
          _profileImageName != null) {
        try {
          final dioClient = ref.read(dioClientProvider);
          final formData = FormData.fromMap({
            'file': MultipartFile.fromBytes(
              _profileImageBytes!,
              filename: _profileImageName,
            ),
          });
          final resp = await dioClient.dio.post('/api/files/upload', data: formData);
          // 응답은 ApiResponse envelope다: {success, data:{fileUrl,...}}.
          // 최상위에서 찾으면 항상 null이라 아바타가 계정에 안 붙는다(파일만 고아로 남음).
          final fileUrl = apiResponseField<String>(resp.data, 'fileUrl');
          if (fileUrl != null) {
            await notifier.updateProfileImage(fileUrl);
          }
        } catch (_) {
          // Profile image upload failure is non-fatal
        }
      }
    } else {
      await notifier.login(username, password);
    }
  }

  /// Google은 인앱 브라우저의 OAuth를 403(disallowed_useragent)으로 막는다.
  /// 그 화면으로 보내지 말고 외부 브라우저 안내를 띄운다.
  void _startSocial(String path) {
    final env = ref.read(browserEnvProvider);
    if (env.inApp.isInApp && path.endsWith('/google')) {
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => SafeArea(
          child: Padding(
            key: const Key('inapp-sheet'),
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: _InAppNotice(
              env: env,
              title: '구글 로그인은 외부 브라우저에서 해 주세요',
              message: '앱 안 브라우저에서는 Google이 로그인을 막아요. '
                  '외부 브라우저에서 열거나 아이디로 가입해 주세요.',
            ),
          ),
        ),
      );
      return;
    }
    env.navigate(path);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    ref.listen<AuthState>(authProvider, (_, next) {
      if (next.isAuthenticated) {
        final redirect = GoRouterState.of(context).uri.queryParameters['redirect'];
        final safeRedirect = redirect != null &&
                redirect.isNotEmpty &&
                redirect.startsWith('/') &&
                !redirect.startsWith('//')
            ? redirect
            : '/chat';
        context.go(safeRedirect);
      }
    });

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFEEF4FF), Color(0xFFFDF3E7)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 700;
            // 가로로 누운 폰처럼 낮은 화면: 그림을 빼서 입력칸이 첫 화면에 들어오게 한다.
            // 키보드가 올라와 줄어든 높이(c.maxHeight)가 아니라 창 높이로 정해야
            // 세로 폰에서 입력칸을 눌렀을 때 레이아웃이 튀지 않는다.
            final short = MediaQuery.sizeOf(context).height < 560;
            final form = _buildForm(auth);
            final card = Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(wide ? 24 : 20),
                boxShadow: const [
                  BoxShadow(color: _P.shadow, blurRadius: 30, offset: Offset(0, 10)),
                ],
              ),
              child: wide
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                              flex: 11,
                              child: _Hero(wide: true, showArt: !short)),
                          Expanded(
                            flex: 10,
                            child: ConstrainedBox(
                              constraints:
                                  BoxConstraints(minHeight: short ? 0 : 540),
                              child: Center(child: form),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [_Hero(wide: false, showArt: !short), form],
                    ),
            );
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(wide && !short ? 32 : 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1040 : 480),
                  child: card,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildForm(AuthState auth) {
    // 제공자 단계에서 실패하면 gateway가 /login?socialError=1로 돌려보낸다.
    final socialFailed =
        GoRouterState.of(context).uri.queryParameters['socialError'] == '1';
    final errorText = auth.error ??
        (socialFailed && !_isRegister ? '소셜 로그인에 실패했어요. 다시 시도해 주세요.' : null);
    final env = ref.watch(browserEnvProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (env.inApp.isInApp) ...[
              Container(
                key: const Key('inapp-banner'),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF6E5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF5D9A6)),
                ),
                child: _InAppNotice(
                  env: env,
                  message: '앱 안 브라우저에서는 구글 로그인이 막혀요. '
                      '아이디로 가입하거나 외부 브라우저에서 열어 주세요.',
                ),
              ),
              const SizedBox(height: 16),
            ],
            _TabToggle(isRegister: _isRegister, onChanged: _switchTab),
            const SizedBox(height: 18),
            if (_isRegister) ...[
              Center(child: _avatarPicker()),
              const SizedBox(height: 14),
            ],
            _PastelField(
              controller: _usernameCtrl,
              label: '아이디',
              action: TextInputAction.next,
              validator: (v) {
                if (v == null || v.trim().length < 2) {
                  return '아이디는 2자 이상으로 해 주세요';
                }
                // Sign-up only: mirrors the gateway rule. Login keeps accepting
                // older names created before the rule.
                if (_isRegister) {
                  final name = v.trim();
                  if (name.contains(RegExp(r'\s'))) {
                    return '아이디에는 띄어쓰기를 쓸 수 없어요';
                  }
                  if (name.length > 20) return '아이디는 20자 이하로 해 주세요';
                  if (!_usernamePattern.hasMatch(name)) {
                    return '아이디는 영문, 숫자, 한글, _ . - 만 쓸 수 있어요';
                  }
                }
                return null;
              },
            ),
            // 서버 규칙(gateway AuthService.USERNAME_PATTERN)과 같다. 오류가 나도 지우지 않는다.
            if (_isRegister)
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Text(
                  '2~20자 한글·영문·숫자·_ . -',
                  style: TextStyle(color: _P.muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 10),
            _PastelField(
              controller: _passwordCtrl,
              label: '비밀번호',
              obscure: _obscurePassword,
              action: _isRegister ? TextInputAction.next : TextInputAction.done,
              onSubmit: _isRegister ? null : (_) => _submit(),
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              validator: (v) {
                if (v == null || v.length < 8) {
                  return '비밀번호는 8자 이상으로 해 주세요';
                }
                return null;
              },
            ),
            if (_isRegister) ...[
              const SizedBox(height: 10),
              _PastelField(
                controller: _confirmCtrl,
                label: '비밀번호 확인',
                obscure: _obscureConfirm,
                action: TextInputAction.done,
                onSubmit: (_) => _submit(),
                onToggleObscure: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
                validator: (v) {
                  if (v != _passwordCtrl.text) {
                    return '비밀번호가 서로 달라요';
                  }
                  return null;
                },
              ),
            ],
            if (errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _P.error.withAlpha(18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _P.error.withAlpha(70)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: _P.error, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorText,
                        style: const TextStyle(color: _P.error, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            _GradientButton(
              label: _isRegister ? '회원가입' : '들어가기',
              loading: auth.isLoading,
              onPressed: auth.isLoading ? null : _submit,
            ),
            if (env.isWeb && !_isRegister) ...[
              const SizedBox(height: 16),
              const Row(children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('또는', style: TextStyle(color: _P.muted, fontSize: 12)),
                ),
                Expanded(child: Divider()),
              ]),
              const SizedBox(height: 12),
              SocialLoginButtons(onStart: _startSocial),
            ],
            const SizedBox(height: 14),
            const Text(
              '회원가입은 아이디와 비밀번호만 있으면 돼요',
              textAlign: TextAlign.center,
              style: TextStyle(color: _P.muted, fontSize: 13),
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: () => downloadApk('/gossiplog-app.apk'),
                  icon: const Icon(Icons.android, size: 18),
                  style: TextButton.styleFrom(foregroundColor: _P.muted),
                  label: const Text('Android 앱 받기', style: TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _avatarPicker() {
    return GestureDetector(
      onTap: _pickProfileImage,
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: _P.tabBg,
            backgroundImage:
                _profileImageBytes != null ? MemoryImage(_profileImageBytes!) : null,
            child: _profileImageBytes == null
                ? const Icon(Icons.person, size: 36, color: _P.hint)
                : null,
          ),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _P.blue,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// 인앱 브라우저 안내: 배너와 구글 버튼 안내 시트가 같이 쓴다
// ─────────────────────────────────────────────────────────────────
class _InAppNotice extends StatelessWidget {
  final BrowserEnv env;
  final String? title;
  final String message;
  const _InAppNotice({required this.env, this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final inApp = env.inApp;
    final menuHint = inApp.platform == UaPlatform.ios
        ? '안 열리면 오른쪽 위 ⋯ 메뉴에서 "외부 브라우저로 열기"나 "Safari로 열기"를 눌러 주세요.'
        : '안 열리면 오른쪽 위 ⋮ 메뉴에서 "외부 브라우저로 열기"를 눌러 주세요.';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(title!,
              style: const TextStyle(
                  color: _P.ink, fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
        ],
        Text(message, style: const TextStyle(color: _P.ink, fontSize: 14, height: 1.45)),
        const SizedBox(height: 4),
        Text(menuHint, style: const TextStyle(color: _P.muted, fontSize: 12, height: 1.4)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => env.navigate(externalOpenUrl(inApp, env.currentUrl())),
              icon: const Icon(Icons.open_in_browser, size: 18),
              style: TextButton.styleFrom(foregroundColor: _P.blueDeep),
              label: const Text('외부 브라우저로 열기',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            TextButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final navigator = Navigator.of(context);
                await Clipboard.setData(ClipboardData(
                    text: stripTrackingParams(env.currentUrl()).toString()));
                // 시트에서 복사했으면 시트를 닫아야 아래 스낵바가 가려지지 않는다.
                if (title != null) navigator.pop();
                messenger.showSnackBar(
                    const SnackBar(content: Text('링크를 복사했어요')));
              },
              icon: const Icon(Icons.link, size: 18),
              style: TextButton.styleFrom(foregroundColor: _P.inkSoft),
              label: const Text('링크 복사', style: TextStyle(fontSize: 14)),
            ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// 왼쪽(모바일은 위쪽) 히어로: 앱 이름, 한 줄 소개, 놀거리 태그, 광장 그림
// ─────────────────────────────────────────────────────────────────
class _Hero extends StatelessWidget {
  final bool wide;
  final bool showArt;
  const _Hero({required this.wide, this.showArt = true});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.35, -1),
          end: Alignment(0.35, 1),
          colors: [Color(0xFFE9F1FF), Color(0xFFFFF2E6)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding:
                EdgeInsets.fromLTRB(28, wide ? 34 : 26, 28, showArt ? 0 : 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gossiplog',
                  style: TextStyle(
                    color: _P.ink,
                    fontSize: wide ? 34 : 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '친구랑 수다 떨고 던전 깨고\n장부 쓰고 네컷 찍어요.',
                  style: TextStyle(color: _P.inkSoft, fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 14),
                // 네 놀거리를 같은 알약으로. 좁은 폰에서는 두 줄로 나뉜다.
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final p in Play.values) _Pill(p.tag)],
                ),
              ],
            ),
          ),
          if (showArt) ...[
            if (wide) const Spacer() else const SizedBox(height: 8),
            const PlazaScene(),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  const _Pill(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(color: Color(0x1A3B4A6B), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Text(text, style: const TextStyle(color: _P.blueDeep, fontSize: 13)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// 로그인 / 회원가입 탭
// ─────────────────────────────────────────────────────────────────
class _TabToggle extends StatelessWidget {
  final bool isRegister;
  final ValueChanged<bool> onChanged;
  const _TabToggle({required this.isRegister, required this.onChanged});

  Widget _tab(String label, bool selected, bool value) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              boxShadow: selected
                  ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))]
                  : null,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: selected ? _P.ink : _P.muted,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _P.tabBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _tab('로그인', !isRegister, false),
          const SizedBox(width: 6),
          _tab('회원가입', isRegister, true),
        ],
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const _GradientButton({required this.label, required this.loading, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(colors: [_P.blue, _P.violet]),
      ),
      child: SizedBox(
        height: 50,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _PastelField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool obscure;
  final TextInputAction action;
  final FormFieldValidator<String>? validator;
  final void Function(String)? onSubmit;
  final VoidCallback? onToggleObscure;

  const _PastelField({
    required this.controller,
    required this.label,
    this.obscure = false,
    this.action = TextInputAction.done,
    this.validator,
    this.onSubmit,
    this.onToggleObscure,
  });

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: 2),
      );

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      textInputAction: action,
      onFieldSubmitted: onSubmit,
      validator: validator,
      cursorColor: _P.blue,
      // 16 미만이면 iOS Safari가 입력칸을 누를 때 화면을 확대한다.
      style: const TextStyle(color: _P.ink, fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _P.hint, fontSize: 14),
        floatingLabelStyle: const TextStyle(color: _P.blueDeep),
        errorStyle: const TextStyle(color: _P.error),
        suffixIcon: onToggleObscure != null
            ? IconButton(
                icon: Icon(
                  obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20,
                  color: _P.hint,
                ),
                onPressed: onToggleObscure,
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        border: _border(_P.line),
        enabledBorder: _border(_P.line),
        focusedBorder: _border(_P.blue),
        errorBorder: _border(_P.error.withAlpha(150)),
        focusedErrorBorder: _border(_P.error),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    );
  }
}
