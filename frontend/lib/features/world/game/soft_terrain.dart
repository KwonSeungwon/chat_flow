import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import 'top_down_grid.dart';
import 'village_map.dart';

/// 기지 바닥(마른 풀밭·흙길·연병장·흙탕 웅덩이·자갈)을 한 번 [Picture]로 구워 매 프레임 재생만 한다.
/// 그림은 시안 v3(32px 칸)를 [TopDownGrid.tile] 크기로 늘려 그린다.
class VillageTerrain extends Component {
  VillageTerrain(this.grid) : super(priority: -0x7ffffff);

  final TopDownGrid grid;
  Picture? _picture;

  /// 연병장(콘크리트) 칸 범위. 게양대가 가운데 있다.
  static bool isPlaza(int c, int r) => c >= 8 && c <= 13 && r >= 9 && r <= 13;

  @override
  Future<void> onLoad() async {
    final recorder = PictureRecorder();
    _SoftTerrainPainter(Canvas(recorder), grid.tile).paint();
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

/// 0..1 결정적 해시. 같은 입력이면 웹·네이티브 모두 같은 값이다.
double _hash(int i) => ((i * 2654435761) % 4294967296 % 1000) / 1000;

class _SoftTerrainPainter {
  _SoftTerrainPainter(this.canvas, this.s) : u = s / 32;

  final Canvas canvas;

  /// 한 칸의 월드 크기.
  final double s;

  /// 시안 1단위(32px 칸 기준)의 월드 크기.
  final double u;

  static const n = VillageMap.size;

  static bool _road(int c, int r) => switch (VillageMap.tileAt(c, r)) {
        'P' || 'D' || 'S' || 'F' => true,
        _ => false,
      };

  static bool _water(int c, int r) => VillageMap.tileAt(c, r) == 'W';

  void paint() {
    _grass();
    _blob(_road, rim: const Color(0xFFA89670), fill: const Color(0xFFD2C29A));
    _pathSpeckles();
    _plaza();
    _blob(_water, rim: const Color(0xFF66734F), fill: const Color(0xFF7E978A));
    _waterRipples();
    _pebbles();
  }

  void _grass() {
    // 맵 둘레 두 칸까지 잔디를 깐다(카메라가 경계에 닿아도 빈 곳이 없게).
    final area = Rect.fromLTWH(-2 * s, -2 * s, (n + 4) * s, (n + 4) * s);
    canvas.drawRect(
      area,
      Paint()
        ..shader = Gradient.linear(Offset(0, area.top), Offset(0, area.bottom),
            const [Color(0xFFA3AD72), Color(0xFF959F63)]),
    );
    final light = Paint()..color = const Color(0x24FFF6D8);
    final dark = Paint()..color = const Color(0x2E3A4119);
    const count = (n + 4) * (n + 4) * 5 ~/ 2;
    for (var i = 0; i < count; i++) {
      final x = area.left + _hash(i) * area.width;
      final y = area.top + _hash(i * 7 + 3) * area.height;
      final rx = (3 + _hash(i * 5) * 4) * u;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: 3.2 * u),
        _hash(i * 3) > 0.5 ? light : dark,
      );
    }
  }

  /// [inside] 칸을 이어 붙인 둥근 덩어리 하나(길·연못). 바깥 모서리만 둥글리고
  /// 안쪽으로 꺾인 곳은 살짝 메워서 타일 이음매가 보이지 않게 한다.
  void _blob(bool Function(int c, int r) inside,
      {required Color rim, required Color fill}) {
    final radius = 9 * u;
    final shape = Path();
    for (var r = -1; r <= n; r++) {
      for (var c = -1; c <= n; c++) {
        if (inside(c, r)) {
          Radius corner(int dc, int dr) =>
              !inside(c + dc, r) && !inside(c, r + dr)
                  ? Radius.circular(radius)
                  : Radius.zero;
          shape.addRRect(RRect.fromRectAndCorners(
            Rect.fromLTWH(c * s, r * s, s, s),
            topLeft: corner(-1, -1),
            topRight: corner(1, -1),
            bottomLeft: corner(-1, 1),
            bottomRight: corner(1, 1),
          ));
        } else {
          for (final (dc, dr) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
            if (inside(c + dc, r) && inside(c, r + dr)) {
              _addFillet(shape, c, r, dc, dr, radius);
            }
          }
        }
      }
    }
    // 아래로 살짝 내린 테두리 + 둘레 선. 안쪽 선은 위에 칠하는 면이 덮는다.
    final rimPaint = Paint()..color = rim;
    canvas.drawPath(shape.shift(Offset(0, 2.5 * u)), rimPaint);
    canvas.drawPath(
        shape,
        Paint()
          ..color = rim
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * u);
    canvas.drawPath(shape, Paint()..color = fill);
  }

  /// 길이 아닌 칸 (c,r)의 (dc,dr) 쪽 모서리에 오목한 메움 조각을 넣는다.
  void _addFillet(Path path, int c, int r, int dc, int dr, double radius) {
    final px = (c + (dc > 0 ? 1 : 0)) * s;
    final py = (r + (dr > 0 ? 1 : 0)) * s;
    final p = Offset(px, py);
    final a = Offset(px - dc * radius, py); // 모서리에서 칸 안쪽 가로
    final b = Offset(px, py - dr * radius); // 모서리에서 칸 안쪽 세로
    const k = 0.5523; // 4분원을 3차 곡선으로 근사하는 계수
    path
      ..moveTo(p.dx, p.dy)
      ..lineTo(a.dx, a.dy)
      ..cubicTo(a.dx + (p.dx - a.dx) * k, a.dy, b.dx, b.dy + (p.dy - b.dy) * k,
          b.dx, b.dy)
      ..close();
  }

  void _pathSpeckles() {
    final dot = Paint()..color = const Color(0x598A7650);
    var i = 0;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!_road(c, r) || VillageTerrain.isPlaza(c, r)) continue;
        for (var k = 0; k < 3; k++, i++) {
          canvas.drawCircle(
              Offset(c * s + _hash(i) * s, r * s + _hash(i * 9) * s),
              0.9 * u,
              dot);
        }
      }
    }
  }

  /// 콘크리트 판을 칸마다 깔고 흰 경계선과 노란 모서리 표시를 칠한다(작전 지도 격자).
  void _plaza() {
    const c0 = 8, r0 = 9, cols = 6, rows = 5;
    final inset = 4 * u;
    final base = Rect.fromLTWH(c0 * s + inset, r0 * s + inset,
        cols * s - 2 * inset, rows * s - 2 * inset);
    canvas.drawRRect(RRect.fromRectAndRadius(base, Radius.circular(4 * u)),
        Paint()..color = const Color(0xFF8F8A77));
    final a = Paint()..color = const Color(0xFFB8B29C);
    final b = Paint()..color = const Color(0xFFB1AB94);
    final gap = 1.2 * u;
    final slab = s / 2;
    for (var y = 0; y * slab < base.height - 1; y++) {
      for (var x = 0; x * slab < base.width - 1; x++) {
        final rect = Rect.fromLTRB(
          base.left + x * slab + gap / 2,
          base.top + y * slab + gap / 2,
          math.min(base.left + (x + 1) * slab - gap / 2, base.right - gap),
          math.min(base.top + (y + 1) * slab - gap / 2, base.bottom - gap),
        );
        if (rect.width < 2 || rect.height < 2) continue;
        canvas.drawRect(rect, (x * 3 + y * 5) % 7 == 0 ? b : a);
      }
    }
    // 흰 경계선과 네 모서리 노란 꺾쇠.
    final line = base.deflate(6 * u);
    canvas.drawRect(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * u
          ..color = const Color(0xB3FFFFFF));
    final amber = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * u
      ..strokeCap = StrokeCap.square
      ..color = const Color(0xFFE3A72F);
    final k = 10 * u;
    for (final (sx, sy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
      final x = sx == 0 ? line.left : line.right;
      final y = sy == 0 ? line.top : line.bottom;
      final dx = sx == 0 ? k : -k, dy = sy == 0 ? k : -k;
      canvas.drawPath(
          Path()
            ..moveTo(x + dx, y)
            ..lineTo(x, y)
            ..lineTo(x, y + dy),
          amber);
    }
  }

  void _waterRipples() {
    final line = Paint()
      ..color = const Color(0x8CFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * u
      ..strokeCap = StrokeCap.round;
    var i = 0;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!_water(c, r)) continue;
        for (var k = 0; k < 2; k++, i++) {
          final x = c * s + (6 + _hash(i * 13) * 12) * u;
          final y = r * s + (8 + k * 12 + _hash(i * 17) * 4) * u;
          canvas.drawPath(
            Path()
              ..moveTo(x, y)
              ..quadraticBezierTo(x + 4 * u, y + 2.5 * u, x + 8 * u, y)
              ..quadraticBezierTo(x + 12 * u, y - 2.5 * u, x + 16 * u, y),
            line,
          );
        }
      }
    }
  }

  /// 풀밭에 흩어진 자갈과 마른 풀포기.
  void _pebbles() {
    final stone = Paint()..color = const Color(0xFF8C8676);
    final stoneHi = Paint()..color = const Color(0x66FFFFFF);
    final tuft = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 * u
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF6B7A3A);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final i = r * n + c;
        if (VillageMap.tileAt(c, r) != 'G' || _hash(i) <= 0.7) continue;
        for (var k = 0; k < 2; k++) {
          final x = c * s + (6 + _hash(i + k) * 20) * u;
          final y = r * s + (6 + _hash(i * 5 + k) * 20) * u;
          if (_hash(i * 3 + k) > 0.5) {
            final w = (3 + _hash(i * 11 + k) * 3) * u;
            canvas.drawOval(
                Rect.fromCenter(
                    center: Offset(x, y), width: w * 1.5, height: w),
                stone);
            canvas.drawOval(
                Rect.fromCenter(
                    center: Offset(x - w * 0.2, y - w * 0.2),
                    width: w * 0.6,
                    height: w * 0.3),
                stoneHi);
          } else {
            for (final dx in const [-3.0, 0.0, 3.0]) {
              canvas.drawLine(Offset(x + dx * u * 0.6, y),
                  Offset(x + dx * u, y - 5 * u), tuft);
            }
          }
        }
      }
    }
  }
}
