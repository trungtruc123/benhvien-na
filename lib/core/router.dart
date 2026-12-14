import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../models/hospital_map.dart';

/// Thời gian quy đổi (giây) để so sánh đi thang máy / cầu thang với đi bộ.
const double walkSpeed = 1.1; // m/s – người bệnh thường đi chậm
const double liftCostSec = 45; // chờ + đi thang máy, mỗi lượt
const double stairsCostSecPerFloor = 25;

class RoutePoint {
  RoutePoint(this.floor, this.pos, [this.nodeId]);
  final int floor;
  final Offset pos;
  final String? nodeId;
}

enum ManeuverType { depart, straight, left, right, slightLeft, slightRight, uTurn, lift, stairs, arrive }

class Maneuver {
  Maneuver({
    required this.type,
    required this.text,
    required this.floor,
    required this.at,
    required this.distanceFromStart,
    this.toFloor,
  });
  final ManeuverType type;
  final String text;
  final int floor;
  final Offset at;
  final double distanceFromStart; // mét đi bộ tính từ đầu lộ trình
  final int? toFloor;
}

class RouteResult {
  RouteResult(this.points, this.maneuvers, this.walkMeters, this.etaSec, this.destination);
  final List<RoutePoint> points;
  final List<Maneuver> maneuvers;
  final double walkMeters;
  final double etaSec;
  final Room destination;

  /// Khoảng cách đi bộ tích luỹ tới từng điểm.
  late final List<double> cumulative = () {
    final c = <double>[0];
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      c.add(c.last + (a.floor == b.floor ? (a.pos - b.pos).distance : 0));
    }
    return c;
  }();

  Set<int> get floors => points.map((p) => p.floor).toSet();

  /// Chiếu vị trí người dùng lên lộ trình: trả về (quãng đã đi, khoảng lệch).
  ({double along, double offRoute}) project(int floor, Offset p) {
    var bestAlong = 0.0, bestD = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      if (a.floor != floor || b.floor != floor) continue;
      final t = HospitalMap.projectT(a.pos, b.pos, p);
      final q = Offset.lerp(a.pos, b.pos, t)!;
      final d = (q - p).distance;
      if (d < bestD) {
        bestD = d;
        bestAlong = cumulative[i - 1] + t * (b.pos - a.pos).distance;
      }
    }
    return (along: bestAlong, offRoute: bestD);
  }
}

class RouteFinder {
  RouteFinder(this.map);
  final HospitalMap map;

  /// Tìm đường từ một điểm bất kỳ trên tầng [floor] tới [dest].
  RouteResult? route({required int floor, required Offset from, required Room dest, bool avoidStairs = false}) {
    final start = map.snap(floor, from);
    if (start == null) return null;
    final e = start.edge;
    final init = <String, double>{
      e.a: start.along / walkSpeed,
      e.b: (e.length - start.along) / walkSpeed,
    };
    final target = dest.doorNode;

    final dist = <String, double>{...init};
    final prev = <String, String>{};
    final done = <String>{};
    while (true) {
      String? u;
      var best = double.infinity;
      dist.forEach((k, v) {
        if (!done.contains(k) && v < best) {
          best = v;
          u = k;
        }
      });
      if (u == null) return null;
      final cur = u!;
      if (cur == target) break;
      done.add(cur);
      for (final edge in map.adj[cur]!) {
        if (avoidStairs && edge.type == EdgeType.stairs) continue;
        final v = edge.other(cur);
        // Không đi xuyên qua phòng khác (nút cửa chỉ là điểm cuối).
        if (map.nodes[v]!.kind == NodeKind.door && v != target && edge.type == EdgeType.walk) {
          final room = map.roomByDoor[v];
          if (room != null && room.id != dest.id) continue;
        }
        final cost = switch (edge.type) {
          EdgeType.walk => edge.length / walkSpeed,
          EdgeType.lift => liftCostSec,
          EdgeType.stairs => stairsCostSecPerFloor,
        };
        final nd = best + cost;
        if (nd < (dist[v] ?? double.infinity)) {
          dist[v] = nd;
          prev[v] = cur;
        }
      }
    }

    final ids = <String>[target];
    var c = target;
    while (prev.containsKey(c)) {
      c = prev[c]!;
      ids.add(c);
    }
    final nodeIds = ids.reversed.toList();
    final pts = <RoutePoint>[RoutePoint(floor, start.point)];
    for (final id in nodeIds) {
      final n = map.nodes[id]!;
      pts.add(RoutePoint(n.floor, n.pos, id));
    }
    // Bỏ điểm trùng ở đầu.
    if (pts.length > 1 && pts[0].floor == pts[1].floor && (pts[0].pos - pts[1].pos).distance < 0.3) {
      pts.removeAt(0);
    }
    final result = RouteResult(pts, const [], 0, 0, dest);
    final walk = result.cumulative.last;
    final mans = _maneuvers(pts, result.cumulative, dest, avoidStairs);
    return RouteResult(pts, mans, walk, dist[target]!, dest);
  }

  List<Maneuver> _maneuvers(List<RoutePoint> pts, List<double> cum, Room dest, bool avoidStairs) {
    final out = <Maneuver>[];
    out.add(Maneuver(
      type: ManeuverType.depart,
      text: 'Bắt đầu đi',
      floor: pts.first.floor,
      at: pts.first.pos,
      distanceFromStart: 0,
    ));
    Offset? prevDir;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (a.floor != b.floor) {
        // Gom các đoạn thẳng đứng liên tiếp.
        var j = i;
        while (j + 1 < pts.length && pts[j + 1].floor != pts[j].floor) {
          j++;
        }
        final to = pts[j].floor;
        final viaLift = map.nodes[a.nodeId ?? '']?.kind == NodeKind.lift;
        final up = to > a.floor;
        out.add(Maneuver(
          type: viaLift ? ManeuverType.lift : ManeuverType.stairs,
          text: '${viaLift ? 'Đi thang máy' : 'Đi cầu thang bộ'} ${up ? 'lên' : 'xuống'} tầng $to',
          floor: a.floor,
          toFloor: to,
          at: a.pos,
          distanceFromStart: cum[i - 1],
        ));
        prevDir = null;
        i = j;
        continue;
      }
      final d = b.pos - a.pos;
      if (d.distance < 0.05) continue;
      final dir = d / d.distance;
      if (prevDir != null) {
        final turn = wrapDeg(vecDeg(dir) - vecDeg(prevDir));
        final t = turn.abs();
        ManeuverType? type;
        if (t >= 150) {
          type = ManeuverType.uTurn;
        } else if (t >= 55) {
          type = turn > 0 ? ManeuverType.right : ManeuverType.left;
        } else if (t >= 25) {
          type = turn > 0 ? ManeuverType.slightRight : ManeuverType.slightLeft;
        }
        if (type != null) {
          final isLast = i == pts.length - 1;
          final intoLift = map.nodes[b.nodeId ?? '']?.kind;
          String what = '';
          if (isLast) {
            what = ' vào ${dest.name}';
          } else if ((intoLift == NodeKind.lift || intoLift == NodeKind.stairs) &&
              i + 1 < pts.length &&
              pts[i + 1].floor != b.floor) {
            what = intoLift == NodeKind.lift ? ' vào sảnh thang máy' : ' vào cầu thang bộ';
          }
          out.add(Maneuver(
            type: type,
            text: '${_turnWord(type)}$what',
            floor: a.floor,
            at: a.pos,
            distanceFromStart: cum[i - 1],
          ));
        }
      }
      prevDir = dir;
    }
    final last = pts.last;
    out.add(Maneuver(
      type: ManeuverType.arrive,
      text: 'Đã đến ${dest.name}',
      floor: last.floor,
      at: last.pos,
      distanceFromStart: cum.last,
    ));
    // Bỏ "Bắt đầu đi" nếu ngay sau đó là một chỉ dẫn ở vị trí xuất phát.
    if (out.length > 2 && out[1].distanceFromStart < 1.5) out.removeAt(0);
    return out;
  }

  static String _turnWord(ManeuverType t) => switch (t) {
        ManeuverType.left => 'Rẽ trái',
        ManeuverType.right => 'Rẽ phải',
        ManeuverType.slightLeft => 'Chếch sang trái',
        ManeuverType.slightRight => 'Chếch sang phải',
        ManeuverType.uTurn => 'Quay lại',
        _ => 'Đi thẳng',
      };
}

String formatMeters(double m) {
  if (m < 1) return 'vài bước';
  if (m < 100) return '${m.round()} m';
  return '${(m / 10).round() * 10} m';
}

String formatEta(double sec) {
  final min = math.max(1, (sec / 60).round());
  return '$min phút';
}
