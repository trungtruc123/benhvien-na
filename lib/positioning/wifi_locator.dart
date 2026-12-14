import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Một mẫu "vân tay" Wi‑Fi: cường độ sóng (dBm) của các điểm phát tại một vị trí đã biết.
class Fingerprint {
  Fingerprint(this.floor, this.pos, this.rss);
  final int floor;
  final Offset pos;
  final Map<String, double> rss; // bssid -> dBm

  Map<String, dynamic> toJson() => {
        'floor': floor,
        'x': double.parse(pos.dx.toStringAsFixed(2)),
        'y': double.parse(pos.dy.toStringAsFixed(2)),
        'rss': rss.map((k, v) => MapEntry(k, v.round())),
      };

  factory Fingerprint.fromJson(Map<String, dynamic> j) => Fingerprint(
        (j['floor'] as num).toInt(),
        Offset((j['x'] as num).toDouble(), (j['y'] as num).toDouble()),
        (j['rss'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())),
      );
}

class WifiFix {
  WifiFix(this.floor, this.pos, this.sigma, this.floorConfidence);
  final int floor;
  final Offset pos;
  final double sigma; // sai số ước lượng (m)
  final double floorConfidence; // 0..1
}

/// Định vị theo vân tay Wi‑Fi bằng k láng giềng gần nhất có trọng số (WKNN).
class WifiLocator {
  final List<Fingerprint> db = [];

  static const _missing = -100.0;
  static const _k = 4;

  static List<Fingerprint> parse(String s) {
    final j = jsonDecode(s);
    final list = (j is Map ? j['fingerprints'] : j) as List;
    return list.map((e) => Fingerprint.fromJson(e as Map<String, dynamic>)).toList();
  }

  static String export(List<Fingerprint> list) =>
      const JsonEncoder.withIndent(' ').convert({'fingerprints': list.map((f) => f.toJson()).toList()});

  bool get ready => db.length >= 5;

  WifiFix? locate(Map<String, double> scan) {
    if (!ready || scan.length < 3) return null;
    final scored = <(Fingerprint, double)>[];
    for (final fp in db) {
      var common = 0;
      var sum = 0.0;
      final keys = {...fp.rss.keys, ...scan.keys};
      for (final k in keys) {
        final a = fp.rss[k], b = scan[k];
        if (a != null && b != null) common++;
        final d = (a ?? _missing) - (b ?? _missing);
        sum += d * d;
      }
      if (common < 3) continue;
      scored.add((fp, math.sqrt(sum / keys.length)));
    }
    if (scored.isEmpty) return null;
    scored.sort((a, b) => a.$2.compareTo(b.$2));
    final top = scored.take(_k).toList();

    // Bầu chọn tầng theo trọng số.
    final votes = <int, double>{};
    var total = 0.0;
    for (final (fp, d) in top) {
      final w = 1 / (d + 1);
      votes[fp.floor] = (votes[fp.floor] ?? 0) + w;
      total += w;
    }
    final floor = votes.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

    var sx = 0.0, sy = 0.0, sw = 0.0;
    for (final (fp, d) in top) {
      if (fp.floor != floor) continue;
      final w = 1 / (d + 1);
      sx += fp.pos.dx * w;
      sy += fp.pos.dy * w;
      sw += w;
    }
    final pos = Offset(sx / sw, sy / sw);
    var spread = 0.0;
    for (final (fp, _) in top) {
      if (fp.floor == floor) spread = math.max(spread, (fp.pos - pos).distance);
    }
    // Tín hiệu càng khác mẫu (khoảng cách dBm lớn) thì càng kém tin cậy.
    final sigma = (3 + spread * 0.7 + top.first.$2 * 0.25).clamp(3.0, 20.0);
    return WifiFix(floor, pos, sigma, votes[floor]! / total);
  }
}
