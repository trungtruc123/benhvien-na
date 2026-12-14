import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../models/hospital_map.dart';

/// Một giả thuyết vị trí: đang đi trên cạnh [from]→[to], cách [from] một đoạn [t] mét.
class Particle {
  Particle(this.from, this.to, this.t, this.bias, this.w, [this.scale = 1]);
  String from;
  String to;
  double t;
  double bias; // sai lệch la bàn riêng của hạt (độ)
  double w;
  double scale; // hệ số độ dài bước riêng của hạt (tự học khi rẽ)

  Particle copy() => Particle(from, to, t, bias, w, scale);
}

class Estimate {
  Estimate(this.floor, this.pos, this.accuracy, this.spreadOk);
  final int floor;
  final Offset pos;
  final double accuracy; // m (1 sigma)
  final bool spreadOk;
}

/// Bộ lọc hạt chạy TRÊN mạng hành lang ("map matching"): mỗi hạt chỉ có thể
/// nằm trên một cạnh đi được, nên vị trí không bao giờ xuyên tường. Bước chân
/// di chuyển các hạt; hạt nào đi lệch hướng hành lang bị giảm trọng số; tại
/// ngã rẽ, hạt chọn nhánh khớp hướng đi. Wi‑Fi, áp kế và QR hiệu chỉnh thêm.
class GraphParticleFilter {
  GraphParticleFilter(this.map, {this.n = 400, int? seed}) : _rng = math.Random(seed);

  final HospitalMap map;
  final int n;
  final math.Random _rng;
  List<Particle> ps = [];

  bool get initialized => ps.isNotEmpty;

  double _gauss() {
    // Box–Muller
    final u1 = math.max(_rng.nextDouble(), 1e-12), u2 = _rng.nextDouble();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }

  MapNode _node(String id) => map.nodes[id]!;
  double _len(Particle p) => (_node(p.from).pos - _node(p.to).pos).distance;
  int floorOf(Particle p) => _node(p.from).floor;
  Offset posOf(Particle p) {
    final a = _node(p.from).pos, b = _node(p.to).pos;
    final l = (b - a).distance;
    return l == 0 ? a : Offset.lerp(a, b, (p.t / l).clamp(0, 1))!;
  }

  /// Khởi tạo các hạt rải đều trên hành lang trong bán kính [radius] quanh [center].
  void init(int floor, Offset center, double radius, {double biasSigma = 25}) {
    final cands = <(MapEdge, double, double)>[]; // cạnh, t0, t1 (m) trong vùng
    for (final e in map.walkEdgesOn(floor)) {
      final a = _node(e.a).pos, b = _node(e.b).pos;
      final l = e.length;
      if (l == 0) continue;
      // Lấy mẫu dày dọc cạnh để tìm đoạn nằm trong bán kính.
      double? t0, t1;
      final steps = math.max(2, (l / 0.5).ceil());
      for (var i = 0; i <= steps; i++) {
        final t = l * i / steps;
        if ((Offset.lerp(a, b, t / l)! - center).distance <= radius) {
          t0 ??= t;
          t1 = t;
        }
      }
      if (t0 != null) cands.add((e, t0, t1!));
    }
    if (cands.isEmpty) {
      final s = map.snap(floor, center);
      if (s == null) return;
      cands.add((s.edge, s.along, s.along));
    }
    final total = cands.fold<double>(0, (s, c) => s + (c.$3 - c.$2) + 0.2);
    ps = List.generate(n, (_) {
      var r = _rng.nextDouble() * total;
      var c = cands.last;
      for (final x in cands) {
        r -= (x.$3 - x.$2) + 0.2;
        if (r <= 0) {
          c = x;
          break;
        }
      }
      final t = c.$2 + _rng.nextDouble() * (c.$3 - c.$2);
      final fwd = _rng.nextBool();
      final e = c.$1;
      final sc = (1 + _gauss() * 0.15).clamp(0.6, 1.5).toDouble();
      return fwd
          ? Particle(e.a, e.b, t, _gauss() * biasSigma, 1 / n, sc)
          : Particle(e.b, e.a, e.length - t, _gauss() * biasSigma, 1 / n, sc);
    });
  }

  /// Cập nhật theo một bước chân dài [len] mét, hướng [headingMapDeg] trên bản đồ.
  void step(double len, double headingMapDeg) {
    if (!initialized) return;
    for (final p in ps) {
      final h = headingMapDeg + p.bias + _gauss() * 6;
      var remaining = len * p.scale * (1 + _gauss() * 0.08);
      final want = dirVec(h);

      // Chọn chiều đi trên cạnh hiện tại.
      var d = _dir(p.from, p.to);
      var c = _dot(d, want);
      if (c < 0) {
        final l = _len(p);
        final tmp = p.from;
        p.from = p.to;
        p.to = tmp;
        p.t = l - p.t;
        c = -c;
        d = Offset(-d.dx, -d.dy);
      }
      // Hướng đi gần như vuông góc với hành lang → người dùng vừa rẽ ở một ngã
      // rẽ mà hạt đã vượt quá (bước ước lượng dài) hoặc chưa tới (bước ngắn).
      // Đưa hạt về ngã rẽ gần nhất (≤ 6 m) có nhánh khớp hướng, và chỉnh hệ số bước.
      if (c < 0.45) {
        (double, String, String, double, bool)? best;
        for (final (end, dist, back) in [(p.from, p.t, true), (p.to, _len(p) - p.t, false)]) {
          if (dist > 6) continue;
          for (final e in map.adj[end]!) {
            if (e.isVertical) continue;
            final o = e.other(end);
            if (_node(o).kind != NodeKind.corridor) continue; // không "nhảy" vào phòng
            final al = _dot(_dir(end, o), want);
            if (al > 0.7 && (best == null || dist < best.$1)) best = (dist, end, o, al, back);
          }
        }
        if (best != null) {
          final (dist, end, o, al, back) = best;
          p.from = end;
          p.to = o;
          p.t = 0;
          c = al;
          p.w *= math.exp(-dist * dist / (2 * 3 * 3));
          p.scale = (p.scale * (back ? 0.97 : 1.03)).clamp(0.6, 1.5).toDouble();
        }
      }
      p.w *= _likelihood(c);
      // Chỉ phần bước song song hành lang mới làm hạt tiến lên.
      remaining *= math.max(c, 0.15);

      var guard = 0;
      while (remaining > 0 && guard++ < 8) {
        final l = _len(p);
        final room = l - p.t;
        if (remaining <= room) {
          p.t += remaining;
          remaining = 0;
          break;
        }
        remaining -= room;
        // Tới nút cuối: chọn nhánh tiếp theo khớp hướng.
        final at = p.to;
        final opts = map.adj[at]!.where((e) => !e.isVertical && e.other(at) != p.from).toList();
        if (opts.isEmpty) {
          // Ngõ cụt (cửa phòng): dừng lại.
          p.t = l;
          remaining = 0;
          break;
        }
        // Lấy mẫu nhánh theo mức khớp hướng (softmax) để giữ đa dạng.
        // Rẽ vào phòng (ngõ cụt) ít khả năng hơn đi tiếp hành lang.
        final scores = opts
            .map((e) =>
                math.exp(4 * _dot(_dir(at, e.other(at)), want)) *
                (_node(e.other(at)).kind == NodeKind.corridor ? 1 : 0.3))
            .toList();
        final sum = scores.fold<double>(0, (s, x) => s + x);
        var r = _rng.nextDouble() * sum;
        var pick = opts.last;
        for (var i = 0; i < opts.length; i++) {
          r -= scores[i];
          if (r <= 0) {
            pick = opts[i];
            break;
          }
        }
        final nc = _dot(_dir(at, pick.other(at)), want);
        p.w *= _likelihood(nc) / math.max(_likelihood(c), 1e-3) * 0.5 + 0.5;
        p.from = at;
        p.to = pick.other(at);
        p.t = 0;
        c = nc;
      }
      // Sai lệch la bàn trôi chậm.
      p.bias += _gauss() * 1.5;
    }
    _normalizeAndResample();
  }

  /// Hiệu chỉnh theo vị trí Wi‑Fi.
  void wifiUpdate(int floor, Offset pos, double sigma) {
    if (!initialized) return;
    for (final p in ps) {
      final d = (posOf(p) - pos).distance;
      final same = floorOf(p) == floor ? 1.0 : 0.15;
      p.w *= same * (math.exp(-d * d / (2 * sigma * sigma)) + 0.02);
    }
    _normalizeAndResample();
  }

  /// Người dùng vừa đổi tầng (áp kế): đưa các hạt qua thang máy/cầu thang gần nhất.
  void changeFloor(int newFloor) {
    if (!initialized) return;
    final vertical = <(String, String, EdgeType)>[]; // nút tầng cũ, nút tầng mới
    for (final e in map.edges.where((e) => e.isVertical)) {
      vertical.add((e.a, e.b, e.type));
      vertical.add((e.b, e.a, e.type));
    }
    // Tìm chuỗi nối tới tầng mới (có thể qua nhiều tầng).
    String? reach(String start) {
      var cur = start;
      for (var guard = 0; guard < 20; guard++) {
        final f = _node(cur).floor;
        if (f == newFloor) return cur;
        final dir = newFloor > f ? 1 : -1;
        final next = vertical.where((v) => v.$1 == cur && _node(v.$2).floor == f + dir).toList();
        if (next.isEmpty) return null;
        cur = next.first.$2;
      }
      return null;
    }

    final out = <Particle>[];
    for (final p in ps) {
      final f = floorOf(p);
      if (f == newFloor) {
        out.add(p..w *= 0.3);
        continue;
      }
      final pos = posOf(p);
      String? best;
      var bestD = double.infinity;
      for (final v in vertical) {
        if (_node(v.$1).floor != f) continue;
        final d = (_node(v.$1).pos - pos).distance;
        if (d < bestD && reach(v.$1) != null) {
          bestD = d;
          best = v.$1;
        }
      }
      if (best == null) continue;
      final target = reach(best)!;
      final outs = map.adj[target]!.where((e) => !e.isVertical).toList();
      if (outs.isEmpty) continue;
      final e = outs[_rng.nextInt(outs.length)];
      out.add(Particle(target, e.other(target), 0, p.bias, p.w * math.exp(-bestD * bestD / (2 * 15 * 15)), p.scale));
    }
    if (out.isNotEmpty) ps = out;
    _normalizeAndResample(force: true);
  }

  Estimate? estimate() {
    if (!initialized) return null;
    final byFloor = <int, double>{};
    for (final p in ps) {
      byFloor[floorOf(p)] = (byFloor[floorOf(p)] ?? 0) + p.w;
    }
    final floor = byFloor.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    var sx = 0.0, sy = 0.0, sw = 0.0;
    for (final p in ps) {
      if (floorOf(p) != floor) continue;
      final q = posOf(p);
      sx += q.dx * p.w;
      sy += q.dy * p.w;
      sw += p.w;
    }
    final mean = Offset(sx / sw, sy / sw);
    var v = 0.0;
    for (final p in ps) {
      if (floorOf(p) != floor) continue;
      final d = (posOf(p) - mean).distance;
      v += d * d * p.w;
    }
    final acc = math.sqrt(v / sw);
    // Hiển thị điểm bám trên hành lang gần trung bình nhất.
    final snapped = map.snap(floor, mean)?.point ?? mean;
    return Estimate(floor, snapped, math.max(1.5, acc), acc < 8);
  }

  /// Hướng sai lệch la bàn trung bình mà bộ lọc học được.
  double get meanBias {
    var s = 0.0, c = 0.0;
    for (final p in ps) {
      s += math.sin(degToRad(p.bias)) * p.w;
      c += math.cos(degToRad(p.bias)) * p.w;
    }
    return radToDeg(math.atan2(s, c));
  }

  // ---------------------------------------------------------------------------
  Offset _dir(String a, String b) {
    final v = _node(b).pos - _node(a).pos;
    final l = v.distance;
    return l == 0 ? Offset.zero : v / l;
  }

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

  /// Mức khớp giữa hướng đi và hướng hành lang (cos của góc lệch).
  static double _likelihood(double cos) {
    final ang = math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi;
    return math.exp(-ang * ang / (2 * 35 * 35)) + 0.05;
  }

  void _normalizeAndResample({bool force = false}) {
    var sum = ps.fold<double>(0, (s, p) => s + p.w);
    if (sum <= 1e-300 || sum.isNaN) {
      // Mất dấu: giữ nguyên vị trí, đặt lại trọng số đều.
      for (final p in ps) {
        p.w = 1 / ps.length;
      }
      sum = 1;
      lostCount++;
    }
    for (final p in ps) {
      p.w /= sum;
    }
    final neff = 1 / ps.fold<double>(0, (s, p) => s + p.w * p.w);
    if (!force && neff > ps.length * 0.5 && ps.length == n) return;
    // Lấy mẫu lại hệ thống (systematic resampling).
    final out = <Particle>[];
    final step = 1 / n;
    var u = _rng.nextDouble() * step;
    var c = ps.first.w;
    var i = 0;
    for (var m = 0; m < n; m++) {
      while (u > c && i < ps.length - 1) {
        i++;
        c += ps[i].w;
      }
      final q = ps[i].copy()
        ..w = step
        ..bias += _gauss() * 2;
      q.scale = (q.scale + _gauss() * 0.02).clamp(0.6, 1.5).toDouble();
      out.add(q);
      u += step;
    }
    ps = out;
  }

  int lostCount = 0;
}
