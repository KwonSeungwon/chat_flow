import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'booth_camera.dart';
import 'booth_controls.dart';
import 'booth_theme.dart';
import 'knit_patterns.dart';
import 'photo_filter.dart';
import 'photo_input.dart';
import 'face_finder.dart';
import 'snowfall.dart';
import 'sticker_canvas.dart';
import 'stickers.dart';
import 'strip_composer.dart';
import 'strip_share.dart';
import 'user_images.dart';

enum _Stage { capture, pick, result }

/// 플래시가 켜졌다가 사라지는 시간.
const _flashFade = Duration(milliseconds: 280);

enum _Cam { loading, ready, unavailable }

/// 태블릿처럼 넓은 화면(짧은 변 600 이상이거나 폭 900 이상)이면 좌우로 나눠 놓는다.
bool isWideBooth(Size size) => size.shortestSide >= 600 || size.width >= 900;

/// 결과 화면을 좌우(미리보기 | 패널)로 놓을지. 폭이 좁은 세로 태블릿은 옆에 패널을 두면
/// 미리보기가 작아져서 폰처럼 위아래로 놓는다.
bool isSideBySideResult(Size size) =>
    size.width >= 900 || (isWideBooth(size) && size.width > size.height);

/// 새해 네컷: 들어오면 바로 여덟 장 연속 촬영 → 잘 나온 네 장 고르기 →
/// 결과에서 배경지·꾸미기 → 저장.

class PhotoboothPage extends ConsumerStatefulWidget {
  const PhotoboothPage({super.key});

  /// 기본 타이머. 촬영 화면에서 [timerChoices] 중 하나로 바꿀 수 있다.
  static const countdownSeconds = 3;
  static const timerChoices = [3, 5, 10];

  /// 셔터 한 번에 찍는 장수. 이 중에서 [pickCount]장을 골라 칸에 넣는다.
  static const shotCount = 8;
  static const pickCount = 4;

  /// 카메라가 없을 때 고를 수 있는 사진 장수.
  static const minPhotos = pickCount;
  static const maxPhotos = shotCount;

  /// 컷 사이에 방금 찍은 장면을 멈춰 보여 주는 시간.
  static const freezeDuration = Duration(milliseconds: 700);

  @override
  ConsumerState<PhotoboothPage> createState() => _PhotoboothPageState();
}

class _PhotoboothPageState extends ConsumerState<PhotoboothPage>
    with WidgetsBindingObserver {
  _Stage _stage = _Stage.capture;
  // 결과 화면에서 고르는 배경지 패턴·색과 저장 형식. 처음 결과는 불꽃놀이·밤하늘·스토리(새해).
  BoothPattern _pattern = BoothPattern.values.first;
  BoothPalette _palette = BoothPalette.values.first;
  // 지난 시즌(크리스마스) 배경지·색 묶음을 폈는지. 크리스마스 것을 고른 동안은 접지 않는다.
  bool _pastSeason = false;
  // 지난 시즌(크리스마스) 스티커 묶음을 폈는지.
  bool _pastStickers = false;
  bool get _showPastSeason =>
      _pastSeason ||
      (!_useBackdrop && _pattern.season == BoothSeason.christmas) ||
      _palette.season == BoothSeason.christmas;
  StripFormat _format = StripFormat.values.first;
  PhotoFilter _filter = PhotoFilter.original;
  // 미리보기에 뿌리는 효과 / 결과 칸에 뿌리는 효과(null이면 끔). 새해 반짝이가 기본이다.
  // 결과의 배치는 [_effectSeed]로 고정한다.
  BoothEffect? _previewEffect = BoothEffect.sparkle;
  BoothEffect? _stripEffect = BoothEffect.sparkle;
  int _effectSeed = 0;

  BoothCamera? _camera;
  _Cam _cam = _Cam.loading;
  CameraIssue _camIssue = CameraIssue.unknown;
  final List<Uint8List> _shots = [];
  bool _running = false;
  int? _count;
  bool _flash = false;
  int _countdownSeconds = PhotoboothPage.countdownSeconds;
  // 컷 사이에 멈춰 보여 줄 방금 찍은 사진.
  Uint8List? _freezeShot;
  Timer? _freezeTimer;
  bool _shotFailed = false;
  bool _composing = false;
  String? _notice;
  Timer? _tick;
  Timer? _flashTimer;
  bool _disposed = false;

  // 저장본(스티커 포함)과 화면 바탕(스티커 없음). 스티커가 없으면 둘은 같은 바이트다.
  Uint8List? _strip;
  Uint8List? _basePng;
  StripStyle _baseStyle = const StripStyle();
  DateTime? _takenAt;
  bool _saving = false;

  // 고르기 단계의 후보(찍은 여덟 장 또는 기기에서 고른 4~8장)와 고른 순서(= 칸 순서).
  List<Uint8List> _takes = const [];
  List<int> _picked = const [];
  // 화면의 스트립에 들어간 원본과 그 고른 순서. 다시 고르기가 실패하면 이 값으로 되돌린다.
  List<Uint8List> _stripSources = const [];
  List<int> _stripPicked = const [];

  // 결과 화면에서 꾸미기를 바꿀 때 다시 합성할 원본(고른 네 장, 칸 순서).
  List<Uint8List> _sources = const [];
  bool _sourcesMirror = false;
  // 화면의 스트립에 들어간 꾸미기 값. 다시 합성이 실패하면 선택을 이 값으로 되돌린다.
  StripStyle _stripStyle = const StripStyle();
  // 화면의 스트립에 들어간 문구·메모 입력값. 다시 합성이 실패하면 입력칸을 이 값으로 되돌린다.
  String _stripCaptionText = '';
  String _stripMemoText = '';
  // 합성 요청마다 올린다. 늦게 끝난 앞선 합성은 결과를 버린다.
  int _composeGen = 0;
  bool _recomposing = false;

  // 스티커. 칸 좌표로 들고 있다가 손을 뗀 뒤 잠깐 기다려 저장본에 넣는다.
  List<PlacedSticker> _stickers = const [];
  int? _selectedSticker;
  int _nextStickerId = 1;
  int _stickerCell = 0;
  Timer? _stickerDebounce;
  // 손가락으로 옮기는 중이거나 저장본에 넣기 전(저장 잠금).
  bool _stickersPending = false;
  // 폰에서 칸 하나를 크게 보고 붙이는 중이면 그 칸.
  int? _zoomCell;
  bool _autoFace = true;
  bool _findingFaces = false;
  // 지금 결과 원본에서 찾은 얼굴(칸 정규 좌표). 같은 원본이면 다시 찾지 않는다.
  List<List<Rect>>? _faces;
  List<Uint8List>? _facesFor;
  // 이번 세션에 고른 내 이미지 스티커(최근 8장). 화면을 떠나면 모두 놓아준다.
  final _stickerImages = UserImageShelf();
  bool _pickingImage = false;
  // 얼굴을 찾는 동안 붙이려고 기다리는 내 이미지. 그동안 선반이 놓아주지 않게 한다.
  ui.Image? _placingImage;
  // 내 이미지 배경지. 다른 배경지로 바꿔도 고른 이미지는 남겨 두었다가 다시 누르면 쓴다.
  ui.Image? _backdrop;
  bool _useBackdrop = false;
  final _backdropImages = UserImageShelf(capacity: 1);

  // 하단 문구와 한 줄 메모. 결과 화면에서만 고친다. 입력이 멈추면 한 번 다시 합성한다.
  final _captionCtl = TextEditingController();
  final _memoCtl = TextEditingController();
  Timer? _captionDebounce;
  String get _caption => normalizeCaption(_captionCtl.text);
  String get _memo =>
      _memoCtl.text.trim().characters.take(memoMaxChars).toString();

  StripStyle get _style => StripStyle(
        pattern: _pattern,
        palette: _palette,
        format: _format,
        caption: _caption,
        memo: _memo,
        filter: _filter,
        effectSeed: _stripEffect == null ? null : _effectSeed,
        effect: _stripEffect ?? BoothEffect.sparkle,
        stickers: _stickers,
        backdrop: _useBackdrop ? _backdrop : null,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 프레임 고르기 없이 바로 촬영 화면에서 시작한다.
    _effectSeed = ref.read(photoboothSeedProvider)();
    _openCamera();
  }

  /// 앱이 뒤로 가면 촬영을 멈추고 카메라를 끈다(웹 탭 이동 포함). 찍어 둔 컷은
  /// 남기고, 돌아오면 카메라를 다시 켜서 셔터로 남은 컷부터 이어 찍는다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_stage != _Stage.capture) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (_camera == null && !_running) return;
      _stopTimers();
      _releaseCamera();
      setState(() {
        _running = false;
        _count = null;
        _flash = false;
        _freezeShot = null;
        _cam = _Cam.loading;
      });
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _openCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    _stopTimers();
    _releaseCamera();
    _captionDebounce?.cancel();
    _stickerDebounce?.cancel();
    _captionCtl.dispose();
    _memoCtl.dispose();
    _stickerImages.disposeAll();
    _backdropImages.disposeAll();
    _evictTakes();
    super.dispose();
  }

  void _stopTimers() {
    _tick?.cancel();
    _tick = null;
    _flashTimer?.cancel();
    _flashTimer = null;
    _freezeTimer?.cancel();
    _freezeTimer = null;
  }

  void _releaseCamera() {
    final cam = _camera;
    _camera = null;
    cam?.dispose();
  }

  /// 고르기 썸네일·크게 보기·진행 썸네일로 디코드한 이미지를 캐시에서 뺀다.
  /// 원본 여덟 장의 디코드본이 화면을 떠난 뒤에도 메모리에 남지 않게 한다.
  void _evictTakes() {
    for (final b in {..._takes, ..._shots}) {
      for (final p in _takeImageProviders(b)) {
        p.evict();
      }
    }
  }

  // ── 촬영 흐름

  void _startCapture() {
    _stopTimers();
    _captionDebounce?.cancel();
    _captionDebounce = null;
    _stickerDebounce?.cancel();
    _stickerDebounce = null;
    _composeGen++;
    _effectSeed = ref.read(photoboothSeedProvider)();
    setState(() {
      _recomposing = false;
      _stickers = const [];
      _selectedSticker = null;
      _stickersPending = false;
      _zoomCell = null;
      _stickerCell = 0;
      _findingFaces = false;
      _faces = null;
      _facesFor = null;
      _evictTakes();
      _sources = const [];
      _takes = const [];
      _picked = const [];
      _stripSources = const [];
      _stripPicked = const [];
      _stage = _Stage.capture;
      _shots.clear();
      _strip = null;
      _running = false;
      _count = null;
      _freezeShot = null;
      _shotFailed = false;
      _notice = null;
    });
    _openCamera();
  }

  Future<void> _openCamera() async {
    _releaseCamera();
    final cam = ref.read(boothCameraFactoryProvider)();
    _camera = cam;
    // 처음 켤 때(initState)는 이미 loading이라 setState를 부르지 않는다.
    if (_cam != _Cam.loading) setState(() => _cam = _Cam.loading);
    try {
      await cam.initialize();
      if (_disposed || _camera != cam) {
        await cam.dispose();
        return;
      }
      setState(() => _cam = _Cam.ready);
    } catch (e) {
      await cam.dispose();
      if (_disposed || _camera != cam) return;
      _camera = null;
      setState(() {
        _cam = _Cam.unavailable;
        _camIssue = cameraIssueOf(e);
      });
    }
  }

  /// 셔터. 남은 컷을 카운트다운으로 이어서 찍는다(실패한 컷부터 다시).
  void _startRun() {
    if (_running || _cam != _Cam.ready) return;
    setState(() {
      _running = true;
      _shotFailed = false;
      _notice = null;
    });
    _countdown();
  }

  /// 멈추기. 찍은 컷은 남기고 카운트다운·정지 화면을 끝낸다. 셔터로 이어 찍는다.
  void _stopRun() {
    _stopTimers();
    setState(() {
      _running = false;
      _count = null;
      _flash = false;
      _freezeShot = null;
    });
  }

  void _countdown() {
    setState(() {
      _freezeShot = null;
      _count = _countdownSeconds;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_count! > 1) {
        setState(() => _count = _count! - 1);
      } else {
        t.cancel();
        _tick = null;
        setState(() => _count = null);
        _snap();
      }
    });
  }

  Future<void> _snap() async {
    final cam = _camera;
    if (cam == null) return;
    Uint8List bytes;
    try {
      bytes = await cam.takePicture();
    } catch (_) {
      if (_disposed || _camera != cam) return;
      setState(() {
        _running = false;
        _shotFailed = true;
      });
      return;
    }
    if (_disposed || _camera != cam) return;
    setState(() {
      _shots.add(bytes);
      _flash = true;
      _freezeShot = bytes;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(_flashFade, () {
      _flashTimer = null;
      if (mounted) setState(() => _flash = false);
    });
    if (_shots.length < PhotoboothPage.shotCount) {
      _freezeTimer = Timer(PhotoboothPage.freezeDuration, () {
        _freezeTimer = null;
        if (!_disposed) _countdown();
      });
    } else {
      _enterPick(List.unmodifiable(_shots), mirror: !cam.capturesMirrored);
    }
  }

  /// 여덟 장(또는 고른 5~8장)을 찍은 뒤 고르기 단계로 간다. 카메라는 끈다.
  void _enterPick(List<Uint8List> takes, {required bool mirror}) {
    _stopTimers();
    _releaseCamera();
    setState(() {
      _running = false;
      _flash = false;
      _freezeShot = null;
      _takes = takes;
      _sourcesMirror = mirror;
      _picked = const [];
      _notice = null;
      _stage = _Stage.pick;
    });
  }

  /// 고르기: 안 고른 사진은 뒤에 붙이고(칸 순서), 고른 사진은 빼서 번호를 당긴다.
  void _togglePick(int i) {
    if (_composing) return;
    if (_picked.contains(i)) {
      setState(() {
        _picked = [
          for (final p in _picked)
            if (p != i) p
        ];
        _notice = null;
      });
    } else if (_picked.length >= PhotoboothPage.pickCount) {
      setState(() => _notice = '네 장까지 고를 수 있어요. 고른 사진을 눌러 빼고 골라요.');
    } else {
      setState(() {
        _picked = [..._picked, i];
        _notice = null;
      });
    }
  }

  /// "완성". 처음이면 합성해서 결과로, 결과에서 다시 고른 경우면 꾸미기는 그대로 두고
  /// 원본만 바꿔 다시 합성한다(같은 네 장이면 합성하지 않고 돌아간다).
  void _finishPick() {
    if (_picked.length != PhotoboothPage.pickCount || _composing) return;
    final sources =
        List<Uint8List>.unmodifiable([for (final i in _picked) _takes[i]]);
    if (_strip == null) {
      _compose(sources, mirror: _sourcesMirror);
      return;
    }
    if (listEquals(_picked, _stripPicked)) {
      setState(() {
        _sources = _stripSources;
        _notice = null;
        _stage = _Stage.result;
      });
      return;
    }
    setState(() {
      _sources = sources;
      _notice = null;
      _stage = _Stage.result;
    });
    _recompose();
  }

  /// 결과에서 "사진 다시 고르기". 지금 칸에 들어간 순서를 골라 둔 채 고르기 단계로 간다.
  void _repick() {
    // 다시 고른 사진을 합성하는 중이면 칸 순서(_stripPicked)가 아직 예전 값이다.
    if (_recomposing) return;
    _captionDebounce?.cancel();
    _captionDebounce = null;
    setState(() {
      _picked = List.of(_stripPicked);
      _zoomCell = null;
      _selectedSticker = null;
      _notice = null;
      _stage = _Stage.pick;
    });
    // 입력 중이던 문구·메모는 돌아가기 전에 반영한다.
    _recompose();
  }

  Future<void> _compose(List<Uint8List> shots, {required bool mirror}) async {
    final takenAt = ref.read(photoboothNowProvider)();
    final gen = ++_composeGen;
    // 결과의 효과는 처음엔 미리보기 설정을 따른다.
    _stripEffect = _previewEffect;
    final style = _style;
    setState(() {
      _composing = true;
      _notice = null;
    });
    try {
      final png = await ref.read(stripComposerProvider)(shots, style, takenAt,
          mirror: mirror);
      if (_disposed || gen != _composeGen) return;
      _stopTimers();
      _releaseCamera();
      setState(() {
        _composing = false;
        _flash = false;
        _strip = png;
        _basePng = png;
        _baseStyle = style;
        _sources = shots;
        _stripSources = shots;
        _stripPicked = List.of(_picked);
        _sourcesMirror = mirror;
        _stripStyle = style;
        _stripCaptionText = _captionCtl.text;
        _stripMemoText = _memoCtl.text;
        _recomposing = false;
        _takenAt = takenAt;
        _stage = _Stage.result;
      });
    } catch (_) {
      if (_disposed || gen != _composeGen) return;
      setState(() {
        _composing = false;
        _notice = _stage == _Stage.pick
            ? '네컷을 만들지 못했어요. 다시 눌러 주세요.'
            : '네컷을 만들지 못했어요. 다시 골라 주세요.';
      });
    }
  }

  /// 결과 화면에서 꾸미기를 바꾸면 같은 원본으로 다시 합성한다. 연달아 바꾸면 마지막 것만 남긴다.
  /// 화면 바탕(스티커 없음)은 바탕 꾸미기가 바뀐 경우에만, 저장본은 스티커가 있을 때만 따로 만든다.
  Future<void> _recompose() async {
    final takenAt = _takenAt;
    if (takenAt == null || _sources.isEmpty) return;
    final gen = ++_composeGen;
    final style = _style;
    final baseStyle = style.withoutStickers();
    final captionText = _captionCtl.text;
    final memoText = _memoCtl.text;
    final sources = _sources;
    final picked = List.of(_picked);
    final sourcesChanged = !identical(sources, _stripSources);
    if (style == _stripStyle && baseStyle == _baseStyle && !sourcesChanged) {
      // 화면·저장본과 같은 꾸미기로 돌아왔다. 세대만 올려 늦게 올 앞선 합성을 버린다.
      setState(() {
        _recomposing = false;
        _stickersPending = false;
        _stripCaptionText = captionText;
        _stripMemoText = memoText;
        _trimUserImages();
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final composer = ref.read(stripComposerProvider);
    setState(() {
      _recomposing = true;
      _stickersPending = false;
    });
    try {
      var base = _basePng!;
      if (baseStyle != _baseStyle || sourcesChanged) {
        base =
            await composer(sources, baseStyle, takenAt, mirror: _sourcesMirror);
        if (_disposed || gen != _composeGen) return;
      }
      final png = style.stickers.isEmpty
          ? base
          : await composer(sources, style, takenAt, mirror: _sourcesMirror);
      if (_disposed || gen != _composeGen) return;
      setState(() {
        _strip = png;
        _basePng = base;
        _baseStyle = baseStyle;
        _stripStyle = style;
        _stripSources = sources;
        if (sourcesChanged) _stripPicked = picked;
        _stripCaptionText = captionText;
        _stripMemoText = memoText;
        _recomposing = false;
        _trimUserImages();
      });
    } catch (_) {
      if (_disposed || gen != _composeGen) return;
      final shown = _stripStyle;
      final message = sourcesChanged
          ? '사진을 바꾸지 못했어요. 다시 골라 주세요.'
          : style.pattern != shown.pattern ||
                  style.palette != shown.palette ||
                  !identical(style.backdrop, shown.backdrop)
              ? '배경지를 바꾸지 못했어요. 다시 골라 주세요.'
              : style.format != shown.format
                  ? '출력 형식을 바꾸지 못했어요. 다시 골라 주세요.'
                  : style.filter != shown.filter
                      ? '필터를 바꾸지 못했어요. 다시 골라 주세요.'
                      : style.effectSeed != shown.effectSeed ||
                              style.effect != shown.effect
                          ? '효과를 바꾸지 못했어요. 다시 눌러 주세요.'
                          : !listEquals(style.stickers, shown.stickers)
                              ? '스티커를 바꾸지 못했어요. 다시 해 주세요.'
                              : style.caption != shown.caption
                                  ? '문구를 바꾸지 못했어요. 다시 입력해 주세요.'
                                  : '메모를 바꾸지 못했어요. 다시 입력해 주세요.';
      _captionDebounce?.cancel();
      _captionDebounce = null;
      _stickerDebounce?.cancel();
      _stickerDebounce = null;
      setState(() {
        _recomposing = false;
        _sources = _stripSources;
        // 고르기 화면에서 고르는 중이면(밀린 문구 합성 실패) 고르던 선택은 그대로 둔다.
        if (_stage != _Stage.pick) _picked = List.of(_stripPicked);
        _pattern = shown.pattern;
        _palette = shown.palette;
        _format = shown.format;
        _useBackdrop = shown.backdrop != null;
        if (shown.backdrop case final b?) _backdrop = b;
        _filter = shown.filter;
        _stripEffect = shown.effectSeed == null ? null : shown.effect;
        _stickers = shown.stickers;
        _stickersPending = false;
        if (!_stickers.any((s) => s.id == _selectedSticker)) {
          _selectedSticker = null;
        }
        // 화면의 스트립과 입력칸이 어긋난 채 저장되지 않게 되돌린다.
        _captionCtl.text = _stripCaptionText;
        _memoCtl.text = _stripMemoText;
        _trimUserImages();
      });
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // ── 스티커

  static const _stickerStartWidth = {
    StickerKind.luckyPouch: 0.2,
    StickerKind.badge2027: 0.32,
    StickerKind.firework: 0.24,
    StickerKind.partyHat: 0.2,
    StickerKind.cracker: 0.22,
    StickerKind.sun: 0.2,
    StickerKind.rudolphNose: 0.14,
    StickerKind.santaHat: 0.42,
    StickerKind.antlers: 0.5,
    StickerKind.ribbon: 0.24,
    StickerKind.star: 0.2,
    StickerKind.snowman: 0.2,
    StickerKind.heart: 0.16,
    StickerKind.gift: 0.2,
    StickerKind.myImage: 0.3,
  };

  /// 스티커를 바꾼 뒤 손을 떼면 잠깐 기다렸다가 저장본에 넣는다.
  void _scheduleStickerCompose() {
    _stickerDebounce?.cancel();
    _stickerDebounce = Timer(const Duration(milliseconds: 500), () {
      _stickerDebounce = null;
      if (!_disposed) _recompose();
    });
  }

  void _setStickers(List<PlacedSticker> next,
      {int? select, bool settle = true}) {
    setState(() {
      _stickers = List.unmodifiable(next);
      _selectedSticker = select;
      _stickersPending = true;
    });
    if (settle) {
      _scheduleStickerCompose();
    } else {
      _stickerDebounce?.cancel();
      _stickerDebounce = null;
    }
  }

  void _onStickerChanged(PlacedSticker s) {
    _setStickers([for (final x in _stickers) x.id == s.id ? s : x],
        select: s.id, settle: false);
  }

  void _deleteSticker(int id) {
    _setStickers([
      for (final x in _stickers)
        if (x.id != id) x
    ]);
  }

  /// 스티커 하나를 고르면 얼굴을 찾아 각 얼굴에 맞춰 놓는다. 얼굴 인식을 못 쓰거나
  /// 얼굴이 없으면 고른 칸 가운데에 놓는다. 인식은 처음 쓸 때만 모델을 불러온다.
  Future<void> _addSticker(StickerKind kind, {ui.Image? image}) async {
    if (_findingFaces) return;
    _placingImage = image;
    try {
      await _placeSticker(kind, image);
    } finally {
      if (identical(_placingImage, image)) _placingImage = null;
    }
  }

  Future<void> _placeSticker(StickerKind kind, ui.Image? image) async {
    final finder = ref.read(faceFinderProvider);
    if (_autoFace && finder != null) {
      final sources = _sources;
      final messenger = ScaffoldMessenger.of(context);
      setState(() => _findingFaces = true);
      final faces = await _findFaces(finder, sources);
      // 기다리는 동안 다시 찍었으면 버린다.
      if (_disposed || !identical(sources, _sources)) return;
      setState(() => _findingFaces = false);
      final found = [
        for (var cell = 0; cell < (faces?.length ?? 0); cell++)
          for (final f in faces![cell])
            placeOnFace(kind, cell, f, id: _nextStickerId++, image: image),
      ];
      if (found.isNotEmpty) {
        _setStickers([..._stickers, ...found], select: found.last.id);
        messenger.showSnackBar(SnackBar(
            content: Text('얼굴 ${found.length}곳에 붙였어요. 끌어서 옮길 수 있어요.')));
        return;
      }
      messenger.showSnackBar(
          const SnackBar(content: Text('얼굴을 찾지 못해 가운데에 놓았어요. 끌어서 옮겨 주세요.')));
    }
    final s = PlacedSticker(
      id: _nextStickerId++,
      kind: kind,
      cell: _zoomCell ?? _stickerCell,
      center: const Offset(0.5, 0.5),
      width: _stickerStartWidth[kind]!,
      image: image,
    );
    _setStickers([..._stickers, s], select: s.id);
  }

  /// 지금 화면이나 화면의 저장본에 붙어 있는 내 이미지(놓아주면 안 되는 것).
  Set<ui.Image> get _stickerImagesInUse => {
        for (final s in [..._stickers, ..._stripStyle.stickers])
          if (s.image case final img?) img,
        if (_placingImage case final img?) img,
      };

  /// 고른 내 이미지 배경지와 화면의 저장본에 들어간 배경지.
  Set<ui.Image> get _backdropsInUse => {
        if (_backdrop case final b?) b,
        if (_stripStyle.backdrop case final b?) b,
      };

  /// 저장본까지 반영된 뒤 상한을 넘은, 쓰지 않는 내 이미지를 놓아준다.
  void _trimUserImages() {
    _stickerImages.trim(_stickerImagesInUse);
    _backdropImages.trim(_backdropsInUse);
  }

  /// 기기에서 고른 이미지를 스티커로 붙이고 세션 썸네일에 남긴다.
  Future<void> _addUserImageSticker() async {
    if (_findingFaces) return;
    final img = await _pickUserImage(userImageMaxSide);
    if (img == null) return;
    setState(() => _stickerImages.add(img, inUse: _stickerImagesInUse));
    await _addSticker(StickerKind.myImage, image: img);
  }

  /// 이미지 한 장을 고르게 해 [maxSide]로 줄여 디코드한다. 취소하면 조용히 null,
  /// 검증·디코드에 실패하면 안내하고 null. 이미지는 서버로 보내지 않는다.
  Future<ui.Image?> _pickUserImage(int maxSide) async {
    if (_pickingImage) return null;
    final messenger = ScaffoldMessenger.of(context);
    final decode = ref.read(userImageDecoderProvider);
    setState(() => _pickingImage = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: false,
        withReadStream: true,
      );
      if (result == null) return null;
      final ui.Image img;
      try {
        if (result.files.isEmpty) return null;
        img = await decode(await readPickedPhoto(result.files.first), maxSide);
      } finally {
        _clearPickedCopies();
      }
      if (_disposed) {
        img.dispose();
        return null;
      }
      return img;
    } on PhotoRejected catch (e) {
      if (!_disposed) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (!_disposed) {
        messenger.showSnackBar(
            const SnackBar(content: Text('이미지를 읽지 못했어요. 다른 이미지를 골라 주세요.')));
      }
    } finally {
      if (!_disposed) setState(() => _pickingImage = false);
    }
    return null;
  }

  /// 원본마다 얼굴을 찾아 칸 정규 좌표로 바꾼다. 하나도 못 찾으면(모두 실패) null.
  Future<List<List<Rect>>?> _findFaces(
      FaceFinder finder, List<Uint8List> sources) async {
    if (identical(_facesFor, sources)) return _faces;
    final result = <List<Rect>>[];
    var failures = 0;
    for (final bytes in sources) {
      try {
        final d = await finder.find(bytes).timeout(const Duration(seconds: 25));
        result.add([
          for (final f in d.faces)
            if (faceToCell(f, d.imageSize, mirror: _sourcesMirror)
                case final r?)
              r,
        ]);
      } catch (_) {
        failures++;
        result.add(const []);
      }
    }
    final faces = failures == sources.length ? null : result;
    // 한 장이라도 실패(모델 받기 실패·시간 초과 등)했으면 다음에 다시 찾도록 기억하지 않는다.
    if (failures == 0 && identical(sources, _sources)) {
      _faces = faces;
      _facesFor = sources;
    }
    return faces;
  }

  /// 결과 화면에서 문구·메모를 고치면 입력이 멈춘 뒤 한 번 다시 합성한다.
  void _onResultTextChanged(String _) {
    _captionDebounce?.cancel();
    // 다시 합성할 때까지 저장을 잠근다(입력칸과 다른 문구가 저장되지 않게).
    setState(() {
      _captionDebounce = Timer(const Duration(milliseconds: 600), () {
        _captionDebounce = null;
        if (!_disposed) _recompose();
      });
    });
  }

  void _onResultTextSubmitted(String _) {
    _captionDebounce?.cancel();
    _captionDebounce = null;
    _recompose();
  }

  void _changePattern(BoothPattern p) {
    // 내 이미지를 읽는 동안 바꾸면 읽기가 끝난 뒤 선택이 뒤집힌다.
    if (_pickingImage || (p == _pattern && !_useBackdrop)) return;
    setState(() {
      _pattern = p;
      _useBackdrop = false;
    });
    _recompose();
  }

  void _changePalette(BoothPalette c) {
    if (c == _palette) return;
    setState(() => _palette = c);
    _recompose();
  }

  void _changeFormat(StripFormat f) {
    if (f == _format) return;
    setState(() => _format = f);
    _recompose();
  }

  /// 배경지 끝의 "내 이미지". 고른 이미지가 있고 지금 다른 배경지면 그 이미지로 돌아가고,
  /// 처음이거나 이미 내 이미지 배경지면 새 이미지를 고른다.
  Future<void> _onMyBackdropTap() async {
    if (_backdrop != null && !_useBackdrop) {
      setState(() => _useBackdrop = true);
      _recompose();
      return;
    }
    final img = await _pickUserImage(decodeMaxSide);
    if (img == null) return;
    setState(() {
      _backdropImages.add(img, inUse: _backdropsInUse);
      _backdrop = img;
      _useBackdrop = true;
    });
    _recompose();
  }

  /// 결과 효과 버튼: 다른 효과를 누르면 바꾸고, 켜진 효과를 다시 누르면 끈다.
  void _toggleStripEffect(BoothEffect e) {
    setState(() => _stripEffect = _stripEffect == e ? null : e);
    _recompose();
  }

  void _changeResultFilter(PhotoFilter f) {
    if (f == _filter) return;
    setState(() => _filter = f);
    _recompose();
  }

  Future<void> _pickPhotos() async {
    // 바이트를 통째로 받지 않고 스트림으로 받아 한 장씩 상한까지만 읽는다.
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: false,
      withReadStream: true,
    );
    if (_disposed || result == null) return;
    final n = result.files.length;
    if (n < PhotoboothPage.minPhotos || n > PhotoboothPage.maxPhotos) {
      _clearPickedCopies();
      setState(() => _notice = '사진을 4~8장 골라 주세요. 지금 $n장을 골랐어요.');
      return;
    }
    final bytes = <Uint8List>[];
    try {
      for (final f in result.files) {
        bytes.add(await readPickedPhoto(f));
      }
    } on PhotoRejected catch (e) {
      if (!_disposed) setState(() => _notice = e.message);
      return;
    } catch (_) {
      if (!_disposed) setState(() => _notice = '사진을 읽지 못했어요. 다시 골라 주세요.');
      return;
    } finally {
      _clearPickedCopies();
    }
    if (_disposed) return;
    final takes = List<Uint8List>.unmodifiable(bytes);
    if (takes.length == PhotoboothPage.pickCount) {
      // 딱 네 장이면 고를 것이 없어 고른 순서 그대로 바로 결과로 간다.
      setState(() {
        _takes = takes;
        _picked = const [0, 1, 2, 3];
        _sourcesMirror = false;
      });
      await _compose(takes, mirror: false);
      return;
    }
    _enterPick(takes, mirror: false);
  }

  /// Android file_picker는 고른 사진을 앱 캐시에 복사해 둔다. 읽은 뒤 지운다.
  void _clearPickedCopies() {
    if (kIsWeb) return;
    FilePicker.platform.clearTemporaryFiles().catchError((_) => null);
  }

  Future<void> _save() async {
    final png = _strip;
    if (png == null || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // 웹은 공유 시트를 사용자 제스처 안에서 열어야 해서 이 호출 앞에 await를 두지 않는다.
      final outcome = await ref.read(stripSaverProvider)(
          png, _fileName(_takenAt ?? DateTime.now()));
      final message = switch (outcome) {
        SaveOutcome.saved => '저장했어요',
        SaveOutcome.shared => '공유했어요',
        // 브라우저 내려받기로 넘길 뿐이라 저장됐는지 알 수 없다.
        SaveOutcome.downloaded => '내려받기를 시작했어요',
        null => null,
      };
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      messenger
          .showSnackBar(const SnackBar(content: Text('저장하지 못했어요. 다시 눌러 주세요.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _fileName(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'newyear-4cut-${t.year}${two(t.month)}${two(t.day)}'
        '-${two(t.hour)}${two(t.minute)}${two(t.second)}.png';
  }

  // ── 화면

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      _Stage.capture => _captureView(context),
      _Stage.pick => _pickView(context),
      _Stage.result => _resultView(context),
    };
  }

  /// 포토부스 화면 뼈대: 아이보리 니트 바탕, 투명 앱바.
  Widget _boothScaffold(BuildContext context, Widget body) {
    return Scaffold(
      backgroundColor: BoothColors.ivory,
      appBar: AppBar(
        title: const Text('새해 네컷'),
        backgroundColor: Colors.transparent,
        foregroundColor: BoothColors.redDeep,
        titleTextStyle: Theme.of(context)
            .appBarTheme
            .titleTextStyle
            ?.copyWith(color: BoothColors.redDeep, fontWeight: FontWeight.w800),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      extendBodyBehindAppBar: false,
      body: KnitBackdrop(child: SafeArea(child: body)),
    );
  }

  Widget _timerPicker() => TimerPicker(
        key: const Key('photobooth-timer'),
        choices: PhotoboothPage.timerChoices,
        selected: _countdownSeconds,
        // 찍는 동안에는 바꾸지 않는다(다음 컷 간격이 갑자기 바뀌지 않게).
        enabled: !_running && !_composing,
        ink: BoothColors.red,
        subInk: BoothColors.subInk,
        onChanged: (v) => setState(() => _countdownSeconds = v),
      );

  Widget _filterPicker(
          {required ValueChanged<PhotoFilter> onChanged,
          required List<Widget> trailing,
          WrapAlignment alignment = WrapAlignment.center}) =>
      FilterPicker(
        selected: _filter,
        ink: BoothColors.red,
        subInk: BoothColors.subInk,
        alignment: alignment,
        onChanged: onChanged,
        trailing: trailing,
      );

  Widget _captureView(BuildContext context) {
    return _boothScaffold(
      context,
      LayoutBuilder(builder: (context, c) {
        Widget filters({WrapAlignment alignment = WrapAlignment.center}) =>
            _filterPicker(
              alignment: alignment,
              onChanged: (v) => setState(() => _filter = v),
              trailing: _effectToggles(
                keyPrefix: 'photobooth-effect',
                selected: _previewEffect,
                semanticPrefix: '미리보기에',
                onTap: (e) => setState(
                    () => _previewEffect = _previewEffect == e ? null : e),
              ),
            );
        final wide = isWideBooth(MediaQuery.sizeOf(context));
        if (wide && c.maxHeight > c.maxWidth) {
          // 세로 태블릿: 옆에 두면 미리보기가 작아져서, 화면 폭 미리보기 아래에
          // 진행 썸네일·필터(왼쪽)와 셔터(오른쪽)를 좌우로 놓는다.
          final previewWidth = math.max(
              180.0, math.min(c.maxWidth - 48, (c.maxHeight - 260) * 4 / 3));
          return Column(
            children: [
              const SizedBox(height: 12),
              _previewBox(previewWidth),
              const SizedBox(height: 20),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB((c.maxWidth - previewWidth) / 2,
                      0, (c.maxWidth - previewWidth) / 2, 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _progress(),
                            const SizedBox(height: 16),
                            filters(alignment: WrapAlignment.start),
                            if (_cam == _Cam.ready) ...[
                              const SizedBox(height: 10),
                              Align(
                                  alignment: Alignment.centerLeft,
                                  child: _timerPicker()),
                            ],
                            const SizedBox(height: 8),
                            Expanded(child: _status()),
                          ],
                        ),
                      ),
                      const SizedBox(width: 32),
                      if (_cam == _Cam.ready) _shutter(),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        if (wide) {
          // 가로 태블릿: 왼쪽에 큰 4:3 미리보기, 오른쪽에 진행 썸네일·필터·안내·셔터.
          final panel = c.maxWidth >= 1100 ? 340.0 : 290.0;
          final previewWidth = math.max(180.0,
              math.min(c.maxWidth - panel - 56, (c.maxHeight - 40) * 4 / 3));
          return Row(
            children: [
              Expanded(child: Center(child: _previewBox(previewWidth))),
              SizedBox(
                width: panel,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 24, 20),
                  child: Column(
                    children: [
                      _progress(),
                      const SizedBox(height: 20),
                      filters(),
                      const SizedBox(height: 12),
                      Expanded(child: _status()),
                      if (_cam == _Cam.ready) ...[
                        _timerPicker(),
                        const SizedBox(height: 16),
                        _shutter(),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        final previewWidth = math.max(
            136.0,
            math.min(math.min(c.maxWidth - 24, 576.0),
                (c.maxHeight - 354) * 4 / 3 + 16));
        return Center(
          child: SizedBox(
            width: previewWidth,
            child: Column(
              children: [
                const SizedBox(height: 4),
                _progress(),
                const SizedBox(height: 12),
                _previewBox(previewWidth),
                const SizedBox(height: 8),
                filters(),
                const SizedBox(height: 4),
                Expanded(child: _status()),
                // 폰: 셔터 바로 위 가운데에 타이머.
                if (_cam == _Cam.ready) ...[
                  FittedBox(fit: BoxFit.scaleDown, child: _timerPicker()),
                  const SizedBox(height: 10),
                  _shutter(),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _progress() {
    final mirrorThumb = !(_camera?.capturesMirrored ?? true);
    return Row(
      children: [
        for (var i = 0; i < PhotoboothPage.shotCount; i++) ...[
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 44),
              child: AspectRatio(
                aspectRatio: StripLayout.cellAspect,
                child: Container(
                  margin: const EdgeInsets.only(right: 5),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: BoothColors.placeholder,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: i == _shots.length && _running
                          ? BoothColors.red
                          : BoothColors.line,
                      width: i == _shots.length && _running ? 2.5 : 1.4,
                    ),
                  ),
                  child: i < _shots.length
                      ? _filtered(Transform.flip(
                          flipX: mirrorThumb,
                          child: Image.memory(_shots[i],
                              // 작은 칸이라 원본 해상도로 디코드하지 않는다.
                              cacheWidth: 120,
                              fit: BoxFit.cover,
                              gaplessPlayback: true)))
                      : null,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 6),
        Text('${_shots.length} / ${PhotoboothPage.shotCount}',
            style: const TextStyle(
                color: BoothColors.ink,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()])),
      ],
    );
  }

  /// 카메라 미리보기. 아이보리 매트(바느질 점선) 안에 4:3 창. [width]는 매트 포함 폭.
  Widget _previewBox(double width) {
    const mat = 8.0;
    final inner = width - mat * 2;
    final cam = _camera;
    Widget view;
    if (_cam == _Cam.ready && cam != null) {
      view = cam.buildPreview(_filter);
    } else if (_cam == _Cam.loading) {
      view = const Center(
          child: CircularProgressIndicator(color: BoothColors.red));
    } else {
      view = _unavailable();
    }
    return Container(
      width: width,
      padding: const EdgeInsets.all(mat),
      decoration: BoxDecoration(
        color: BoothColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: BoothColors.line, width: 1.2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x2E5A3A28), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: const StitchPainter(
            color: Color(0x99B3242D), radius: 16, inset: -4.5, width: 1.4),
        child: SizedBox(
          width: inner,
          height: inner * 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: BoothColors.placeholder),
                view,
                if (_previewEffect case final e? when _cam == _Cam.ready)
                  EffectOverlay(effect: e),
                if (_count != null)
                  Center(
                    child: Text('$_count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 112,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          shadows: [
                            Shadow(blurRadius: 18, color: Colors.black45)
                          ],
                        )),
                  ),
                if (_freezeShot != null)
                  _filtered(Transform.flip(
                    key: const Key('photobooth-freeze'),
                    // 미리보기는 거울이므로 거울이 아닌 원본은 뒤집어 같은 방향으로 보인다.
                    flipX: !(cam?.capturesMirrored ?? true),
                    child: Image.memory(_freezeShot!,
                        fit: BoxFit.cover, gaplessPlayback: true),
                  )),
                if (_flash)
                  IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      key: const Key('photobooth-flash'),
                      tween: Tween(begin: 1, end: 0),
                      duration: _flashFade,
                      curve: Curves.easeOut,
                      builder: (context, v, child) =>
                          Opacity(opacity: v, child: child),
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                if (_composing)
                  ColoredBox(
                    color: BoothColors.card.withValues(alpha: 0.88),
                    child: const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CircularProgressIndicator(color: BoothColors.red),
                        SizedBox(height: 12),
                        Text('네컷을 만드는 중',
                            style: TextStyle(
                                color: BoothColors.ink, fontSize: 14)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 찍힌 사진(정지 화면·썸네일)에도 미리보기와 같은 필터를 입힌다.
  Widget _filtered(Widget child) {
    final cf = _filter.colorFilter;
    return cf == null ? child : ColorFiltered(colorFilter: cf, child: child);
  }

  Widget _unavailable() {
    final (title, body) = switch (_camIssue) {
      CameraIssue.permissionDenied => (
          '카메라 권한이 꺼져 있어요',
          '브라우저 주소창의 설정이나 휴대폰 설정에서 카메라를 허용한 뒤 "카메라 다시 켜기"를 눌러요.',
        ),
      CameraIssue.inUse => (
          '다른 앱이 카메라를 쓰고 있어요',
          '영상통화나 카메라 앱, 카메라를 켠 다른 탭을 닫고 "카메라 다시 켜기"를 눌러요.',
        ),
      CameraIssue.notFound => (
          '카메라를 찾지 못했어요',
          '이 기기에서 카메라를 찾을 수 없어요. 갖고 있는 사진 4~8장으로 만들 수 있어요.',
        ),
      CameraIssue.insecure => (
          '이 주소에서는 카메라를 켤 수 없어요',
          '브라우저는 https 주소에서만 카메라를 열어요. https://app.gossiplog.com 으로 다시 열어 주세요.',
        ),
      CameraIssue.unknown => (
          '카메라를 쓸 수 없어요',
          '설정에서 카메라를 허용하면 바로 찍을 수 있어요. 갖고 있는 사진 4~8장으로 만들어도 돼요.',
        ),
    };
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.no_photography_rounded,
              color: BoothColors.red, size: 30),
          const SizedBox(height: 8),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: BoothColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Flexible(
            child: Text(
              body,
              textAlign: TextAlign.center,
              overflow: TextOverflow.fade,
              style: const TextStyle(
                  color: BoothColors.subInk, fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _status() {
    const textStyle =
        TextStyle(color: BoothColors.ink, fontSize: 14, height: 1.4);
    final children = <Widget>[];
    if (_cam == _Cam.unavailable) {
      children.addAll([
        const SizedBox(height: 6),
        BoothPrimaryButton(
          key: const Key('photobooth-pick-photos'),
          label: '사진 4~8장 고르기',
          icon: Icons.photo_library_rounded,
          height: 50,
          onPressed: _composing ? null : _pickPhotos,
        ),
        TextButton(
          onPressed: _composing ? null : _openCamera,
          style: TextButton.styleFrom(foregroundColor: BoothColors.redDeep),
          child: const Text('카메라 다시 켜기'),
        ),
      ]);
    } else if (_shotFailed) {
      children.addAll([
        Text('${_shots.length + 1}번째 컷을 못 찍었어요.',
            textAlign: TextAlign.center, style: textStyle),
        TextButton(
          onPressed: _startRun,
          style: TextButton.styleFrom(foregroundColor: BoothColors.redDeep),
          child: const Text('이 컷 다시 찍기'),
        ),
      ]);
    } else if (_running) {
      children.add(Text(
          _freezeShot != null
              ? '${_shots.length}번째 컷'
              : '${_shots.length + 1}번째 컷',
          textAlign: TextAlign.center,
          style: textStyle.copyWith(fontWeight: FontWeight.w700)));
      // 사진을 받는 짧은 순간(카운트다운도 정지 화면도 아닐 때)에는 멈추지 않는다.
      if (_count != null || _freezeShot != null) {
        children.add(Center(
          child: TextButton.icon(
            onPressed: _stopRun,
            icon: const Icon(Icons.pause_rounded),
            label: const Text('멈추기'),
            style: TextButton.styleFrom(foregroundColor: BoothColors.redDeep),
          ),
        ));
      }
    } else if (_cam == _Cam.ready && !_composing) {
      children.addAll(const [
        Text('둘이 화면 안에 들어오면 셔터를 눌러요. 배경지는 찍은 뒤에 골라요.',
            textAlign: TextAlign.center, style: textStyle),
        SizedBox(height: 4),
        Text('사진은 이 기기 안에서만 만들어지고 서버에 올라가지 않아요.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: BoothColors.subInk, fontSize: 12.5, height: 1.35)),
      ]);
    }
    if (_notice != null) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(_notice!,
            textAlign: TextAlign.center,
            style: textStyle.copyWith(
                color: BoothColors.redDeep, fontWeight: FontWeight.w700)),
      ));
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// 셔터: 레드 원판에 아이보리 바느질 고리.
  Widget _shutter() {
    final enabled = !_running && !_composing;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '셔터',
      child: GestureDetector(
        key: const Key('photobooth-shutter'),
        onTap: enabled ? _startRun : null,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.4,
          duration: const Duration(milliseconds: 150),
          child: Container(
            width: 80,
            height: 80,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BoothColors.card,
              border: Border.all(color: BoothColors.red, width: 3.5),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x335A3A28),
                    blurRadius: 12,
                    offset: Offset(0, 5)),
              ],
            ),
            child: const DecoratedBox(
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: BoothColors.red),
              child: CustomPaint(
                painter: StitchPainter(
                    color: Color(0xCCFFF8EC), radius: 32, inset: 6),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── 고르기

  static const _takeThumbSide = 480;
  static const _takeViewSide = 1600;

  ImageProvider _takeThumb(Uint8List b) => ResizeImage(MemoryImage(b),
      width: _takeThumbSide,
      height: _takeThumbSide,
      policy: ResizeImagePolicy.fit);

  ImageProvider _takeLarge(Uint8List b) => ResizeImage(MemoryImage(b),
      width: _takeViewSide,
      height: _takeViewSide,
      policy: ResizeImagePolicy.fit);

  /// 한 장의 바이트로 만드는 모든 이미지 공급자(캐시 정리용). 진행 썸네일은
  /// Image.memory(cacheWidth: 120), 정지 화면은 원본 크기 MemoryImage다.
  List<ImageProvider> _takeImageProviders(Uint8List b) => [
        _takeThumb(b),
        _takeLarge(b),
        ResizeImage(MemoryImage(b), width: 120),
        MemoryImage(b),
      ];

  /// 찍은 사진을 미리보기와 같은 방향·필터로 보여 준다.
  Widget _takeImage(ImageProvider image) => _filtered(Transform.flip(
        flipX: _sourcesMirror,
        child: Image(image: image, fit: BoxFit.cover, gaplessPlayback: true),
      ));

  Widget _pickView(BuildContext context) {
    final wide = isWideBooth(MediaQuery.sizeOf(context));
    final n = _picked.length;
    return _boothScaffold(
      context,
      LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 900 ? 4 : (wide ? 3 : 2);
        final maxWidth = math.min(c.maxWidth, 1100.0);
        return Center(
          child: SizedBox(
            width: maxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(
                        child: Text('잘 나온 네 장을 순서대로 골라요',
                            style: TextStyle(
                                color: BoothColors.ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                      ),
                      Text('$n / ${PhotoboothPage.pickCount}',
                          style: TextStyle(
                              color: n == PhotoboothPage.pickCount
                                  ? BoothColors.red
                                  : BoothColors.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _pickedSlots(),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: StripLayout.cellAspect,
                    ),
                    itemCount: _takes.length,
                    itemBuilder: (context, i) => _takeTile(i),
                  ),
                ),
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(_notice!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: BoothColors.redDeep,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                  ),
                ColoredBox(
                  color: BoothColors.card,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BoothPrimaryButton(
                          key: const Key('photobooth-pick-done'),
                          label: '완성',
                          icon: Icons.check_rounded,
                          onPressed:
                              n == PhotoboothPage.pickCount && !_composing
                                  ? _finishPick
                                  : null,
                        ),
                        const SizedBox(height: 8),
                        BoothSecondaryButton(
                          label: '다시 찍기',
                          icon: Icons.replay_rounded,
                          onPressed: _composing ? null : _startCapture,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  /// 고른 순서대로 칸 네 개. 빈 칸은 번호만 보인다.
  Widget _pickedSlots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var k = 0; k < PhotoboothPage.pickCount; k++) ...[
          if (k > 0) const SizedBox(width: 8),
          Flexible(
            child: ConstrainedBox(
              // 고른 순서 확인용이라 큰 화면에서도 작게 둔다.
              constraints: const BoxConstraints(maxWidth: 132),
              child: AspectRatio(
                aspectRatio: StripLayout.cellAspect,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: BoothColors.line, width: 1.2),
                  ),
                  child: k < _picked.length
                      ? _takeImage(_takeThumb(_takes[_picked[k]]))
                      : Center(
                          child: Text('${k + 1}',
                              style: const TextStyle(
                                  color: BoothColors.subInk,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700))),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _takeTile(int i) {
    final order = _picked.indexOf(i);
    final selected = order >= 0;
    return Semantics(
      key: Key('photobooth-take-$i'),
      button: true,
      selected: selected,
      label: '${i + 1}번째 사진',
      hint: '길게 누르면 크게 봐요',
      child: GestureDetector(
        onTap: () => _togglePick(i),
        onLongPress: () => _openTakeViewer(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.all(selected ? 3.5 : 1.5),
          decoration: BoxDecoration(
            color: selected ? BoothColors.red : BoothColors.line,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(selected ? 11 : 12.5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _takeImage(_takeThumb(_takes[i])),
                if (selected)
                  ColoredBox(color: BoothColors.red.withValues(alpha: 0.12)),
                if (selected)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: BoothColors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: BoothColors.onRed, width: 2),
                      ),
                      child: Text('${order + 1}',
                          key: const Key('photobooth-take-badge'),
                          style: const TextStyle(
                              color: BoothColors.onRed,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                Positioned(
                  right: 2,
                  top: 2,
                  child: Semantics(
                    button: true,
                    label: '${i + 1}번째 사진 크게 보기',
                    // 아래 GestureDetector의 의미 정보를 빼므로 누르기 동작을 여기에 단다.
                    onTap: () => _openTakeViewer(i),
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: Key('photobooth-take-zoom-$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openTakeViewer(i),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xB3FFFDF8),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.zoom_in_rounded,
                              size: 20, color: BoothColors.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 크게 보기. 표정을 확인하고 그 자리에서 고르거나 빼고, 옆 사진으로 넘긴다.
  Future<void> _openTakeViewer(int start) async {
    var index = start;
    await showDialog<void>(
      context: context,
      barrierColor: const Color(0xCC1E1512),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) {
          final selected = _picked.contains(index);
          final full = !selected && _picked.length >= PhotoboothPage.pickCount;
          void go(int d) => setDialog(
              () => index = (index + d + _takes.length) % _takes.length);
          return Dialog(
            key: const Key('photobooth-take-viewer'),
            backgroundColor: BoothColors.card,
            insetPadding: const EdgeInsets.all(16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${index + 1}번째 사진',
                              style: const TextStyle(
                                  color: BoothColors.ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ),
                        IconButton(
                          key: const Key('photobooth-viewer-close'),
                          tooltip: '닫기',
                          color: BoothColors.ink,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                        ),
                      ],
                    ),
                    Flexible(
                      child: Row(
                        children: [
                          IconButton(
                            key: const Key('photobooth-viewer-prev'),
                            tooltip: '앞 사진',
                            color: BoothColors.ink,
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () => go(-1),
                          ),
                          Expanded(
                            child: AspectRatio(
                              aspectRatio: StripLayout.cellAspect,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: _takeImage(_takeLarge(_takes[index])),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('photobooth-viewer-next'),
                            tooltip: '다음 사진',
                            color: BoothColors.ink,
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () => go(1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (selected)
                      BoothSecondaryButton(
                        label: '고른 사진에서 빼기',
                        icon: Icons.remove_circle_outline_rounded,
                        onPressed: () {
                          _togglePick(index);
                          Navigator.of(dialogContext).pop();
                        },
                      )
                    else
                      BoothPrimaryButton(
                        label: full ? '네 장을 다 골랐어요' : '이 사진 고르기',
                        icon: Icons.check_rounded,
                        height: 50,
                        onPressed: full
                            ? null
                            : () {
                                _togglePick(index);
                                Navigator.of(dialogContext).pop();
                              },
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _resultView(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return _boothScaffold(
      context,
      isSideBySideResult(size)
          ? _resultWide()
          : _zoomCell != null
              ? _zoomEditor(_zoomCell!)
              : _resultStacked(tall: isWideBooth(size)),
    );
  }

  /// 폰·좁은 세로 태블릿: 위에 큰 미리보기(배경 위 스트립), 아래에 편집 패널, 맨 아래 저장.
  Widget _resultStacked({required bool tall}) {
    return LayoutBuilder(builder: (context, c) {
      final previewHeight =
          (c.maxHeight * (tall ? 0.5 : 0.44)).clamp(160.0, 720.0);
      return Column(
        children: [
          SizedBox(
            height: previewHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Center(child: _previewView()),
            ),
          ),
          Expanded(
            child: _panelCard(
              radius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                child: _tools(zoomButton: true),
              ),
            ),
          ),
          ColoredBox(
            color: BoothColors.card,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: _resultActions(),
            ),
          ),
        ],
      );
    });
  }

  /// 태블릿·넓은 화면: 왼쪽에 큰 미리보기(바로 스티커를 만진다), 오른쪽에 편집 패널과 저장.
  Widget _resultWide() {
    return LayoutBuilder(builder: (context, c) {
      final panel = c.maxWidth >= 1100 ? 420.0 : 360.0;
      return Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 20, 24),
              child: Center(child: _previewView()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 20, 20),
            child: SizedBox(
              width: panel,
              child: _panelCard(
                radius: BorderRadius.circular(24),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                        child: _tools(zoomButton: false),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                      child: _resultActions(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _panelCard({required BorderRadius radius, required Widget child}) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: BoothColors.card,
        borderRadius: radius,
        border: Border.all(color: BoothColors.line, width: 1.2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x225A3A28), blurRadius: 20, offset: Offset(0, 6)),
        ],
      ),
      child: child,
    );
  }

  /// 저장본과 같은 그림(배경 위 스트립). 비율은 저장 형식 그대로다.
  Widget _previewView() {
    final size = _stripStyle.format.size;
    return AspectRatio(
      aspectRatio: size.width / size.height,
      child: DecoratedBox(
        key: const Key('photobooth-result'),
        decoration: const BoxDecoration(
          boxShadow: [
            BoxShadow(
                color: Color(0x405A3A28), blurRadius: 22, offset: Offset(0, 8)),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _stickerCanvas(Offset.zero & size),
            if (_recomposing)
              IgnorePointer(
                child: ColoredBox(
                  key: const Key('photobooth-recomposing'),
                  color: BoothColors.card.withValues(alpha: 0.55),
                  child: const Center(
                    child: CircularProgressIndicator(color: BoothColors.red),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 스티커를 만지는 캔버스. 화면에 걸린 저장본의 형식을 따른다(합성 중에는 이전 형식).
  Widget _stickerCanvas(Rect region) {
    return StickerCanvas(
      base: _basePng!,
      format: _stripStyle.format,
      region: region,
      stickers: _stickers,
      selectedId: _selectedSticker,
      targetCell: _stickers.isEmpty && _zoomCell == null ? null : _stickerCell,
      accent: BoothColors.red,
      onSelect: (id) => setState(() => _selectedSticker = id),
      onCellTap: (cell) => setState(() => _stickerCell = cell),
      onChanged: _onStickerChanged,
      onChangeEnd: _scheduleStickerCompose,
      onDelete: _deleteSticker,
    );
  }

  /// 반짝이·눈 버튼. 한 번에 하나만 켜진다.
  List<Widget> _effectToggles({
    required String keyPrefix,
    required BoothEffect? selected,
    required String semanticPrefix,
    required ValueChanged<BoothEffect> onTap,
  }) =>
      [
        for (final e in BoothEffect.values)
          EffectToggle(
            key: Key('$keyPrefix-${e.name}'),
            on: selected == e,
            icon: e.icon,
            label: e.label,
            semanticLabel: '$semanticPrefix ${e.label} 뿌리기',
            ink: BoothColors.red,
            subInk: BoothColors.subInk,
            onChanged: (_) => onTap(e),
          ),
      ];

  /// 패널 순서: 배경지 패턴 → 색 → 출력 형식 → 문구·메모 → 필터·효과 → 스티커.
  Widget _tools({required bool zoomButton}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _patternGrid(),
        const SizedBox(height: 20),
        _paletteRow(),
        const SizedBox(height: 20),
        _formatRow(),
        const SizedBox(height: 22),
        _textField(
          key: const Key('photobooth-caption'),
          controller: _captionCtl,
          maxLength: captionMaxChars,
          label: '문구',
          hint: defaultCaption,
        ),
        const SizedBox(height: 10),
        _textField(
          key: const Key('photobooth-memo'),
          controller: _memoCtl,
          maxLength: memoMaxChars,
          label: '날짜·한 줄 메모',
          hint: stripDateLabel(_takenAt ?? ref.read(photoboothNowProvider)()),
        ),
        const SizedBox(height: 14),
        const BoothSectionTitle('필터'),
        _filterPicker(
          alignment: WrapAlignment.start,
          onChanged: _changeResultFilter,
          trailing: _effectToggles(
            keyPrefix: 'photobooth-strip-effect',
            selected: _stripEffect,
            semanticPrefix: '사진에',
            onTap: _toggleStripEffect,
          ),
        ),
        const SizedBox(height: 18),
        const BoothSectionTitle('스티커'),
        _stickerTools(zoomButton: zoomButton),
      ],
    );
  }

  /// 문구·메모 입력칸. 글자는 16px 이상(iOS Safari가 작은 입력칸을 확대한다).
  Widget _textField({
    required Key key,
    required TextEditingController controller,
    required int maxLength,
    required String label,
    required String hint,
  }) {
    return TextField(
      key: key,
      controller: controller,
      maxLength: maxLength,
      textInputAction: TextInputAction.done,
      onChanged: _onResultTextChanged,
      onSubmitted: _onResultTextSubmitted,
      cursorColor: BoothColors.red,
      style: const TextStyle(fontSize: 16, color: BoothColors.ink),
      decoration: boothInputDecoration(label: label, hint: hint),
    );
  }

  /// 배경지 패턴 고르기. 지금 고른 색으로 그린 견본 타일. 새해 패턴 뒤에 "내 이미지".
  Widget _patternGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoothSectionTitle('배경지',
            value: _useBackdrop ? '내 이미지' : _pattern.label),
        _patternTiles(BoothPattern.newYear, withMyImage: true),
      ],
    );
  }

  Widget _patternTiles(List<BoothPattern> patterns,
      {bool withMyImage = false}) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 8.0;
      const perRow = 4;
      final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final p in patterns)
            _PatternTile(
              key: Key('photobooth-pattern-${p.name}'),
              pattern: p,
              palette: _palette,
              selected: p == _pattern && !_useBackdrop,
              width: w,
              onTap: () => _changePattern(p),
            ),
          if (withMyImage)
            _MyBackdropTile(
              key: const Key('photobooth-pattern-my-image'),
              image: _backdrop,
              selected: _useBackdrop,
              width: w,
              onTap: _pickingImage ? null : _onMyBackdropTap,
            ),
        ],
      );
    });
  }

  Widget _paletteSwatches(List<BoothPalette> palettes) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        for (final c in palettes)
          _PaletteSwatch(
            key: Key('photobooth-palette-${c.name}'),
            palette: c,
            selected: c == _palette,
            onTap: () => _changePalette(c),
          ),
      ],
    );
  }

  Widget _paletteRow() {
    final open = _showPastSeason;
    // 크리스마스 것을 고른 동안은 접으면 고른 값이 사라져 보여서 접지 않는다.
    final locked = !_pastSeasonClosable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoothSectionTitle('색', value: _palette.label),
        _paletteSwatches(BoothPalette.newYear),
        const SizedBox(height: 14),
        PastSeasonToggle(
          key: const Key('photobooth-past-season'),
          label: '지난 시즌 크리스마스',
          detail: '배경지 ${BoothPattern.christmas.length}개, '
              '색 ${BoothPalette.christmas.length}개',
          expanded: open,
          onTap: locked
              ? null
              : () => setState(() => _pastSeason = !_pastSeason),
        ),
        if (open) ...[
          const SizedBox(height: 10),
          _patternTiles(BoothPattern.christmas),
          const SizedBox(height: 12),
          _paletteSwatches(BoothPalette.christmas),
        ],
      ],
    );
  }

  /// 지금 고른 배경지·색이 모두 새해 것이면 지난 시즌 묶음을 접을 수 있다.
  bool get _pastSeasonClosable =>
      (_useBackdrop || _pattern.season == BoothSeason.newYear) &&
      _palette.season == BoothSeason.newYear;

  Widget _formatRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoothSectionTitle('출력 형식',
            value:
                '${_format.size.width.toInt()}×${_format.size.height.toInt()}'),
        Row(
          children: [
            for (final f in StripFormat.values) ...[
              if (f != StripFormat.values.first) const SizedBox(width: 8),
              Expanded(
                child: _FormatChip(
                  key: Key('photobooth-format-${f.name}'),
                  format: f,
                  selected: f == _format,
                  onTap: () => _changeFormat(f),
                ),
              ),
            ],
          ],
        ),
        if (_format == StripFormat.twin)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('같은 스트립 두 줄이에요. 인화해서 가운데를 잘라 나눠 가져요.',
                style: TextStyle(
                    color: BoothColors.subInk, fontSize: 12.5, height: 1.35)),
          ),
      ],
    );
  }

  Widget _stickerTools({required bool zoomButton}) {
    final canAuto = ref.read(faceFinderProvider) != null;
    const hintStyle =
        TextStyle(color: BoothColors.subInk, fontSize: 12.5, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StickerPalette(
          enabled: !_findingFaces && !_pickingImage,
          accent: BoothColors.red,
          border: BoothColors.line,
          onPick: _addSticker,
          userImages: _stickerImages.images,
          onAddUserImage: _addUserImageSticker,
          onPickUserImage: (img) =>
              _addSticker(StickerKind.myImage, image: img),
          pastExpanded: _pastStickers,
          onTogglePast: () => setState(() => _pastStickers = !_pastStickers),
        ),
        if (canAuto)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                SizedBox(
                  height: 32,
                  child: FittedBox(
                    child: Switch(
                      key: const Key('photobooth-sticker-auto'),
                      value: _autoFace,
                      activeTrackColor: BoothColors.red,
                      onChanged: (v) => setState(() => _autoFace = v),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Flexible(
                  child: Text('얼굴에 맞추기',
                      style: TextStyle(
                          color: BoothColors.ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        if (_findingFaces)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Row(children: [
              SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: BoothColors.red)),
              SizedBox(width: 8),
              Text('얼굴 찾는 중', style: hintStyle),
            ]),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                _selectedSticker != null
                    ? '끌어서 옮기고, 두 손가락이나 모서리 손잡이로 크기·각도를 바꿔요.'
                    : _autoFace && canAuto
                        ? '얼굴을 찾아 컷마다 붙여 줘요. 얼굴 인식은 이 기기 안에서만 해요.'
                        : '고른 칸 가운데에 붙어요. 빈 곳을 눌러 칸을 골라요.',
                style: hintStyle),
          ),
        if (zoomButton)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('photobooth-sticker-zoom'),
              onPressed: () => setState(() {
                _zoomCell = _selectedStickerCell ?? _stickerCell;
              }),
              style: TextButton.styleFrom(foregroundColor: BoothColors.redDeep),
              icon: const Icon(Icons.zoom_in_rounded),
              label: const Text('크게 보고 붙이기'),
            ),
          ),
      ],
    );
  }

  int? get _selectedStickerCell {
    for (final s in _stickers) {
      if (s.id == _selectedSticker) return s.cell;
    }
    return null;
  }

  /// 폰: 칸 하나를 화면 폭으로 키워 스티커를 붙이고 다듬는다.
  Widget _zoomEditor(int cell) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              for (var i = 0; i < StripLayout.cells.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    key: Key('photobooth-zoom-cell-$i'),
                    label: Center(child: Text('${i + 1}컷')),
                    selected: i == cell,
                    showCheckmark: false,
                    selectedColor: BoothColors.red,
                    backgroundColor: BoothColors.card,
                    side: const BorderSide(color: BoothColors.line),
                    labelStyle: TextStyle(
                        color: i == cell ? BoothColors.onRed : BoothColors.ink,
                        fontWeight: FontWeight.w700),
                    onSelected: (_) => setState(() {
                      _zoomCell = i;
                      _stickerCell = i;
                      _selectedSticker = null;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AspectRatio(
            aspectRatio: StripLayout.cellAspect,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _stickerCanvas(_stripStyle.format.cellRect(cell)),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: _stickerTools(zoomButton: false),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: BoothPrimaryButton(
            label: '다 붙였어요',
            icon: Icons.check_rounded,
            height: 50,
            onPressed: () => setState(() => _zoomCell = null),
          ),
        ),
      ],
    );
  }

  bool get _saveLocked =>
      _saving || _recomposing || _captionDebounce != null || _stickersPending;

  Widget _resultActions() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BoothPrimaryButton(
          key: const Key('photobooth-save'),
          label: '사진 저장',
          icon: Icons.download_rounded,
          onPressed: _saveLocked ? null : _save,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (_takes.length > PhotoboothPage.pickCount) ...[
              Expanded(
                child: BoothSecondaryButton(
                  key: const Key('photobooth-repick'),
                  label: '사진 다시 고르기',
                  icon: Icons.grid_view_rounded,
                  onPressed: _recomposing ? null : _repick,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: BoothSecondaryButton(
                label: '다시 찍기',
                icon: Icons.replay_rounded,
                onPressed: _startCapture,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 배경지 패턴 견본 타일. 고른 타일은 레드 테두리와 바느질 점선.
class _PatternTile extends StatelessWidget {
  const _PatternTile({
    super.key,
    required this.pattern,
    required this.palette,
    required this.selected,
    required this.width,
    required this.onTap,
  });

  final BoothPattern pattern;
  final BoothPalette palette;
  final bool selected;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${pattern.label} 배경지',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: _TileFrame(
          width: width,
          selected: selected,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PatternSwatchPainter(pattern, palette),
            ),
          ),
        ),
      ),
    );
  }
}

/// 타일 테두리: 고르면 레드 테두리 + 안쪽 아이보리 바느질 점선.
class _TileFrame extends StatelessWidget {
  const _TileFrame(
      {required this.width, required this.selected, required this.child});

  final double width;
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: width,
      height: width * 0.78,
      padding: EdgeInsets.all(selected ? 3 : 1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: selected ? BoothColors.red : BoothColors.line,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(selected ? 11 : 12.5),
        child: CustomPaint(
          foregroundPainter: selected
              ? const StitchPainter(
                  color: Color(0xE6FFF8EC), radius: 11, inset: 4, width: 1.5)
              : null,
          child: child,
        ),
      ),
    );
  }
}

class _PatternSwatchPainter extends CustomPainter {
  _PatternSwatchPainter(this.pattern, this.palette);

  final BoothPattern pattern;
  final BoothPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    // 작은 타일에 무늬가 몇 번 반복돼 보이도록 줄여 그린다.
    paintPattern(canvas, Offset.zero & size, pattern, palette,
        unit: (size.width / 260).clamp(0.22, 0.5));
  }

  @override
  bool shouldRepaint(_PatternSwatchPainter old) =>
      old.pattern != pattern || old.palette != palette;
}

/// 배경지 끝의 "내 이미지". 고르기 전에는 고르기 버튼, 고른 뒤에는 그 이미지.
/// 고른 상태에서 누르면 다른 이미지로 바꾼다.
class _MyBackdropTile extends StatelessWidget {
  const _MyBackdropTile({
    super.key,
    required this.image,
    required this.selected,
    required this.width,
    required this.onTap,
  });

  final ui.Image? image;
  final bool selected;
  final double width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final img = image;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: img == null
          ? '내 이미지 배경지 고르기'
          : selected
              ? '내 이미지 배경지, 누르면 다른 이미지로 바꿔요'
              : '내 이미지 배경지',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: _TileFrame(
          width: width,
          selected: selected,
          child: img == null
              ? const ColoredBox(
                  color: Colors.white,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: EdgeInsets.all(4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_photo_alternate_rounded,
                                color: BoothColors.red, size: 22),
                            SizedBox(height: 2),
                            Text('내 이미지',
                                style: TextStyle(
                                    color: BoothColors.red,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    RawImage(image: img, fit: BoxFit.cover),
                    if (selected)
                      Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          margin: const EdgeInsets.all(5),
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                              color: BoothColors.red, shape: BoxShape.circle),
                          child: const Icon(Icons.edit_rounded,
                              size: 12, color: BoothColors.onRed),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// 색 견본: 바탕(왼쪽 위)과 무늬(오른쪽 아래)를 사선으로 나누고 보조색 점.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    super.key,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final BoothPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${palette.label} 색',
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
                color: selected ? BoothColors.red : BoothColors.line,
                width: selected ? 2.6 : 1.2),
          ),
          child: CustomPaint(painter: _PaletteSwatchPainter(palette)),
        ),
      ),
    );
  }
}

class _PaletteSwatchPainter extends CustomPainter {
  _PaletteSwatchPainter(this.palette);
  final BoothPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.save();
    canvas.clipPath(Path()..addOval(r));
    canvas.drawRect(r, Paint()..color = palette.base);
    canvas.drawPath(
        Path()
          ..moveTo(r.right, r.top)
          ..lineTo(r.right, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close(),
        Paint()..color = palette.motif);
    canvas.drawCircle(
        r.center, size.width * 0.14, Paint()..color = palette.accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PaletteSwatchPainter old) => old.palette != palette;
}

/// 출력 형식 칩. 안에 형식 비율대로 작은 그림(스트립 자리 표시)을 그린다.
class _FormatChip extends StatelessWidget {
  const _FormatChip({
    super.key,
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final StripFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? BoothColors.onRed : BoothColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: '${format.label} 형식',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? BoothColors.red : Colors.white,
        shape: StadiumBorder(
            side: BorderSide(
                color: selected ? BoothColors.red : BoothColors.line,
                width: 1.4)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              // 좁은 패널에서도 이름이 잘리지 않게 칩 안 내용을 줄여 넣는다.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 22,
                      child:
                          CustomPaint(painter: _FormatIconPainter(format, fg)),
                    ),
                    const SizedBox(width: 6),
                    Text(format.label,
                        maxLines: 1,
                        style: TextStyle(
                            color: fg,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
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

class _FormatIconPainter extends CustomPainter {
  _FormatIconPainter(this.format, this.color);
  final StripFormat format;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fs = format.size;
    final k = math.min(size.width / fs.width, size.height / fs.height);
    final outer = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: fs.width * k,
        height: fs.height * k);
    canvas.drawRRect(
        RRect.fromRectAndRadius(outer, const Radius.circular(2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = color);
    final fill = Paint()..color = color;
    for (final p in format.papers) {
      final r = p.paper;
      canvas.drawRect(
          Rect.fromLTWH(outer.left + r.left * k, outer.top + r.top * k,
              r.width * k, r.height * k),
          fill);
    }
  }

  @override
  bool shouldRepaint(_FormatIconPainter old) =>
      old.format != format || old.color != color;
}
