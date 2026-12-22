import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult, visibleForTesting;

import '../state/game_models.dart';
import 'encounter_counter.dart';
import 'student_avatar.dart';
import 'top_down_grid.dart';
import 'village_game.dart' show directionFromKeys, movementKeys;
import 'world_sprite.dart';

/// 시설 안 작전 구역(위에서 본 12×12칸 벙커). 걸음마다 [EncounterCounter]를 돌려
/// 인카운터가 나면 그 자리에서 멈추고 [onEncounter]를 부른다. 이동은 [resume]까지 멈춘다.
///
/// 게임 하나는 GameWidget 하나의 수명 동안만 쓴다. 위젯이 dispose되면
/// [onDispose]가 그림 캐시를 모두 놓는다.
class DungeonGame extends FlameGame<TapWorld> with KeyboardEvents {
  DungeonGame(
    this.dungeonId, {
    this.onEncounter,
    this.look = StudentLook.boy,
    Random? rng,
  })  : _counter = EncounterCounter(rng ?? Random()),
        super(world: TapWorld());

  final String dungeonId;
  final StudentLook look;
  void Function()? onEncounter;

  /// 입구(아래 문턱 가운데 깔개)로 나가려 한다. 나갈지는 화면이 묻는다.
  void Function()? onExitRequest;

  static const grid = TopDownGrid();
  static const roomSize = 12;
  static const startTile = (6, 11);

  /// 입구 깔개가 깔린 맨 아랫줄 칸(열). 여기서 아래로 가면 나가기를 요청한다.
  static const exitCols = {5, 6};

  /// 방 안의 기둥(걸을 수 없음).
  static const pillars = {(3, 3), (8, 3), (3, 8), (8, 8)};

  /// 구역별 표지색(통로 화살표·깃발·지도). 기지 시설 표찰 색과 같다.
  static const accents = {
    'k8s': Color(0xFFC0583F),
    'jvm': Color(0xFFC98A3A),
    'db': Color(0xFF5C7FA8),
    'net': Color(0xFF3F9A8C),
    'build': Color(0xFFD2A93A),
    'ops': Color(0xFF8A6BB0),
    'ai': Color(0xFF4FA3B8),
    'shell': Color(0xFF5E9A5A),
  };

  /// 뒷벽 높이(바닥 위쪽, 월드 px).
  static const wallHeight = 96.0;

  /// 방 그림 전체(뒷벽·옆벽·문 앞 깔개 포함)의 월드 영역. 카메라가 이 밖을 덜 보이게 멈춘다.
  static final roomExtent = Rect.fromLTRB(
      -_RoomPainter.sideW - 8,
      -wallHeight - _RoomPainter.capH - 8,
      roomSize * grid.tile + _RoomPainter.sideW + 8,
      roomSize * grid.tile + 40);

  static bool isWalkable(int col, int row) =>
      col >= 0 &&
      row >= 0 &&
      col < roomSize &&
      row < roomSize &&
      !pillars.contains((col, row));

  final EncounterCounter _counter;
  late final StudentAvatar avatar;
  late final _DungeonRoom _room;
  final _pillars = <(int, int), _Pillar>{};

  bool _paused = false;
  bool _boss = false;
  (int, int)? _heldDir;

  /// 깔개를 눌러 입구로 걷는 중. 입구 칸에 닿으면 나가기를 요청한다.
  bool _exitAfterWalk = false;

  bool _onExitTile((int, int) t) =>
      t.$2 == roomSize - 1 && exitCols.contains(t.$1);

  /// 지금 눌려 있는 키. 테스트에서만 바꾼다([VillageGame.pressedKeys]와 같다).
  @visibleForTesting
  Set<LogicalKeyboardKey> Function() pressedKeys =
      () => HardwareKeyboard.instance.logicalKeysPressed;

  bool get isPaused => _paused;
  bool get bossPhase => _boss;

  /// 기둥 하나의 그리기 순서. 주인공 [StudentAvatar.priority]와 비교한다.
  @visibleForTesting
  int pillarDepth((int, int) tile) => _pillars[tile]!.priority;

  /// 배틀 중: 요원이 그 자리에 멈추고 입력을 받지 않는다.
  void pause() {
    _paused = true;
    _heldDir = null;
    _exitAfterWalk = false;
    if (isLoaded) {
      avatar
        ..stop()
        ..frozen = true;
    }
  }

  void resume() {
    _paused = false;
    if (isLoaded) avatar.frozen = false;
  }

  /// 보스 단계면 방을 어둡게 하고 안쪽 방폭문에 붉은 경광등을 켠다.
  void setBossPhase(bool boss) {
    if (_boss == boss) return;
    _boss = boss;
    if (!isLoaded) return;
    _room.bake(boss: boss);
    for (final p in _pillars.values) {
      p.setBoss(boss);
    }
  }

  Color get _accent => accents[dungeonId] ?? const Color(0xFFC98A3A);

  @override
  Color backgroundColor() => _RoomPainter.outsideOf(_accent);

  @override
  Future<void> onLoad() async {
    world.onTap = _onTapWorld;
    world.add(_room = _DungeonRoom(_accent)..bake(boss: _boss));
    for (final (c, r) in pillars) {
      final p = _Pillar(c, r, _accent)..setBoss(_boss);
      _pillars[(c, r)] = p;
      world.add(p);
    }
    avatar = StudentAvatar(
      grid: grid,
      tile: startTile,
      look: look,
      onTileReached: _onTileReached,
    )..frozen = _paused;
    world.add(avatar);
    camera.viewfinder.anchor = Anchor.center;
    _followAvatar();
  }

  final _cameraTarget = Vector2.zero();

  /// 카메라를 주인공에 맞추되 [roomExtent] 밖이 보이지 않게 가장자리에서 멈춘다.
  /// 보이는 폭이 방보다 넓으면 그 축은 방 가운데에 둔다.
  void _followAvatar() {
    if (!isLoaded) return;
    final zoom = camera.viewfinder.zoom;
    final view = camera.viewport.virtualSize;
    final e = roomExtent;
    double clampAxis(double v, double half, double lo, double hi) =>
        half * 2 >= hi - lo ? (lo + hi) / 2 : v.clamp(lo + half, hi - half);
    camera.viewfinder.position = _cameraTarget
      ..setValues(
        clampAxis(avatar.position.x, view.x / (2 * zoom), e.left, e.right),
        clampAxis(avatar.position.y, view.y / (2 * zoom), e.top, e.bottom),
      );
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    // 마을과 같은 확대: 짧은 변에 7칸, 한 칸은 화면에서 48~76px.
    final tile = (min(size.x, size.y) / 7).clamp(48.0, 76.0);
    camera.viewfinder.zoom = tile / grid.tile;
    _followAvatar();
  }

  @override
  void onDispose() {
    _heldDir = null;
    dispose();
    // 컴포넌트 제거가 대기열에 남아 onRemove가 아직 안 불렸을 수 있어 직접 놓는다.
    if (isLoaded) {
      _room.release();
      avatar.releaseAssets();
    }
    super.onDispose();
  }

  @override
  void onDetach() {
    _heldDir = null;
    super.onDetach();
  }

  @override
  void update(double dt) {
    if (_heldDir != null && directionFromKeys(pressedKeys()) != _heldDir) {
      _heldDir = null;
    }
    final dir = _heldDir;
    if (!_paused && dir != null && !avatar.isMoving) {
      final (c, r) = avatar.tile;
      final next = (c + dir.$1, r + dir.$2);
      if (isWalkable(next.$1, next.$2)) {
        // 키로 방향을 틀면 깔개로 가던 길은 취소한다.
        _exitAfterWalk = false;
        avatar.moveAlong([next]);
      } else if (dir == (0, 1) && _onExitTile(avatar.tile)) {
        // 한 번 누를 때 한 번만 묻는다.
        _heldDir = null;
        onExitRequest?.call();
      }
    }
    super.update(dt);
    _followAvatar();
  }

  @override
  KeyEventResult onKeyEvent(
      KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    _heldDir = _paused ? null : directionFromKeys(keysPressed);
    return _heldDir != null || movementKeys.contains(event.logicalKey)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  void _onTapWorld(Vector2 worldPos) {
    if (_paused) return;
    final goal = grid.toTile(worldPos);
    _exitAfterWalk = false;
    if (goal.$2 >= roomSize && exitCols.contains(goal.$1)) {
      // 입구 깔개: 가까운 입구 칸까지 걸어간 뒤 나가기를 요청한다.
      final door = (goal.$1, roomSize - 1);
      if (avatar.tile == door || _onExitTile(avatar.tile)) {
        onExitRequest?.call();
        return;
      }
      final path = grid.findPath(avatar.tile, door, isWalkable);
      if (path.isNotEmpty) {
        _exitAfterWalk = true;
        avatar.moveAlong(path);
      }
      return;
    }
    final path = grid.findPath(avatar.tile, goal, isWalkable);
    if (path.isNotEmpty) avatar.moveAlong(path);
  }

  void _onTileReached(int col, int row) {
    if (_exitAfterWalk && !_paused && _onExitTile((col, row))) {
      _exitAfterWalk = false;
      avatar.stop();
      onExitRequest?.call();
      return;
    }
    if (_paused || !_counter.step()) return;
    pause();
    onEncounter?.call();
  }
}

/// 보스 단계면 [c]를 어둡게 한다.
Color _dim(Color c, bool boss) {
  if (!boss) return c;
  const k = 0.58;
  return Color.from(alpha: c.a, red: c.r * k, green: c.g * k, blue: c.b * k);
}

/// 바닥·벽·통로·지도·깃발을 Picture로 굽는다. 보스 단계 전환 때만 다시 굽는다.
class _DungeonRoom extends Component {
  _DungeonRoom(this.accent) : super(priority: -0x7ffffff);

  final Color accent;
  Picture? _picture;

  void bake({required bool boss}) {
    final recorder = PictureRecorder();
    _RoomPainter(Canvas(recorder), accent, boss).paint();
    _picture?.dispose();
    _picture = recorder.endRecording();
  }

  @override
  void render(Canvas canvas) {
    final p = _picture;
    if (p != null) canvas.drawPicture(p);
  }

  void release() {
    _picture?.dispose();
    _picture = null;
  }

  @override
  void onRemove() {
    release();
    super.onRemove();
  }
}

const _amber = Color(0xFFE3A72F);
const _charcoal = Color(0xFF2A2D26);

/// [rect] 안을 노랑·차콜 사선 띠로 칠한다.
void _hazard(Canvas canvas, Rect rect, bool boss, {double stripe = 10}) {
  canvas.save();
  canvas.clipRect(rect);
  canvas.drawRect(rect, Paint()..color = _dim(_amber, boss));
  final dark = Paint()..color = _dim(_charcoal, boss);
  final h = rect.height;
  for (var x = rect.left - h; x < rect.right + h; x += stripe * 2) {
    canvas.drawPath(
        Path()
          ..moveTo(x, rect.bottom)
          ..lineTo(x + h, rect.top)
          ..lineTo(x + h + stripe, rect.top)
          ..lineTo(x + stripe, rect.bottom)
          ..close(),
        dark);
  }
  canvas.restore();
}

class _RoomPainter {
  _RoomPainter(this.canvas, this.accent, this.boss);

  final Canvas canvas;
  final Color accent;
  final bool boss;

  static const s = 48.0;
  static const n = DungeonGame.roomSize;
  static const w = n * s;
  static const wallH = DungeonGame.wallHeight;

  /// 옆벽 두께, 뒷벽 윗단 높이, 아래 문턱 두께.
  static const sideW = 16.0;
  static const capH = 14.0;
  static const rimH = 16.0;

  /// 방 바깥(어두운 갱도) 색.
  static Color outsideOf(Color accent) =>
      Color.lerp(const Color(0xFF23261F), accent, 0.08)!;

  Color _mix(int base, double t) =>
      _dim(Color.lerp(Color(base), accent, t)!, boss);

  Paint _fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = true;

  void paint() {
    // 카메라가 방 끝에 닿아도 빈 곳이 없게 바깥을 넓게 칠한다.
    canvas.drawRect(
        const Rect.fromLTRB(-20 * s, -20 * s, w + 20 * s, w + 20 * s),
        _fill(_dim(outsideOf(accent), boss)));
    _shell();
    _floor();
    _walkway();
    _backWall();
    _innerShadows();
    _entryPlate();
    if (boss) _bossGlow();
  }

  /// 방 전체 그림자와 옆·아래 콘크리트 벽.
  void _shell() {
    final shell = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-sideW, -wallH - capH, w + sideW, w + rimH),
        const Radius.circular(8));
    canvas.drawRRect(
        shell.shift(const Offset(0, 10)),
        Paint()
          ..color = const Color(0x59000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.drawRRect(
        shell,
        Paint()
          ..shader = Gradient.linear(
              const Offset(0, -wallH), const Offset(0, w + rimH), [
            _mix(0xFF8F8A77, 0.05),
            _mix(0xFF6E6A5B, 0.06),
          ]));
    canvas.drawRRect(
        shell.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _dim(const Color(0x59FFFFFF), boss));
  }

  /// 강철 바닥판. 칸마다 판 하나, 네 모서리에 리벳.
  void _floor() {
    canvas.drawRect(
        const Rect.fromLTWH(0, 0, w, w), _fill(_mix(0xFF4D5045, 0.04)));
    final a = Path();
    final b = Path();
    final rivets = Path();
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final rect = Rect.fromLTWH(c * s + 1.5, r * s + 1.5, s - 3, s - 3);
        ((c * 7 + r * 3) % 5 == 0 ? b : a)
            .addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)));
        for (final o in [
          rect.topLeft + const Offset(4, 4),
          rect.topRight + const Offset(-4, 4),
          rect.bottomLeft + const Offset(4, -4),
          rect.bottomRight + const Offset(-4, -4),
        ]) {
          rivets.addOval(Rect.fromCircle(center: o, radius: 1.3));
        }
      }
    }
    canvas.drawPath(a, _fill(_mix(0xFF8C8A7A, 0.06)));
    canvas.drawPath(b, _fill(_mix(0xFF838171, 0.08)));
    canvas.drawPath(rivets, _fill(_dim(const Color(0x8C5A5A4C), boss)));
  }

  /// 입구에서 안쪽 방폭문까지 가운데 두 칸(5~6열)을 따라 깔린 통로.
  void _walkway() {
    const rect = Rect.fromLTRB(5 * s + 4, 6, 7 * s - 4, w - 2);
    canvas.drawRect(
        rect.shift(const Offset(0, 3)), _fill(const Color(0x33000000)));
    canvas.drawRect(rect, _fill(_mix(0xFF45493D, 0.05)));
    // 철망 무늬.
    final mesh = Path();
    for (var y = rect.top + 6; y < rect.bottom; y += 8) {
      mesh.addRect(Rect.fromLTWH(rect.left + 10, y, rect.width - 20, 1.2));
    }
    canvas.drawPath(mesh, _fill(_dim(const Color(0x40000000), boss)));
    // 양옆 노랑·차콜 띠.
    _hazard(canvas, Rect.fromLTWH(rect.left, rect.top, 6, rect.height), boss,
        stripe: 7);
    _hazard(
        canvas, Rect.fromLTWH(rect.right - 6, rect.top, 6, rect.height), boss,
        stripe: 7);
    // 두 칸마다 안쪽을 가리키는 구역색 갈매기 무늬.
    final chevron = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.miter
      ..color = _dim(Color.lerp(accent, const Color(0xFFFFFFFF), 0.15)!, boss);
    final cx = rect.center.dx;
    for (var r = 1; r < n; r += 2) {
      final cy = r * s + s / 2;
      canvas.drawPath(
          Path()
            ..moveTo(cx - 16, cy + 6)
            ..lineTo(cx, cy - 8)
            ..lineTo(cx + 16, cy + 6),
          chevron);
    }
  }

  /// 위쪽 벽: 올리브색 칠한 콘크리트, 아랫단 모래주머니, 윗단, 작전 지도 둘·깃발 둘·등 둘·가운데 방폭문.
  void _backWall() {
    const face = Rect.fromLTWH(0, -wallH, w, wallH);
    canvas.drawRect(
        face,
        Paint()
          ..shader = Gradient.linear(face.topCenter, face.bottomCenter, [
            _mix(0xFF5E6B34, 0.06),
            _mix(0xFF4B5320, 0.08),
          ]));
    // 페인트 이음선.
    final seams = Path();
    for (var x = s * 2; x < w; x += s * 2) {
      seams.addRect(Rect.fromLTWH(x - 0.6, -wallH, 1.2, wallH - 24));
    }
    canvas.drawPath(seams, _fill(_dim(const Color(0x33000000), boss)));
    // 아랫단 모래주머니 두 줄.
    final bag = _fill(_dim(const Color(0xFFC3B091), boss));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _dim(const Color(0xFF8F7D5C), boss);
    for (var row = 0; row < 2; row++) {
      final y = -12.0 - row * 10;
      final off = row.isOdd ? 12.0 : 0.0;
      for (var x = -off; x < w; x += 24) {
        final rr = RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 1, y, 23, 11), const Radius.circular(5));
        canvas.drawRRect(rr, bag);
        canvas.drawRRect(rr, edge);
      }
    }
    // 윗단(콘크리트 보).
    canvas.drawRect(
        const Rect.fromLTWH(-sideW, -wallH - capH, w + 2 * sideW, capH + 2),
        _fill(_mix(0xFFA29D89, 0.04)));
    canvas.drawRect(
        const Rect.fromLTWH(0, -wallH, w, 4), _fill(const Color(0x33000000)));

    _mapBoard(1.5 * s);
    _mapBoard(10.5 * s);
    _pennant(3.6 * s);
    _pennant(8.4 * s);
    _caged(0.35 * s);
    _caged(11.65 * s);
    _blastDoor(6 * s);
  }

  /// 벽에 건 작전 지도(격자와 붉은 진격선).
  void _mapBoard(double cx) {
    final frame =
        Rect.fromCenter(center: Offset(cx, -60), width: 62, height: 44);
    canvas.drawRect(
        frame.shift(const Offset(0, 3)), _fill(const Color(0x40000000)));
    canvas.drawRect(frame, _fill(_dim(const Color(0xFF3B4035), boss)));
    final board = frame.deflate(4);
    canvas.drawRect(board, _fill(_dim(const Color(0xFFD9CCA8), boss)));
    final grid = Paint()
      ..strokeWidth = 0.8
      ..color = _dim(const Color(0x664B5320), boss);
    for (var x = board.left + 9; x < board.right; x += 9) {
      canvas.drawLine(Offset(x, board.top), Offset(x, board.bottom), grid);
    }
    for (var y = board.top + 9; y < board.bottom; y += 9) {
      canvas.drawLine(Offset(board.left, y), Offset(board.right, y), grid);
    }
    canvas.drawPath(
        Path()
          ..moveTo(board.left + 6, board.bottom - 6)
          ..lineTo(board.left + 20, board.center.dy + 2)
          ..lineTo(board.right - 18, board.center.dy + 4)
          ..lineTo(board.right - 8, board.top + 7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _dim(const Color(0xFFC0462F), boss));
    canvas.drawCircle(
        Offset(board.right - 8, board.top + 7), 3, _fill(_dim(accent, boss)));
  }

  void _pennant(double cx) {
    const top = -84.0;
    const bw = 30.0;
    const bh = 50.0;
    canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, top), width: bw + 10, height: 4),
        _fill(_dim(const Color(0xFF3B4035), boss)));
    final body = Path()
      ..moveTo(cx - bw / 2, top + 2)
      ..lineTo(cx + bw / 2, top + 2)
      ..lineTo(cx + bw / 2, top + bh - 8)
      ..lineTo(cx, top + bh)
      ..lineTo(cx - bw / 2, top + bh - 8)
      ..close();
    canvas.drawPath(
        body.shift(const Offset(2, 3)), _fill(const Color(0x33000000)));
    canvas.drawPath(body, _fill(_mix(0xFF3A4119, 0.12)));
    final stripe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = _dim(accent, boss);
    for (final dy in [14.0, 24.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(cx - 9, top + dy + 7)
            ..lineTo(cx, top + dy)
            ..lineTo(cx + 9, top + dy + 7),
          stripe);
    }
  }

  /// 철망을 씌운 벽등.
  void _caged(double cx) {
    const cy = -60.0;
    canvas.drawCircle(Offset(cx, cy), 16, _fill(const Color(0x26FFC861)));
    canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: 10, height: 13),
        _fill(_dim(const Color(0xFFFFD98A), boss)));
    final cage = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _dim(_charcoal, boss);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: 12, height: 15), cage);
    canvas.drawLine(Offset(cx, cy - 7.5), Offset(cx, cy + 7.5), cage);
    canvas.drawLine(Offset(cx - 6, cy), Offset(cx + 6, cy), cage);
    canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, cy + 9), width: 10, height: 4),
        _fill(_dim(const Color(0xFF3B4035), boss)));
  }

  /// 통로가 닿는 안쪽 방폭문(보스가 나오는 곳).
  void _blastDoor(double cx) {
    const dw = 80.0;
    const top = -80.0;
    final frame = Rect.fromLTRB(cx - dw / 2, top, cx + dw / 2, 0);
    _hazard(canvas, frame, boss, stripe: 9);
    final inner = frame.deflate(7);
    final opening = Rect.fromLTRB(inner.left, inner.top, inner.right, 0);
    canvas.drawRect(
        opening,
        Paint()
          ..shader = Gradient.linear(opening.topCenter, opening.bottomCenter, [
            _dim(Color.lerp(outsideOf(accent), accent, 0.18)!, boss),
            _dim(Color.lerp(outsideOf(accent), const Color(0xFFFFFFFF), 0.12)!,
                boss),
          ]));
    // 반쯤 열린 문짝 두 개.
    final leaf = _fill(_dim(const Color(0xFF5A5E50), boss));
    canvas.drawRect(
        Rect.fromLTWH(opening.left, opening.top, 12, opening.height), leaf);
    canvas.drawRect(
        Rect.fromLTWH(opening.right - 12, opening.top, 12, opening.height),
        leaf);
    // 문 위 경광등. 보스 단계에는 어둡게 하지 않고 켠다.
    canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, top - 4), width: 14, height: 7),
        _fill(boss ? const Color(0xFFFF5A3C) : const Color(0xFF7A3A2A)));
  }

  /// 벽이 바닥에 드리우는 그림자.
  void _innerShadows() {
    const top = Rect.fromLTWH(0, 0, w, 28);
    canvas.drawRect(
        top,
        Paint()
          ..shader = Gradient.linear(top.topCenter, top.bottomCenter,
              const [Color(0x40000000), Color(0x00000000)]));
    for (final (x0, x1) in [(0.0, 12.0), (w, w - 12)]) {
      final r = Rect.fromLTRB(min(x0, x1), 0, max(x0, x1), w);
      canvas.drawRect(
          r,
          Paint()
            ..shader = Gradient.linear(Offset(x0, 0), Offset(x1, 0),
                const [Color(0x2E000000), Color(0x00000000)]));
    }
  }

  /// 아래 문턱 가운데(출입구) 철판.
  void _entryPlate() {
    const rect = Rect.fromLTRB(5 * s + 2, w - 6, 7 * s - 2, w + rimH + 10);
    canvas.drawRect(
        rect.shift(const Offset(0, 3)), _fill(const Color(0x40000000)));
    canvas.drawRect(rect, _fill(_mix(0xFF5A5E50, 0.05)));
    _hazard(canvas, Rect.fromLTWH(rect.left, rect.top + 4, rect.width, 6), boss,
        stripe: 7);
    final grip = Path();
    for (var i = 0; i < 3; i++) {
      grip.addRect(Rect.fromLTWH(
          rect.left + 10, rect.top + 15 + i * 5, rect.width - 20, 2));
    }
    canvas.drawPath(grip, _fill(_dim(const Color(0x59000000), boss)));
  }

  void _bossGlow() {
    const c = Offset(6 * s, -24);
    final p = Paint();
    for (var i = 0; i < 4; i++) {
      p.color = const Color(0xFFFF4A2E).withValues(alpha: 0.09);
      canvas.drawOval(
          Rect.fromCenter(
              center: c, width: 110.0 + i * 50, height: 70.0 + i * 30),
          p);
    }
  }
}

/// 방 안 콘크리트 기둥(받침·몸통·머리, 노랑·차콜 경고 띠). 아래 변 y로 정렬해 뒤에 선 요원을 가린다.
class _Pillar extends PositionComponent
    with HasGameReference<FlameGame>, OffscreenCulling {
  _Pillar(int col, int row, this.accent)
      : super(
          position: Vector2((col + 0.5) * DungeonGame.grid.tile,
              (row + 1) * DungeonGame.grid.tile - 6),
          size: Vector2(40, 100),
          anchor: const Anchor(0.5, 0.98),
          priority: TopDownGrid.depth((row + 1) * DungeonGame.grid.tile - 6),
        );

  final Color accent;

  @override
  bool get cullsStatically => true;

  static const _plinth = Rect.fromLTWH(0, 84, 40, 14);
  static const _shaft = Rect.fromLTWH(6, 14, 28, 74);
  static const _head = Rect.fromLTWH(1, 3, 38, 14);
  static const _band = Rect.fromLTWH(6, 66, 28, 10);

  static final _shadow = Paint()..color = const Color(0x40000000);
  final _plinthPaint = Paint();
  final _shaftPaint = Paint();
  final _headPaint = Paint();
  final _markPaint = Paint();
  bool _boss = false;

  void setBoss(bool boss) {
    _boss = boss;
    final light = _dim(const Color(0xFFB8B29C), boss);
    final shade = _dim(const Color(0xFF8F8A77), boss);
    _plinthPaint.shader = Gradient.linear(
        _plinth.topCenter, _plinth.bottomCenter, [light, shade]);
    _shaftPaint.shader = Gradient.linear(_shaft.centerLeft, _shaft.centerRight,
        [light, Color.lerp(light, shade, 0.35)!, shade], [0, 0.45, 1]);
    _headPaint.shader =
        Gradient.linear(_head.topCenter, _head.bottomCenter, [light, shade]);
    _markPaint.color = _dim(accent, boss);
  }

  @override
  void render(Canvas canvas) {
    canvas.drawOval(
        Rect.fromCenter(center: const Offset(22, 97), width: 50, height: 16),
        _shadow);
    canvas.drawRect(_shaft, _shaftPaint);
    _hazard(canvas, _band, _boss, stripe: 6);
    canvas.drawRect(
        Rect.fromLTWH(_shaft.left, 22, _shaft.width, 4), _markPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(_plinth, const Radius.circular(3)),
        _plinthPaint);
    canvas.drawRRect(
        RRect.fromRectAndRadius(_head, const Radius.circular(3)), _headPaint);
  }
}
