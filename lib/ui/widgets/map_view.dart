import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/router.dart';
import '../../models/hospital_map.dart';
import '../../positioning/positioning_engine.dart';
import '../theme.dart';

/// Bản đồ một tầng: phòng, hành lang, lộ trình, vị trí người dùng.
/// Hỗ trợ kéo/thu phóng và tự bám theo người dùng khi đang dẫn đường.
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    required this.map,
    required this.floor,
    this.position,
    this.route,
    this.progress = 0,
    this.destination,
    this.follow = false,
    this.onTapRoom,
    this.onTapPoint,
    this.markers = const [],
    this.padding = EdgeInsets.zero,
  });

  final HospitalMap map;
  final int floor;
  final UserPosition? position;
  final RouteResult? route;
  final double progress;
  final Room? destination;
  final bool follow;
  final ValueChanged<Room>? onTapRoom;
  final void Function(Offset mapPoint)? onTapPoint;
  final List<(int, Offset)> markers; // điểm khảo sát Wi‑Fi
  final EdgeInsets padding; // vùng bị che bởi thanh trên/dưới

  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> with TickerProviderStateMixin {
  static const ppm = 14.0; // điểm ảnh trên mỗi mét (ở tỉ lệ 1)
  final _tc = TransformationController();
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  AnimationController? _cam;
  Size _viewport = Size.zero;
  bool _fitted = false;
  DateTime _userTouch = DateTime.fromMillisecondsSinceEpoch(0);

  Rect get _bounds => widget.map.bounds.inflate(4);

  @override
  void didUpdateWidget(MapView old) {
    super.didUpdateWidget(old);
    final p = widget.position;
    final userIdle = DateTime.now().difference(_userTouch) > const Duration(seconds: 6);
    if (widget.follow && p != null && p.floor == widget.floor && userIdle) {
      final moved = old.position == null || (old.position!.pos - p.pos).distance > 0.3 || old.floor != widget.floor;
      if (moved || !old.follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) centerOn(p.pos, scale: math.max(_scale, 1.1));
        });
      }
    }
  }

  double get _scale => _tc.value.getMaxScaleOnAxis();

  Offset _toCanvas(Offset m) => (m - _bounds.topLeft) * ppm;

  void fit({bool animate = true}) {
    if (_viewport.isEmpty) return;
    final pad = widget.padding;
    final avail = Size(_viewport.width - pad.horizontal, _viewport.height - pad.vertical);
    final s = math.min(avail.width / (_bounds.width * ppm), avail.height / (_bounds.height * ppm)) * 0.98;
    final cx = pad.left + avail.width / 2, cy = pad.top + avail.height / 2;
    final c = _bounds.center;
    final target = _matrix(cx - _toCanvas(c).dx * s, cy - _toCanvas(c).dy * s, s);
    _animateTo(target, animate);
  }

  void centerOn(Offset mapPoint, {double? scale, bool animate = true}) {
    if (_viewport.isEmpty) return;
    final s = scale ?? _scale;
    final pad = widget.padding;
    final cx = pad.left + (_viewport.width - pad.horizontal) / 2;
    final cy = pad.top + (_viewport.height - pad.vertical) / 2;
    final p = _toCanvas(mapPoint);
    final target = _matrix(cx - p.dx * s, cy - p.dy * s, s);
    _animateTo(target, animate);
  }

  static Matrix4 _matrix(double tx, double ty, double s) =>
      Matrix4.translationValues(tx, ty, 0).multiplied(Matrix4.diagonal3Values(s, s, 1));

  void _animateTo(Matrix4 target, bool animate) {
    _cam?.dispose();
    if (!animate) {
      _tc.value = target;
      return;
    }
    final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _cam = c;
    final tween = Matrix4Tween(begin: _tc.value.clone(), end: target);
    final curve = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    c.addListener(() => _tc.value = tween.evaluate(curve));
    c.forward();
  }

  @override
  void dispose() {
    _cam?.dispose();
    _pulse.dispose();
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = Size(_bounds.width * ppm, _bounds.height * ppm);
    return LayoutBuilder(builder: (context, box) {
      _viewport = box.biggest;
      if (!_fitted) {
        _fitted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => fit(animate: false));
      }
      return Listener(
        onPointerDown: (_) => _userTouch = DateTime.now(),
        child: InteractiveViewer(
          transformationController: _tc,
          constrained: false,
          minScale: 0.15,
          maxScale: 5,
          boundaryMargin: const EdgeInsets.all(600),
          child: GestureDetector(
            onTapUp: (d) {
              final m = d.localPosition / ppm + _bounds.topLeft;
              final room = widget.map.roomAt(widget.floor, m);
              if (widget.onTapPoint != null) {
                widget.onTapPoint!(m);
              } else if (room != null && room.isDestination) {
                widget.onTapRoom?.call(room);
              }
            },
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _MapPainter(
                  view: this,
                  repaint: Listenable.merge([_pulse, _tc]),
                  dark: dark,
                  cs: cs,
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.view, required Listenable repaint, required this.dark, required this.cs})
      : super(repaint: repaint);

  final MapViewState view;
  final bool dark;
  final ColorScheme cs;

  MapView get w => view.widget;
  HospitalMap get map => w.map;

  @override
  void paint(Canvas canvas, Size size) {
    const ppm = MapViewState.ppm;
    final scale = view._scale;
    // 1 "điểm màn hình" quy ra mét, để chữ và biểu tượng giữ kích thước dễ đọc.
    final px = 1 / (ppm * scale);
    final b = view._bounds;
    canvas.save();
    canvas.scale(ppm);
    canvas.translate(-b.left, -b.top);

    final floor = map.floor(w.floor);
    final ground = dark ? const Color(0xFF12262F) : Colors.white;
    final corridor = dark ? const Color(0xFF1D3A47) : const Color(0xFFE3EEF2);
    final ink = dark ? const Color(0xFFDDEBF0) : const Color(0xFF12303D);

    // Nền tầng với bóng đổ mềm.
    final outline = RRect.fromRectAndRadius(floor.outline, const Radius.circular(2.2));
    canvas.drawRRect(
      outline.shift(const Offset(0, 0.6)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.5 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );
    canvas.drawRRect(outline, Paint()..color = ground);

    // Hành lang.
    final hall = Paint()
      ..color = corridor
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final e in map.walkEdgesOn(w.floor)) {
      final a = map.nodes[e.a]!, bb = map.nodes[e.b]!;
      final toDoor = a.kind != NodeKind.corridor || bb.kind != NodeKind.corridor;
      hall.strokeWidth = toDoor ? 1.6 : 3.4;
      canvas.drawLine(a.pos, bb.pos, hall);
    }

    // Phòng.
    for (final r in map.rooms.where((r) => r.floor == w.floor)) {
      final cat = categoryOf(r.category);
      final isDest = w.destination?.id == r.id;
      final rr = RRect.fromRectAndRadius(r.rect.deflate(0.25), const Radius.circular(1.1));
      final fill = Paint()
        ..color = isDest
            ? cat.color
            : r.isConnector
                ? (dark ? const Color(0xFF243B46) : const Color(0xFFDCE5E9))
                : Color.alphaBlend(cat.color.withValues(alpha: dark ? 0.22 : 0.12), ground);
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isDest ? 0.35 : 0.12
          ..color = isDest ? cat.color : cat.color.withValues(alpha: 0.35),
      );
      _roomLabel(canvas, r, cat, isDest ? Colors.white : ink, isDest ? Colors.white : cat.color, px);
    }

    // Lộ trình.
    final route = w.route;
    if (route != null) _paintRoute(canvas, route, px);

    // Điểm khảo sát Wi‑Fi.
    for (final (f, p) in w.markers) {
      if (f != w.floor) continue;
      canvas.drawCircle(p, 5 * px, Paint()..color = AppColors.mint);
      canvas.drawCircle(
          p,
          5 * px,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * px
            ..color = Colors.white);
    }

    // Điểm đến.
    final dest = w.destination;
    if (dest != null && dest.floor == w.floor) {
      _pin(canvas, map.nodes[dest.doorNode]!.pos, categoryOf(dest.category).color, px);
    }

    // Người dùng.
    final p = w.position;
    if (p != null && p.floor == w.floor) _paintUser(canvas, p, px);

    canvas.restore();
  }

  void _roomLabel(Canvas canvas, Room r, Category cat, Color textColor, Color iconColor, double px) {
    final maxW = r.rect.width - 1.2;
    // Kích thước chữ: tối thiểu 11 px trên màn hình, tối đa 1.6 m.
    var fs = math.min(1.6, math.max(1.15, 11 * px));
    final iconSize = fs * 1.7;
    TextPainter tp(double size) => TextPainter(
          text: TextSpan(
            text: r.short,
            style: GoogleFonts.beVietnamPro(
              fontSize: size,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: maxW);
    var t = tp(fs);
    if (t.height + iconSize > r.rect.height - 0.8) {
      fs = fs * 0.8;
      t = tp(fs);
    }
    final showIcon = t.height + iconSize + 0.4 < r.rect.height - 0.6;
    final total = t.height + (showIcon ? iconSize + 0.3 : 0);
    var y = r.rect.center.dy - total / 2;
    if (showIcon) {
      final ip = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(cat.icon.codePoint),
          style: TextStyle(fontSize: iconSize, fontFamily: cat.icon.fontFamily, package: cat.icon.fontPackage, color: iconColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      ip.paint(canvas, Offset(r.rect.center.dx - ip.width / 2, y));
      y += iconSize + 0.3;
    }
    t.paint(canvas, Offset(r.rect.center.dx - t.width / 2, y));
  }

  void _paintRoute(Canvas canvas, RouteResult route, double px) {
    final pts = route.points;
    final cum = route.cumulative;
    final casing = Paint()
      ..color = Colors.white.withValues(alpha: dark ? 0.25 : 1)
      ..strokeWidth = math.max(1.5, 13 * px)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final line = Paint()
      ..strokeWidth = math.max(0.9, 8 * px)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final done = Color.lerp(AppColors.accent, Colors.grey, 0.75)!;

    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], bb = pts[i];
      if (a.floor != w.floor || bb.floor != w.floor) continue;
      canvas.drawLine(a.pos, bb.pos, casing);
    }
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], bb = pts[i];
      if (a.floor != w.floor || bb.floor != w.floor) continue;
      final segLen = cum[i] - cum[i - 1];
      final split = segLen == 0 ? 0.0 : ((w.progress - cum[i - 1]) / segLen).clamp(0.0, 1.0);
      final mid = Offset.lerp(a.pos, bb.pos, split)!;
      if (split > 0) canvas.drawLine(a.pos, mid, line..color = done);
      if (split < 1) {
        line.shader = ui.Gradient.linear(a.pos, bb.pos, [AppColors.accent, const Color(0xFFFF6B6B)]);
        canvas.drawLine(mid, bb.pos, line);
        line.shader = null;
      }
    }
    // Mũi tên chỉ hướng chạy dọc lộ trình (chuyển động).
    final phase = view._pulse.value;
    final spacing = math.max(3.0, 60 * px);
    final chev = Paint()
      ..color = Colors.white
      ..strokeWidth = math.max(0.25, 2.2 * px)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final arm = math.max(0.45, 4 * px);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], bb = pts[i];
      if (a.floor != w.floor || bb.floor != w.floor) continue;
      final len = cum[i] - cum[i - 1];
      if (len < 0.1) continue;
      final dir = (bb.pos - a.pos) / len;
      final normal = Offset(-dir.dy, dir.dx);
      var s = ((cum[i - 1] / spacing).ceil() * spacing - cum[i - 1]) + phase * spacing;
      while (s < len) {
        if (cum[i - 1] + s > w.progress) {
          final c = a.pos + dir * s;
          final tip = c + dir * arm * 0.6;
          final path = Path()
            ..moveTo((tip - dir * arm + normal * arm).dx, (tip - dir * arm + normal * arm).dy)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo((tip - dir * arm - normal * arm).dx, (tip - dir * arm - normal * arm).dy);
          canvas.drawPath(path, chev);
        }
        s += spacing;
      }
    }
    // Nhãn chuyển tầng.
    for (final m in route.maneuvers) {
      if ((m.type == ManeuverType.lift || m.type == ManeuverType.stairs) && m.floor == w.floor) {
        final up = (m.toFloor ?? 0) > m.floor;
        _badge(canvas, m.at, '${up ? '↑ Lên' : '↓ Xuống'} tầng ${m.toFloor}',
            m.type == ManeuverType.lift ? Icons.elevator_rounded : Icons.stairs_rounded, px);
      }
    }
  }

  void _badge(Canvas canvas, Offset at, String text, IconData icon, double px) {
    final fs = 12 * px;
    final tp = TextPainter(
      text: TextSpan(children: [
        TextSpan(
          text: '${String.fromCharCode(icon.codePoint)} ',
          style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: fs * 1.25, color: Colors.white),
        ),
        TextSpan(
          text: text,
          style: GoogleFonts.beVietnamPro(fontSize: fs, color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ]),
      textDirection: TextDirection.ltr,
    )..layout();
    final pad = Offset(9 * px, 5 * px);
    final origin = at + Offset(10 * px, -tp.height - 22 * px);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(origin.dx, origin.dy, tp.width + pad.dx * 2, tp.height + pad.dy * 2),
      Radius.circular(99 * px),
    );
    canvas.drawRRect(
        rect.shift(Offset(0, 2 * px)),
        Paint()
          ..color = Colors.black26
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * px));
    canvas.drawRRect(rect, Paint()..color = AppColors.accent);
    tp.paint(canvas, origin + pad);
  }

  void _pin(Canvas canvas, Offset at, Color color, double px) {
    final s = 30 * px;
    final head = at - Offset(0, s * 0.95);
    final path = Path()
      ..moveTo(at.dx, at.dy)
      ..cubicTo(at.dx - s * 0.2, at.dy - s * 0.35, head.dx - s * 0.5, head.dy + s * 0.25, head.dx - s * 0.5, head.dy)
      ..arcToPoint(Offset(head.dx + s * 0.5, head.dy), radius: Radius.circular(s * 0.5))
      ..cubicTo(head.dx + s * 0.5, head.dy + s * 0.25, at.dx + s * 0.2, at.dy - s * 0.35, at.dx, at.dy)
      ..close();
    canvas.drawShadow(path, Colors.black, 3 * px, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawCircle(head, s * 0.2, Paint()..color = Colors.white);
    // vòng sóng dưới chân ghim
    final t = view._pulse.value;
    canvas.drawOval(
      Rect.fromCenter(center: at, width: s * (0.5 + t * 0.9), height: s * (0.2 + t * 0.35)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * px
        ..color = color.withValues(alpha: (1 - t) * 0.8),
    );
  }

  void _paintUser(Canvas canvas, UserPosition p, double px) {
    final c = p.pos;
    final col = p.quality == FixQuality.poor ? Colors.grey : AppColors.user;
    // Vòng sai số.
    canvas.drawCircle(c, p.accuracy, Paint()..color = col.withValues(alpha: 0.12));
    canvas.drawCircle(
        c,
        p.accuracy,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * px
          ..color = col.withValues(alpha: 0.35));
    // Nón hướng nhìn.
    final h = p.headingMapDeg;
    if (h != null) {
      final r = math.max(4.0, 70 * px);
      final start = degToRad(h - 90 - 28);
      final cone = Path()
        ..moveTo(c.dx, c.dy)
        ..arcTo(Rect.fromCircle(center: c, radius: r), start, degToRad(56), false)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [col.withValues(alpha: 0.45), col.withValues(alpha: 0)]),
      );
    }
    // Vòng nhịp đập.
    final t = view._pulse.value;
    canvas.drawCircle(c, (10 + 18 * t) * px, Paint()..color = col.withValues(alpha: 0.25 * (1 - t)));
    canvas.drawCircle(c, 10 * px, Paint()..color = Colors.white);
    canvas.drawCircle(c, 7 * px, Paint()..color = col);
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => true;
}
