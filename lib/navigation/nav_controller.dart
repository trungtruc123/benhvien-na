import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../core/router.dart';
import '../models/hospital_map.dart';
import '../positioning/positioning_engine.dart';

enum NavState { idle, preview, navigating, arrived }

/// Điều phối chỉ đường: lập lộ trình, theo dõi tiến độ, tìm đường lại khi
/// đi lạc, đọc hướng dẫn bằng giọng nói.
class NavController extends ChangeNotifier {
  NavController(this.map, this.engine) : router = RouteFinder(map) {
    engine.addListener(_onPosition);
    _tts.setLanguage('vi-VN');
    _tts.setSpeechRate(0.5);
  }

  final HospitalMap map;
  final PositioningEngine engine;
  final RouteFinder router;
  final FlutterTts _tts = FlutterTts();

  NavState state = NavState.idle;
  Room? destination;
  RouteResult? route;
  bool avoidStairs = false;
  bool voice = true;

  double progress = 0; // mét đã đi trên lộ trình
  int nextIndex = 0; // chỉ số chỉ dẫn kế tiếp
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<int> _spoken = {};
  Timer? _simTimer;

  Maneuver? get next => route == null || nextIndex >= route!.maneuvers.length ? null : route!.maneuvers[nextIndex];
  Maneuver? get afterNext =>
      route == null || nextIndex + 1 >= route!.maneuvers.length ? null : route!.maneuvers[nextIndex + 1];
  double get distanceToNext => next == null ? 0 : math.max(0, next!.distanceFromStart - progress);
  double get remaining => route == null ? 0 : math.max(0, route!.walkMeters - progress);
  double get remainingSec {
    if (route == null) return 0;
    var sec = remaining / walkSpeed;
    for (var i = nextIndex; i < route!.maneuvers.length; i++) {
      final m = route!.maneuvers[i];
      if (m.type == ManeuverType.lift) sec += liftCostSec;
      if (m.type == ManeuverType.stairs) sec += stairsCostSecPerFloor * ((m.toFloor ?? m.floor) - m.floor).abs();
    }
    return sec;
  }

  void select(Room room) {
    destination = room;
    state = NavState.preview;
    _plan();
    notifyListeners();
  }

  void setAvoidStairs(bool v) {
    avoidStairs = v;
    _plan();
    notifyListeners();
  }

  void setVoice(bool v) {
    voice = v;
    if (!v) _tts.stop();
    notifyListeners();
  }

  void start() {
    if (route == null) return;
    state = NavState.navigating;
    _spoken.clear();
    progress = 0;
    nextIndex = 0;
    _onPosition();
    final n = next;
    if (n != null) _say('Bắt đầu chỉ đường tới ${destination!.name}. ${_spokenText(n)}');
    notifyListeners();
  }

  void cancel() {
    _simTimer?.cancel();
    if (engine.simulation) engine.setSimulation(false);
    state = NavState.idle;
    destination = null;
    route = null;
    _tts.stop();
    notifyListeners();
  }

  void _plan() {
    final p = engine.position, d = destination;
    if (p == null || d == null) {
      route = null;
      return;
    }
    route = router.route(floor: p.floor, from: p.pos, dest: d, avoidStairs: avoidStairs);
    progress = 0;
    nextIndex = 0;
    _spoken.clear();
  }

  void _onPosition() {
    final p = engine.position;
    if (p == null || destination == null) return;
    if (route == null) {
      _plan();
      notifyListeners();
      return;
    }
    if (state == NavState.preview) {
      // Vị trí thay đổi khi đang xem trước → cập nhật lộ trình nhẹ nhàng.
      if (DateTime.now().difference(_lastReroute) > const Duration(seconds: 2)) {
        _lastReroute = DateTime.now();
        _plan();
        notifyListeners();
      }
      return;
    }
    if (state != NavState.navigating) return;

    final r = route!;
    final pr = r.project(p.floor, p.pos);
    final onRouteFloor = r.floors.contains(p.floor);
    final lost = !onRouteFloor || pr.offRoute > math.max(6, p.accuracy * 1.5);
    if (lost) {
      if (DateTime.now().difference(_lastReroute) > const Duration(seconds: 4)) {
        _lastReroute = DateTime.now();
        route = router.route(floor: p.floor, from: p.pos, dest: destination!, avoidStairs: avoidStairs) ?? route;
        progress = 0;
        nextIndex = 0;
        _spoken.clear();
        _say('Đã tìm lại đường. ${next == null ? '' : _spokenText(next!)}');
        notifyListeners();
      }
      return;
    }
    // Không cho tiến độ lùi quá nhiều do nhiễu.
    progress = math.max(progress - 2, pr.along);
    while (nextIndex < r.maneuvers.length - 1 && r.maneuvers[nextIndex].distanceFromStart < progress - 1.5) {
      nextIndex++;
    }
    // Đã lên/xuống tầng đúng như chỉ dẫn → bỏ qua chỉ dẫn thang.
    final n = next;
    if (n != null && (n.type == ManeuverType.lift || n.type == ManeuverType.stairs) && p.floor == n.toFloor) {
      nextIndex++;
    }

    final distEnd = (p.pos - map.nodes[destination!.doorNode]!.pos).distance;
    if (p.floor == destination!.floor && (distEnd < 4 || remaining < 3)) {
      state = NavState.arrived;
      _simTimer?.cancel();
      _say('Bạn đã đến ${destination!.name}');
      notifyListeners();
      return;
    }
    final nn = next;
    if (nn != null && !_spoken.contains(nextIndex)) {
      final d = distanceToNext;
      if (d < 7) {
        _spoken.add(nextIndex);
        _say(_spokenText(nn, withDistance: false));
      }
    }
    notifyListeners();
  }

  String _spokenText(Maneuver m, {bool withDistance = true}) {
    final d = math.max(0.0, m.distanceFromStart - progress);
    if (!withDistance || d < 5) return m.text;
    return 'Đi thẳng khoảng ${formatMeters(d)}, sau đó ${m.text.toLowerCase()}';
  }

  void _say(String s) {
    if (!voice || s.trim().isEmpty) return;
    _tts.stop();
    _tts.speak(s);
  }

  // ---------------------------------------------------------------------------
  // Mô phỏng đi bộ dọc lộ trình (để trình diễn khi không ở bệnh viện).
  void simulateWalk() {
    final r = route;
    if (r == null) return;
    engine.setSimulation(true);
    if (state != NavState.navigating) start();
    var s = 0.0;
    var i = 1;
    var hold = 0;
    _simTimer?.cancel();
    _simTimer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      final rr = route;
      if (rr == null || state != NavState.navigating) {
        t.cancel();
        return;
      }
      if (hold > 0) {
        hold--;
        return;
      }
      s += 1.3 * 0.2;
      while (i < rr.points.length && rr.cumulative[i] < s && rr.points[i].floor == rr.points[i - 1].floor) {
        i++;
      }
      if (i >= rr.points.length) {
        t.cancel();
        return;
      }
      final a = rr.points[i - 1], b = rr.points[i];
      if (a.floor != b.floor) {
        // "Đi thang": dừng 3 giây rồi sang tầng mới.
        engine.setSimulated(b.floor, b.pos, 0);
        i++;
        hold = 15;
        return;
      }
      final seg = rr.cumulative[i] - rr.cumulative[i - 1];
      final f = seg == 0 ? 1.0 : ((s - rr.cumulative[i - 1]) / seg).clamp(0.0, 1.0);
      final pos = Offset.lerp(a.pos, b.pos, f)!;
      engine.setSimulated(a.floor, pos, vecDeg(b.pos - a.pos));
    });
  }

  @override
  void dispose() {
    _simTimer?.cancel();
    engine.removeListener(_onPosition);
    super.dispose();
  }
}
