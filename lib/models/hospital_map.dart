import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:flutter/services.dart' show rootBundle;

enum NodeKind { corridor, door, lift, stairs, entrance }

enum EdgeType { walk, lift, stairs }

class MapNode {
  MapNode(this.id, this.floor, this.pos, this.kind);
  final String id;
  final int floor;
  final Offset pos;
  final NodeKind kind;

  factory MapNode.fromJson(Map<String, dynamic> j) => MapNode(
        j['id'] as String,
        (j['floor'] as num).toInt(),
        Offset((j['x'] as num).toDouble(), (j['y'] as num).toDouble()),
        NodeKind.values.firstWhere((k) => k.name == (j['kind'] ?? 'corridor'),
            orElse: () => NodeKind.corridor),
      );
}

class MapEdge {
  MapEdge(this.a, this.b, this.type, this.length);
  final String a;
  final String b;
  final EdgeType type;
  final double length;
  bool get isVertical => type != EdgeType.walk;
  String other(String id) => id == a ? b : a;
}

class Room {
  Room({
    required this.id,
    required this.name,
    required this.short,
    required this.floor,
    required this.category,
    required this.rect,
    required this.doorNode,
    required this.keywords,
  });
  final String id;
  final String name;
  final String short;
  final int floor;
  final String category;
  final Rect rect;
  final String doorNode;
  final String keywords;

  bool get isConnector => category == 'lift' || category == 'stairs';
  bool get isDestination => !isConnector;

  factory Room.fromJson(Map<String, dynamic> j) {
    final r = (j['rect'] as List).map((e) => (e as num).toDouble()).toList();
    return Room(
      id: j['id'] as String,
      name: j['name'] as String,
      short: (j['short'] ?? j['name']) as String,
      floor: (j['floor'] as num).toInt(),
      category: (j['category'] ?? 'clinic') as String,
      rect: Rect.fromLTWH(r[0], r[1], r[2], r[3]),
      doorNode: j['door'] as String,
      keywords: (j['keywords'] ?? '') as String,
    );
  }
}

class FloorInfo {
  FloorInfo(this.level, this.name, this.outline);
  final int level;
  final String name;
  final Rect outline;
}

/// Bản đồ trong nhà. Toạ độ tính bằng mét, trục x sang phải, trục y hướng xuống
/// (giống màn hình). [northOffsetDeg] là phương vị la bàn (độ, theo chiều kim
/// đồng hồ từ hướng Bắc từ tính) của hướng "lên trên" của bản đồ.
class HospitalMap {
  HospitalMap({
    required this.name,
    required this.northOffsetDeg,
    required this.floorHeightM,
    required this.floors,
    required this.nodes,
    required this.edges,
    required this.rooms,
  }) {
    for (final n in nodes.values) {
      adj[n.id] = [];
    }
    for (final e in edges) {
      adj[e.a]!.add(e);
      adj[e.b]!.add(e);
    }
    for (final r in rooms) {
      roomByDoor[r.doorNode] = r;
      roomById[r.id] = r;
    }
  }

  final String name;
  final double northOffsetDeg;
  final double floorHeightM;
  final List<FloorInfo> floors;
  final Map<String, MapNode> nodes;
  final List<MapEdge> edges;
  final List<Room> rooms;
  final Map<String, List<MapEdge>> adj = {};
  final Map<String, Room> roomByDoor = {};
  final Map<String, Room> roomById = {};

  static Future<HospitalMap> loadAsset(String path) async =>
      HospitalMap.fromJson(jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>);

  factory HospitalMap.fromJson(Map<String, dynamic> j) {
    final nodes = <String, MapNode>{
      for (final n in (j['nodes'] as List)) (n['id'] as String): MapNode.fromJson(n as Map<String, dynamic>)
    };
    final edges = <MapEdge>[];
    for (final e in (j['edges'] as List)) {
      final a = e['a'] as String, b = e['b'] as String;
      final type = EdgeType.values.firstWhere((t) => t.name == (e['type'] ?? 'walk'),
          orElse: () => EdgeType.walk);
      final na = nodes[a], nb = nodes[b];
      if (na == null || nb == null) {
        throw FormatException('Cạnh $a–$b trỏ tới nút không tồn tại');
      }
      final len = type == EdgeType.walk ? (na.pos - nb.pos).distance : 0.0;
      edges.add(MapEdge(a, b, type, len));
    }
    final floors = (j['floors'] as List).map((f) {
      final o = (f['outline'] as List).map((e) => (e as num).toDouble()).toList();
      return FloorInfo((f['level'] as num).toInt(), f['name'] as String, Rect.fromLTRB(o[0], o[1], o[2], o[3]));
    }).toList()
      ..sort((a, b) => a.level.compareTo(b.level));
    return HospitalMap(
      name: (j['name'] ?? 'Bệnh viện') as String,
      northOffsetDeg: ((j['northOffsetDeg'] ?? 0) as num).toDouble(),
      floorHeightM: ((j['floorHeightM'] ?? 4.0) as num).toDouble(),
      floors: floors,
      nodes: nodes,
      edges: edges,
      rooms: (j['rooms'] as List).map((r) => Room.fromJson(r as Map<String, dynamic>)).toList(),
    );
  }

  FloorInfo floor(int level) => floors.firstWhere((f) => f.level == level, orElse: () => floors.first);

  Iterable<MapEdge> walkEdgesOn(int floor) =>
      edges.where((e) => e.type == EdgeType.walk && nodes[e.a]!.floor == floor);

  /// Điểm gần nhất trên mạng hành lang (cùng tầng) với [p].
  EdgePoint? snap(int floor, Offset p) {
    EdgePoint? best;
    for (final e in walkEdgesOn(floor)) {
      final a = nodes[e.a]!.pos, b = nodes[e.b]!.pos;
      final t = projectT(a, b, p);
      final q = Offset.lerp(a, b, t)!;
      final d = (q - p).distance;
      if (best == null || d < best.distance) {
        best = EdgePoint(e, t * e.length, q, d);
      }
    }
    return best;
  }

  static double projectT(Offset a, Offset b, Offset p) {
    final ab = b - a;
    final l2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (l2 == 0) return 0;
    return (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(0.0, 1.0);
  }

  Room? roomAt(int floor, Offset p) {
    for (final r in rooms) {
      if (r.floor == floor && r.rect.contains(p)) return r;
    }
    return null;
  }

  Rect get bounds => floors.map((f) => f.outline).reduce((a, b) => a.expandToInclude(b));
}

/// Một điểm nằm trên cạnh [edge], cách nút edge.a một đoạn [along] mét.
class EdgePoint {
  EdgePoint(this.edge, this.along, this.point, this.distance);
  final MapEdge edge;
  final double along;
  final Offset point;
  final double distance;
}

double degToRad(double d) => d * math.pi / 180;
double radToDeg(double r) => r * 180 / math.pi;

/// Chuẩn hoá góc về (-180, 180].
double wrapDeg(double d) {
  var x = (d + 180) % 360;
  if (x < 0) x += 360;
  return x - 180;
}

/// Vector đơn vị trên bản đồ cho hướng [deg] (0 = lên trên, theo chiều kim đồng hồ).
Offset dirVec(double deg) => Offset(math.sin(degToRad(deg)), -math.cos(degToRad(deg)));

/// Hướng (độ) của vector trên bản đồ.
double vecDeg(Offset v) => radToDeg(math.atan2(v.dx, -v.dy));

/// Bỏ dấu tiếng Việt để tìm kiếm.
String foldVi(String s) {
  const src = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
  const dst = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = src.indexOf(ch);
    b.write(i >= 0 ? dst[i] : ch);
  }
  return b.toString();
}
