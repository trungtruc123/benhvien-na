import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:benhvien_nav/core/router.dart';
import 'package:benhvien_nav/models/hospital_map.dart';
import 'package:benhvien_nav/positioning/particle_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HospitalMap map;
  setUpAll(() {
    map = HospitalMap.fromJson(
        jsonDecode(File('assets/hospital_map.json').readAsStringSync()) as Map<String, dynamic>);
  });

  test('bỏ dấu tiếng Việt', () {
    expect(foldVi('Khoa Xét nghiệm – Đường'), 'khoa xet nghiem – duong');
  });

  test('tìm đường cùng tầng có chỉ dẫn rẽ', () {
    final from = map.nodes[map.roomById['cap-cuu']!.doorNode]!;
    final r = RouteFinder(map).route(floor: 1, from: from.pos, dest: map.roomById['nha-thuoc']!)!;
    expect(r.walkMeters, greaterThan(10));
    expect(r.maneuvers.last.type, ManeuverType.arrive);
    expect(r.maneuvers.any((m) => m.type == ManeuverType.left || m.type == ManeuverType.right), isTrue);
  });

  test('khác tầng đi thang máy; tránh cầu thang khi được yêu cầu', () {
    final from = map.nodes[map.roomById['cong-chinh']!.doorNode]!;
    final r = RouteFinder(map).route(floor: 1, from: from.pos, dest: map.roomById['tim-mach']!, avoidStairs: true)!;
    expect(r.floors, containsAll([1, 3]));
    expect(r.maneuvers.any((m) => m.type == ManeuverType.stairs), isFalse);
    expect(r.maneuvers.any((m) => m.type == ManeuverType.lift && m.toFloor == 3), isTrue);
  });

  test('bộ lọc hạt bám đúng hành lang dù la bàn lệch và bước sai 15%', () {
    final rng = math.Random(7);
    double g() => math.sqrt(-2 * math.log(math.max(rng.nextDouble(), 1e-12))) * math.cos(2 * math.pi * rng.nextDouble());
    final start = map.nodes[map.roomById['noi']!.doorNode]!.pos;
    final path = [start, Offset(start.dx, 28), const Offset(42, 28), const Offset(42, 48)];
    final errors = <double>[];
    for (final stride in [0.85, 1.0, 1.15]) {
      for (var trial = 0; trial < 5; trial++) {
        final pf = GraphParticleFilter(map, seed: trial)..init(2, start, 3, biasSigma: 20);
        final bias = g() * 15;
        for (var i = 1; i < path.length; i++) {
          final a = path[i - 1], b = path[i];
          final h = vecDeg(b - a);
          for (var k = 0; k < ((b - a).distance / 0.7).floor(); k++) {
            pf.step(0.7 * stride, h + bias + g() * 8);
          }
        }
        errors.add((pf.estimate()!.pos - path.last).distance);
      }
    }
    errors.sort();
    expect(errors[errors.length ~/ 2], lessThan(3.0)); // trung vị < 3 m sau ~55 m đi bộ
  });
}
