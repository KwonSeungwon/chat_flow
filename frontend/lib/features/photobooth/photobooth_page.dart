import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'booth_camera.dart';
import 'booth_controls.dart';
import 'photo_filter.dart';
import 'photo_input.dart';
import 'face_finder.dart';
import 'snowfall.dart';
import 'sticker_canvas.dart';
import 'stickers.dart';
import 'strip_composer.dart';
import 'strip_share.dart';
import 'user_images.dart';

enum _Stage { capture, result }

/// 플래시가 켜졌다가 사라지는 시간.
const _flashFade = Duration(milliseconds: 280);

enum _Cam { loading, ready, unavailable }

/// 태블릿처럼 넓은 화면(짧은 변 600 이상이거나 폭 900 이상)이면 좌우로 나눠 놓는다.
bool isWideBooth(Size size) => size.shortestSide >= 600 || size.width >= 900;

/// 크리스마스 네컷: 들어오면 바로 네 장 연속 촬영 → 결과에서 배경지·꾸미기 → 저장.

/// 촬영 화면의 색. 배경지는 찍은 뒤에 고르므로 촬영 화면은 첫 배경지 톤으로 고정한다.
const _boothTone = XmasFrame.snowNight;

class PhotoboothPage extends ConsumerStatefulWidget {
  const PhotoboothPage({super.key});

  /// 기본 타이머. 촬영 화면에서 [timerChoices] 중 하나로 바꿀 수 있다.
  static const countdownSeconds = 3;
  static const timerChoices = [3, 5, 10];
  static const shotCount = 4;

  /// 컷 사이에 방금 찍은 장면을 멈춰 보여 주는 시간.
  static const freezeDuration = Duration(milliseconds: 700);

  @override
  ConsumerState<PhotoboothPage> createState() => _PhotoboothPageState();
}

class _PhotoboothPageState extends ConsumerState<PhotoboothPage>
    with WidgetsBindingObserver {
  _Stage _stage = _Stage.capture;
  // 결과 화면에서 고르는 배경지. 처음 결과는 첫 번째 배경지로 만든다.
  XmasFrame _frame = XmasFrame.values.first;
  PhotoFilter _filter = PhotoFilter.original;
  // 미리보기에 눈 내리기 / 결과 칸에 눈 뿌리기. 결과의 눈 배치는 [_snowSeed]로 고정한다.
  bool _snowPreview = true;
  bool _snowOnStrip = true;
  int _snowSeed = 0;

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

  // 결과 화면에서 배경지를 바꿀 때 다시 합성할 원본(찍은 컷 또는 고른 사진).
  List<Uint8List> _sources = const [];
  bool _sourcesMirror = false;
  // 화면의 스트립에 들어간 꾸미기 값. 다시 합성이 실패하면 선택을 이 값으로 되돌린다.
  StripStyle _stripStyle = const StripStyle();
  // 화면의 스트립에 들어간 문구 입력값. 다시 합성이 실패하면 입력칸을 이 값으로 되돌린다.
  String _stripCaptionText = '';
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

  // 하단 문구. 결과 화면에서만 고친다.
  final _captionCtl = TextEditingController();
  Timer? _captionDebounce;
  String get _caption => normalizeCaption(_captionCtl.text);

  StripStyle get _style => StripStyle(
        frame: _frame,
        caption: _caption,
        filter: _filter,
        snowSeed: _snowOnStrip ? _snowSeed : null,
        stickers: _stickers,
        backdrop: _useBackdrop ? _backdrop : null,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 프레임 고르기 없이 바로 촬영 화면에서 시작한다.
    _snowSeed = ref.read(photoboothSeedProvider)();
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
    _stickerImages.disposeAll();
    _backdropImages.disposeAll();
    _StripPreviewPainter.clearCache();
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

  // ── 촬영 흐름

  void _startCapture() {
    _stopTimers();
    _captionDebounce?.cancel();
    _captionDebounce = null;
    _stickerDebounce?.cancel();
    _stickerDebounce = null;
    _composeGen++;
    _snowSeed = ref.read(photoboothSeedProvider)();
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
      _sources = const [];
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
      setState(() => _running = false);
      _compose(List.of(_shots), mirror: !cam.capturesMirrored);
    }
  }

  Future<void> _compose(List<Uint8List> shots, {required bool mirror}) async {
    final takenAt = ref.read(photoboothNowProvider)();
    final gen = ++_composeGen;
    // 결과의 눈은 처음엔 미리보기 설정을 따른다.
    _snowOnStrip = _snowPreview;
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
        _sourcesMirror = mirror;
        _stripStyle = style;
        _stripCaptionText = _captionCtl.text;
        _recomposing = false;
        _takenAt = takenAt;
        _stage = _Stage.result;
      });
    } catch (_) {
      if (_disposed || gen != _composeGen) return;
      setState(() {
        _composing = false;
        _freezeShot = null;
        _shots.clear();
        _notice = '네컷을 만들지 못했어요. 다시 찍어 주세요.';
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
    if (style == _stripStyle && baseStyle == _baseStyle) {
      // 화면·저장본과 같은 꾸미기로 돌아왔다. 세대만 올려 늦게 올 앞선 합성을 버린다.
      setState(() {
        _recomposing = false;
        _stickersPending = false;
        _stripCaptionText = captionText;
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
      if (baseStyle != _baseStyle) {
        base = await composer(_sources, baseStyle, takenAt,
            mirror: _sourcesMirror);
        if (_disposed || gen != _composeGen) return;
      }
      final png = style.stickers.isEmpty
          ? base
          : await composer(_sources, style, takenAt, mirror: _sourcesMirror);
      if (_disposed || gen != _composeGen) return;
      setState(() {
        _strip = png;
        _basePng = base;
        _baseStyle = baseStyle;
        _stripStyle = style;
        _stripCaptionText = captionText;
        _recomposing = false;
        _trimUserImages();
      });
    } catch (_) {
      if (_disposed || gen != _composeGen) return;
      final shown = _stripStyle;
      final message = style.frame != shown.frame ||
              !identical(style.backdrop, shown.backdrop)
          ? '배경지를 바꾸지 못했어요. 다시 골라 주세요.'
          : style.filter != shown.filter
              ? '필터를 바꾸지 못했어요. 다시 골라 주세요.'
              : style.snowSeed != shown.snowSeed
                  ? '눈을 바꾸지 못했어요. 다시 눌러 주세요.'
                  : !listEquals(style.stickers, shown.stickers)
                      ? '스티커를 바꾸지 못했어요. 다시 해 주세요.'
                      : '문구를 바꾸지 못했어요. 다시 입력해 주세요.';
      _captionDebounce?.cancel();
      _captionDebounce = null;
      _stickerDebounce?.cancel();
      _stickerDebounce = null;
      setState(() {
        _recomposing = false;
        _frame = shown.frame;
        _useBackdrop = shown.backdrop != null;
        if (shown.backdrop case final b?) _backdrop = b;
        _filter = shown.filter;
        _snowOnStrip = shown.snowSeed != null;
        _stickers = shown.stickers;
        _stickersPending = false;
        if (!_stickers.any((s) => s.id == _selectedSticker)) {
          _selectedSticker = null;
        }
        // 화면의 스트립과 입력칸이 어긋난 채 저장되지 않게 되돌린다.
        _captionCtl.text = _stripCaptionText;
        _trimUserImages();
      });
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // ── 스티커

  static const _stickerStartWidth = {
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

  /// 결과 화면에서 문구를 고치면 입력이 멈춘 뒤 한 번 다시 합성한다.
  void _onResultCaptionChanged(String _) {
    _captionDebounce?.cancel();
    // 다시 합성할 때까지 저장을 잠근다(입력칸과 다른 문구가 저장되지 않게).
    setState(() {
      _captionDebounce = Timer(const Duration(milliseconds: 600), () {
        _captionDebounce = null;
        if (!_disposed) _recompose();
      });
    });
  }

  void _onResultCaptionSubmitted(String _) {
    _captionDebounce?.cancel();
    _captionDebounce = null;
    _recompose();
  }

  void _changeResultFrame(XmasFrame f) {
    // 내 이미지를 읽는 동안 바꾸면 읽기가 끝난 뒤 선택이 뒤집힌다.
    if (_pickingImage || (f == _frame && !_useBackdrop)) return;
    setState(() {
      _frame = f;
      _useBackdrop = false;
    });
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

  void _toggleStripSnow() {
    setState(() => _snowOnStrip = !_snowOnStrip);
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
    if (result.files.length != PhotoboothPage.shotCount) {
      _clearPickedCopies();
      setState(
          () => _notice = '사진을 4장 골라 주세요. 지금 ${result.files.length}장을 골랐어요.');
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
    await _compose(bytes, mirror: false);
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
    return 'christmas-4cut-${t.year}${two(t.month)}${two(t.day)}'
        '-${two(t.hour)}${two(t.minute)}${two(t.second)}.png';
  }

  // ── 화면

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      _Stage.capture => _captureView(context),
      _Stage.result => _resultView(context),
    };
  }

  Widget _timerPicker(XmasFrame f) => TimerPicker(
        key: const Key('photobooth-timer'),
        choices: PhotoboothPage.timerChoices,
        selected: _countdownSeconds,
        // 찍는 동안에는 바꾸지 않는다(다음 컷 간격이 갑자기 바뀌지 않게).
        enabled: !_running && !_composing,
        ink: f.ink,
        subInk: f.subInk,
        onChanged: (v) => setState(() => _countdownSeconds = v),
      );

  /// 하단 문구 입력칸. 글자는 16px 이상(iOS Safari가 작은 입력칸을 확대한다).
  Widget _captionField({
    required ValueChanged<String> onChanged,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      key: const Key('photobooth-caption'),
      controller: _captionCtl,
      maxLength: captionMaxChars,
      textInputAction: TextInputAction.done,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 16),
      decoration: const InputDecoration(
        labelText: '아래 문구',
        hintText: defaultCaption,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        isDense: true,
      ),
    );
  }

  Widget _captureView(BuildContext context) {
    const f = _boothTone;
    return Scaffold(
      backgroundColor: f.background,
      appBar: AppBar(
        title: const Text('크리스마스 네컷'),
        backgroundColor: Colors.transparent,
        foregroundColor: f.ink,
        titleTextStyle: Theme.of(context)
            .appBarTheme
            .titleTextStyle
            ?.copyWith(color: f.ink),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final filters = FilterPicker(
            selected: _filter,
            ink: f.ink,
            subInk: f.subInk,
            onChanged: (v) => setState(() => _filter = v),
            trailing: SnowToggle(
              key: const Key('photobooth-snow-toggle'),
              on: _snowPreview,
              label: '눈',
              semanticLabel: '미리보기에 눈 내리기',
              ink: f.ink,
              subInk: f.subInk,
              onChanged: (v) => setState(() => _snowPreview = v),
            ),
          );
          final wide = isWideBooth(MediaQuery.sizeOf(context));
          if (wide && c.maxHeight > c.maxWidth) {
            // 세로 태블릿: 옆에 두면 미리보기가 작아져서, 화면 폭 미리보기 아래에
            // 진행 썸네일·필터(왼쪽)와 셔터(오른쪽)를 좌우로 놓는다.
            final previewWidth = math.max(
                160.0, math.min(c.maxWidth - 48, (c.maxHeight - 260) * 4 / 3));
            final filtersStart = FilterPicker(
              selected: _filter,
              ink: f.ink,
              subInk: f.subInk,
              alignment: WrapAlignment.start,
              onChanged: (v) => setState(() => _filter = v),
              trailing: filters.trailing,
            );
            return Column(
              children: [
                const SizedBox(height: 12),
                _previewBox(f, previewWidth),
                const SizedBox(height: 20),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        (c.maxWidth - previewWidth) / 2,
                        0,
                        (c.maxWidth - previewWidth) / 2,
                        20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _progress(f),
                              const SizedBox(height: 16),
                              filtersStart,
                              if (_cam == _Cam.ready) ...[
                                const SizedBox(height: 10),
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: _timerPicker(f)),
                              ],
                              const SizedBox(height: 8),
                              Expanded(child: _status(f)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 32),
                        if (_cam == _Cam.ready) _shutter(f),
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
            final previewWidth = math.max(160.0,
                math.min(c.maxWidth - panel - 56, (c.maxHeight - 40) * 4 / 3));
            return Row(
              children: [
                Expanded(
                  child: Center(child: _previewBox(f, previewWidth)),
                ),
                SizedBox(
                  width: panel,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 24, 20),
                    child: Column(
                      children: [
                        _progress(f),
                        const SizedBox(height: 20),
                        filters,
                        const SizedBox(height: 12),
                        Expanded(child: _status(f)),
                        if (_cam == _Cam.ready) ...[
                          _timerPicker(f),
                          const SizedBox(height: 16),
                          _shutter(f),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          final previewWidth = math.max(
              120.0,
              math.min(math.min(c.maxWidth - 32, 560.0),
                  (c.maxHeight - 354) * 4 / 3));
          return Center(
            child: SizedBox(
              width: previewWidth,
              child: Column(
                children: [
                  const SizedBox(height: 4),
                  _progress(f),
                  const SizedBox(height: 14),
                  _previewBox(f, previewWidth),
                  const SizedBox(height: 8),
                  filters,
                  const SizedBox(height: 4),
                  Expanded(child: _status(f)),
                  // 폰: 셔터 바로 위 가운데에 타이머.
                  if (_cam == _Cam.ready) ...[
                    FittedBox(fit: BoxFit.scaleDown, child: _timerPicker(f)),
                    const SizedBox(height: 10),
                    _shutter(f),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _progress(XmasFrame f) {
    final mirrorThumb = !(_camera?.capturesMirrored ?? true);
    return Row(
      children: [
        for (var i = 0; i < PhotoboothPage.shotCount; i++) ...[
          Container(
            width: 40,
            height: 30,
            margin: const EdgeInsets.only(right: 6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: f.placeholder,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: f.ink.withValues(
                    alpha: i == _shots.length && _running ? 1 : 0.35),
                width: i == _shots.length && _running ? 2.5 : 1.5,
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
        ],
        const Spacer(),
        Text('${_shots.length} / ${PhotoboothPage.shotCount}',
            style: TextStyle(
                color: f.ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    );
  }

  Widget _previewBox(XmasFrame f, double width) {
    final cam = _camera;
    Widget inner;
    if (_cam == _Cam.ready && cam != null) {
      inner = cam.buildPreview(_filter);
    } else if (_cam == _Cam.loading) {
      inner = Center(child: CircularProgressIndicator(color: f.ink));
    } else {
      inner = _unavailable(f);
    }
    return SizedBox(
      width: width,
      height: width * 3 / 4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: f.cellLine, width: 3),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: f.placeholder),
              inner,
              if (_snowPreview && _cam == _Cam.ready) const SnowfallOverlay(),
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
                  color: f.background.withValues(alpha: 0.85),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      CircularProgressIndicator(color: f.ink),
                      const SizedBox(height: 12),
                      Text('네컷을 만드는 중',
                          style: TextStyle(color: f.ink, fontSize: 14)),
                    ]),
                  ),
                ),
            ],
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

  Widget _unavailable(XmasFrame f) {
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
          '이 기기에서 카메라를 찾을 수 없어요. 갖고 있는 사진 4장으로 만들 수 있어요.',
        ),
      CameraIssue.insecure => (
          '이 주소에서는 카메라를 켤 수 없어요',
          '브라우저는 https 주소에서만 카메라를 열어요. https://app.gossiplog.com 으로 다시 열어 주세요.',
        ),
      CameraIssue.unknown => (
          '카메라를 쓸 수 없어요',
          '설정에서 카메라를 허용하면 바로 찍을 수 있어요. 갖고 있는 사진 4장으로 만들어도 돼요.',
        ),
    };
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.no_photography_rounded, color: f.ink, size: 30),
          const SizedBox(height: 8),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: f.ink, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Flexible(
            child: Text(
              body,
              textAlign: TextAlign.center,
              overflow: TextOverflow.fade,
              style: TextStyle(color: f.subInk, fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _status(XmasFrame f) {
    final textStyle = TextStyle(color: f.ink, fontSize: 14, height: 1.4);
    final children = <Widget>[];
    if (_cam == _Cam.unavailable) {
      children.addAll([
        FilledButton.icon(
          onPressed: _composing ? null : _pickPhotos,
          icon: const Icon(Icons.photo_library_rounded),
          label: const Text('사진 4장 고르기'),
          style: FilledButton.styleFrom(
            backgroundColor: f.ink,
            foregroundColor: f.background,
            minimumSize: const Size.fromHeight(48),
          ),
        ),
        TextButton(
          onPressed: _composing ? null : _openCamera,
          style: TextButton.styleFrom(foregroundColor: f.ink),
          child: const Text('카메라 다시 켜기'),
        ),
      ]);
    } else if (_shotFailed) {
      children.addAll([
        Text('${_shots.length + 1}번째 컷을 못 찍었어요.',
            textAlign: TextAlign.center, style: textStyle),
        TextButton(
          onPressed: _startRun,
          style: TextButton.styleFrom(foregroundColor: f.ink),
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
            style: TextButton.styleFrom(foregroundColor: f.ink),
          ),
        ));
      }
    } else if (_cam == _Cam.ready && !_composing) {
      children.addAll([
        Text('둘이 화면 안에 들어오면 셔터를 눌러요. 배경지는 찍은 뒤에 골라요.',
            textAlign: TextAlign.center, style: textStyle),
        const SizedBox(height: 4),
        Text('사진은 이 기기 안에서만 만들어지고 서버에 올라가지 않아요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: f.subInk, fontSize: 12.5, height: 1.35)),
      ]);
    }
    if (_notice != null) {
      children.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(_notice!,
            textAlign: TextAlign.center,
            style: textStyle.copyWith(fontWeight: FontWeight.w700)),
      ));
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _shutter(XmasFrame f) {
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
            width: 76,
            height: 76,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: f.ink, width: 4),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: f.ink),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resultView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wide = isWideBooth(MediaQuery.sizeOf(context));
    return Scaffold(
      appBar: AppBar(title: const Text('크리스마스 네컷')),
      body: SafeArea(
        child: wide
            ? _resultWide(scheme)
            : _zoomCell != null
                ? _zoomEditor(scheme, _zoomCell!)
                : _resultPhone(scheme),
      ),
    );
  }

  /// 폰: 왼쪽에 세로 스트립, 오른쪽에 꾸미기 도구, 아래에 다시 찍기·저장.
  Widget _resultPhone(ColorScheme scheme) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: LayoutBuilder(builder: (context, c) {
              final stripWidth = math.min(c.maxHeight / 3, c.maxWidth * 0.52);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                      width: stripWidth,
                      child: Center(child: _stripView(scheme))),
                  const SizedBox(width: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      child: _tools(scheme, wide: false),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _resultActions(),
        ),
      ],
    );
  }

  /// 태블릿·넓은 화면: 왼쪽에 큰 스트립(바로 스티커를 만진다), 오른쪽에 도구와 저장.
  Widget _resultWide(ColorScheme scheme) {
    return LayoutBuilder(builder: (context, c) {
      final panel = c.maxWidth >= 1100 ? 400.0 : 340.0;
      // 스트립과 도구를 한 덩어리로 가운데에 모은다(가로 태블릿에서 사이가 벌어지지 않게).
      final stripWidth =
          math.min((c.maxHeight - 32) / 3, c.maxWidth - panel - 64);
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 12, 16),
              child: SizedBox(width: stripWidth, child: _stripView(scheme)),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: panel,
              height: c.maxHeight,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(0, 16, 24, 16),
                      child: _tools(scheme, wide: true),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 0, 24, 20),
                    child: _resultActions(),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _stripView(ColorScheme scheme) {
    return AspectRatio(
      aspectRatio: 1 / 3,
      child: DecoratedBox(
        key: const Key('photobooth-result'),
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.18),
                blurRadius: 18,
                offset: const Offset(0, 6)),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _stickerCanvas(scheme, StickerCanvas.fullStrip),
            if (_recomposing)
              IgnorePointer(
                child: ColoredBox(
                  key: const Key('photobooth-recomposing'),
                  color: scheme.surface.withValues(alpha: 0.55),
                  child: Center(
                    child: CircularProgressIndicator(color: scheme.primary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stickerCanvas(ColorScheme scheme, Rect region) {
    return StickerCanvas(
      base: _basePng!,
      region: region,
      stickers: _stickers,
      selectedId: _selectedSticker,
      targetCell: _stickers.isEmpty && _zoomCell == null ? null : _stickerCell,
      accent: scheme.primary,
      onSelect: (id) => setState(() => _selectedSticker = id),
      onCellTap: (cell) => setState(() => _stickerCell = cell),
      onChanged: _onStickerChanged,
      onChangeEnd: _scheduleStickerCompose,
      onDelete: _deleteSticker,
    );
  }

  Widget _sectionTitle(ColorScheme scheme, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      );

  Widget _tools(ColorScheme scheme, {required bool wide}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _frameRail(scheme, thumbWidth: wide ? 58 : 44),
        const SizedBox(height: 16),
        _sectionTitle(scheme, '필터'),
        FilterPicker(
          selected: _filter,
          ink: scheme.primary,
          subInk: scheme.onSurfaceVariant,
          onChanged: _changeResultFilter,
          alignment: WrapAlignment.start,
          trailing: SnowToggle(
            key: const Key('photobooth-snow-strip'),
            on: _snowOnStrip,
            label: '눈',
            semanticLabel: '사진에 눈 뿌리기',
            ink: scheme.primary,
            subInk: scheme.onSurfaceVariant,
            onChanged: (_) => _toggleStripSnow(),
          ),
        ),
        const SizedBox(height: 14),
        _sectionTitle(scheme, '스티커'),
        _stickerTools(scheme, zoomButton: !wide),
        const SizedBox(height: 16),
        _captionField(
          onChanged: _onResultCaptionChanged,
          onSubmitted: _onResultCaptionSubmitted,
        ),
      ],
    );
  }

  /// 배경지 고르기. 결과 화면에서 가장 먼저 보이는 도구다. 실제 배경지를 작은 1:3
  /// 스트립으로 그려 가로로 넘겨 보고, 고른 것은 테두리와 이름으로 표시한다.
  Widget _frameRail(ColorScheme scheme, {required double thumbWidth}) {
    final fontFamily = Theme.of(context).textTheme.titleLarge?.fontFamily;
    final date = _takenAt ?? ref.read(photoboothNowProvider)();
    const ring = 3.0 + 2.5; // 고른 표시 안쪽 여백 + 테두리
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('배경지',
                  style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(_useBackdrop ? '내 이미지' : _frame.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: scheme.primary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        LayoutBuilder(builder: (context, c) {
          // 넘겨 볼 수 있다는 걸 알 수 있게, 다 들어가지 않으면 마지막 썸네일이
          // 반쯤 걸리도록 크기를 맞춘다.
          const gap = 6.0;
          const slot = ring * 2 + gap;
          final n = XmasFrame.values.length + 1; // + 내 이미지
          var w = thumbWidth;
          final fits = ((c.maxWidth + gap) / (w + slot)).floor();
          if (fits < n) {
            w = math.max(32.0, c.maxWidth / (fits + 0.5) - slot);
          }
          return SizedBox(
            height: w * 3 + ring * 2,
            // 일곱 장뿐이라 한 번에 만든다(화면 밖 썸네일도 접근성 트리에 남는다).
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in XmasFrame.values) ...[
                    if (f != XmasFrame.values.first) const SizedBox(width: gap),
                    _FrameThumb(
                      frame: f,
                      selected: f == _frame && !_useBackdrop,
                      width: w,
                      date: date,
                      fontFamily: fontFamily,
                      onTap: () => _changeResultFrame(f),
                    ),
                  ],
                  const SizedBox(width: gap),
                  _MyBackdropThumb(
                    image: _backdrop,
                    selected: _useBackdrop,
                    width: w,
                    date: date,
                    fontFamily: fontFamily,
                    onTap: _pickingImage ? null : _onMyBackdropTap,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _stickerTools(ColorScheme scheme, {required bool zoomButton}) {
    final canAuto = ref.read(faceFinderProvider) != null;
    final hintStyle =
        TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5, height: 1.35);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StickerPalette(
          enabled: !_findingFaces && !_pickingImage,
          accent: scheme.primary,
          border: scheme.outlineVariant,
          onPick: _addSticker,
          userImages: _stickerImages.images,
          onAddUserImage: _addUserImageSticker,
          onPickUserImage: (img) =>
              _addSticker(StickerKind.myImage, image: img),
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
                      onChanged: (v) => setState(() => _autoFace = v),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('얼굴에 맞추기',
                      style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        if (_findingFaces)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: scheme.primary)),
              const SizedBox(width: 8),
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
  Widget _zoomEditor(ColorScheme scheme, int cell) {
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
              child: _stickerCanvas(scheme, StripLayout.cells[cell]),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: _stickerTools(scheme, zoomButton: false),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: FilledButton(
            onPressed: () => setState(() => _zoomCell = null),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            child: const Text('다 붙였어요'),
          ),
        ),
      ],
    );
  }

  Widget _resultActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _startCapture,
            icon: const Icon(Icons.replay_rounded),
            label: const Text('다시 찍기'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: _saving ||
                    _recomposing ||
                    _captionDebounce != null ||
                    _stickersPending
                ? null
                : _save,
            icon: const Icon(Icons.download_rounded),
            label: const Text('저장'),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
        ),
      ],
    );
  }
}

/// 결과 화면의 배경지 썸네일. 실제 배경지를 사진 없이 작게 그린다.
class _FrameThumb extends StatelessWidget {
  const _FrameThumb({
    required this.frame,
    required this.selected,
    required this.width,
    required this.date,
    required this.fontFamily,
    required this.onTap,
  });

  final XmasFrame frame;
  final bool selected;
  final double width;
  final DateTime date;
  final String? fontFamily;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${frame.label} 배경지',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
          child: SizedBox(
            key: Key('photobooth-frame-${frame.name}'),
            width: width,
            height: width * 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: scheme.outlineVariant, width: 0.5),
              ),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter:
                      _StripPreviewPainter(frame, date, fontFamily),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 배경지 목록 끝의 "내 이미지". 고르기 전에는 고르기 버튼, 고른 뒤에는 그 이미지를 깐
/// 작은 스트립을 보여 준다. 고른 상태에서 누르면 다른 이미지로 바꾼다.
class _MyBackdropThumb extends StatelessWidget {
  const _MyBackdropThumb({
    required this.image,
    required this.selected,
    required this.width,
    required this.date,
    required this.fontFamily,
    required this.onTap,
  });

  final ui.Image? image;
  final bool selected;
  final double width;
  final DateTime date;
  final String? fontFamily;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
          child: SizedBox(
            key: const Key('photobooth-frame-my-image'),
            width: width,
            height: width * 3,
            child: img == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.55),
                          width: 1.2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_photo_alternate_rounded,
                                color: scheme.primary, size: 22),
                            const SizedBox(height: 4),
                            Text('내\n이미지',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: scheme.primary,
                                    fontSize: 11,
                                    height: 1.15,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _MyBackdropPainter(img, date, fontFamily),
                        ),
                      ),
                      if (selected)
                        Align(
                          alignment: Alignment.topRight,
                          child: Container(
                            margin: const EdgeInsets.all(2),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                                color: scheme.primary, shape: BoxShape.circle),
                            child: Icon(Icons.edit_rounded,
                                size: 11, color: scheme.onPrimary),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _MyBackdropPainter extends CustomPainter {
  _MyBackdropPainter(this.image, this.date, this.fontFamily);

  final ui.Image image;
  final DateTime date;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)));
    canvas.scale(size.width / StripLayout.width);
    paintStrip(canvas,
        frame: XmasFrame.values.first,
        date: date,
        fontFamily: fontFamily,
        backdrop: image);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MyBackdropPainter old) =>
      !identical(old.image, image) ||
      old.date != date ||
      old.fontFamily != fontFamily;
}

/// 배경지 썸네일. 같은 배경지는 한 번 그린 Picture를 다시 쓴다(크레용 결처럼
/// 경로 계산이 많은 장식을 썸네일 일곱 장이 매번 다시 계산하지 않게).
class _StripPreviewPainter extends CustomPainter {
  _StripPreviewPainter(this.frame, this.date, this.fontFamily);

  final XmasFrame frame;
  final DateTime date;
  final String? fontFamily;

  static final Map<XmasFrame, ui.Picture> _cache = {};
  static String? _cacheKey;

  /// 포토부스를 나가면 썸네일 Picture를 놓아준다.
  static void clearCache() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
    _cacheKey = null;
  }

  ui.Picture _picture() {
    final key = '${stripDateLabel(date)}|$fontFamily';
    if (key != _cacheKey) {
      clearCache();
      _cacheKey = key;
    }
    return _cache.putIfAbsent(frame, () {
      final recorder = ui.PictureRecorder();
      // 썸네일은 배경지 견본이라 문구는 기본 문구로 고정한다.
      paintStrip(Canvas(recorder),
          frame: frame, date: date, fontFamily: fontFamily);
      return recorder.endRecording();
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)));
    canvas.scale(size.width / StripLayout.width);
    canvas.drawPicture(_picture());
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StripPreviewPainter old) =>
      old.frame != frame || old.date != date || old.fontFamily != fontFamily;
}
