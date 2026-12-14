import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wifi_scan/wifi_scan.dart';

import '../models/hospital_map.dart';
import 'floor_estimator.dart';
import 'heading_estimator.dart';
import 'particle_filter.dart';
import 'step_detector.dart';
import 'wifi_locator.dart';

enum FixQuality { none, poor, fair, good }

class UserPosition {
  UserPosition({
    required this.floor,
    required this.pos,
    required this.accuracy,
    required this.headingMapDeg,
    required this.quality,
    required this.source,
  });
  final int floor;
  final Offset pos;
  final double accuracy;
  final double? headingMapDeg;
  final FixQuality quality;
  final String source;
}

/// Kết hợp mọi nguồn định vị trên điện thoại:
///  • Bước chân + hướng (PDR) → di chuyển liên tục
///  • Bản đồ hành lang (bộ lọc hạt) → không xuyên tường, tự sửa sai hướng
///  • Áp kế → phát hiện đổi tầng
///  • Wi‑Fi (Android) → kéo về vị trí tuyệt đối, khởi tạo khi chưa có mốc
///  • Mã QR / chọn tay → mốc chính xác tuyệt đối
class PositioningEngine extends ChangeNotifier {
  PositioningEngine(this.map)
      : pf = GraphParticleFilter(map),
        floors = FloorEstimator(
          floorHeightM: map.floorHeightM,
          minFloor: map.floors.first.level,
          maxFloor: map.floors.last.level,
        ) {
    steps.onStep = _onStep;
  }

  final HospitalMap map;
  final GraphParticleFilter pf;
  final FloorEstimator floors;
  final StepDetector steps = StepDetector();
  final HeadingEstimator heading = HeadingEstimator();
  final WifiLocator wifi = WifiLocator();

  UserPosition? position;
  String source = '';
  DateTime? _lastAnchor;
  DateTime? _lastWifiFix;
  bool wifiSupported = false;
  bool barometerSupported = false;
  bool running = false;
  String? error;

  /// Chế độ mô phỏng: vị trí được đặt từ bên ngoài (demo không cần đến bệnh viện).
  bool simulation = false;

  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _wifiTimer;

  Future<void> start() async {
    if (running) return;
    running = true;
    await _loadFingerprints();
    _subs.add(accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      if (simulation) return;
      heading.addAccel(e.x, e.y, e.z);
      steps.add(e.x, e.y, e.z, e.timestamp);
    }, onError: (_) => error = 'Không đọc được gia tốc kế'));
    _subs.add(gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      if (simulation) return;
      heading.addGyro(e.x, e.y, e.z, e.timestamp);
    }, onError: (_) {}));
    _subs.add(magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      if (simulation) return;
      heading.addMag(e.x, e.y, e.z);
    }, onError: (_) {}));
    _subs.add(barometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      barometerSupported = true;
      if (simulation) return;
      final changed = floors.addPressure(e.pressure, e.timestamp);
      if (changed != null) {
        pf.changeFloor(changed);
        source = 'Áp kế: đổi tầng';
        _publish();
      }
    }, onError: (_) => barometerSupported = false));
    await _startWifi();
    // Cập nhật giao diện đều đặn để mũi tên hướng mượt.
    _subs.add(Stream.periodic(const Duration(milliseconds: 250)).listen((_) => _publish()));
  }

  Future<void> _loadFingerprints() async {
    try {
      wifi.db.addAll(WifiLocator.parse(await rootBundle.loadString('assets/wifi_fingerprints.json')));
    } catch (_) {}
    try {
      final f = await surveyFile();
      if (await f.exists()) {
        surveyed.addAll(WifiLocator.parse(await f.readAsString()));
        wifi.db.addAll(surveyed);
      }
    } catch (_) {}
  }

  /// Các mẫu Wi‑Fi do chính máy này khảo sát (lưu trong bộ nhớ ứng dụng).
  final List<Fingerprint> surveyed = [];

  String exportSurvey() => WifiLocator.export(surveyed);

  Future<void> clearSurvey() async {
    wifi.db.removeWhere(surveyed.contains);
    surveyed.clear();
    final f = await surveyFile();
    if (await f.exists()) await f.delete();
    notifyListeners();
  }

  static Future<File> surveyFile() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/wifi_survey.json');

  Future<void> _startWifi() async {
    if (!Platform.isAndroid) return; // iOS không cho ứng dụng quét Wi‑Fi
    try {
      final can = await WiFiScan.instance.canStartScan(askPermissions: true);
      wifiSupported = can == CanStartScan.yes;
      final canGet = await WiFiScan.instance.canGetScannedResults(askPermissions: true);
      if (canGet != CanGetScannedResults.yes) return;
      _subs.add(WiFiScan.instance.onScannedResultsAvailable.listen(_onWifi));
      // Android giới hạn ~4 lần quét / 2 phút khi ứng dụng ở tiền cảnh.
      _wifiTimer = Timer.periodic(const Duration(seconds: 30), (_) => WiFiScan.instance.startScan());
      await WiFiScan.instance.startScan();
    } catch (_) {
      wifiSupported = false;
    }
  }

  Map<String, double> lastScan = {};

  void _onWifi(List<WiFiAccessPoint> aps) {
    lastScan = {for (final a in aps) a.bssid: a.level.toDouble()};
    if (simulation) return;
    final fix = wifi.locate(lastScan);
    if (fix == null) return;
    _lastWifiFix = DateTime.now();
    final recentAnchor = _lastAnchor != null && DateTime.now().difference(_lastAnchor!) < const Duration(seconds: 20);
    if (!pf.initialized) {
      pf.init(fix.floor, fix.pos, fix.sigma * 1.5);
      floors.anchor(fix.floor);
      source = 'Wi‑Fi';
    } else if (!recentAnchor) {
      final est = pf.estimate();
      // Wi‑Fi rất chắc là đã khác tầng và áp kế chưa có mốc → tin Wi‑Fi.
      if (est != null && est.floor != fix.floor && fix.floorConfidence > 0.8 && !barometerSupported) {
        pf.changeFloor(fix.floor);
      }
      pf.wifiUpdate(fix.floor, fix.pos, fix.sigma);
      // Bộ lọc tản quá rộng hoặc lệch xa Wi‑Fi → khởi tạo lại quanh Wi‑Fi.
      final e2 = pf.estimate();
      if (e2 != null && e2.floor == fix.floor && (e2.pos - fix.pos).distance > fix.sigma * 3 && e2.accuracy > 10) {
        pf.init(fix.floor, fix.pos, fix.sigma * 1.5);
      }
      source = 'Bước chân + Wi‑Fi';
    }
    if (!floors.anchored) floors.anchor(fix.floor);
    _publish();
  }

  void _onStep(double len, DateTime t) {
    if (simulation || !pf.initialized) return;
    final h = headingMapDeg;
    if (h == null) return;
    pf.step(len, h);
    if (source.isEmpty || source == 'QR' || source == 'Bạn chọn') source = 'Bước chân';
    _publish();
  }

  /// Hướng của đỉnh điện thoại trên bản đồ (độ, 0 = lên trên).
  double? get headingMapDeg {
    final h = heading.headingDeg;
    if (h == null) return null;
    return (h - map.northOffsetDeg + 360) % 360;
  }

  /// Mốc tuyệt đối: quét QR hoặc người dùng tự chọn vị trí.
  void anchorAtRoom(Room room, {String via = 'QR'}) {
    final door = map.nodes[room.doorNode]!;
    pf.init(room.floor, door.pos, 3, biasSigma: 20);
    floors.anchor(room.floor);
    _lastAnchor = DateTime.now();
    source = via;
    _publish(force: true);
  }

  void anchorAt(int floor, Offset p, {String via = 'Bạn chọn'}) {
    pf.init(floor, p, 3, biasSigma: 20);
    floors.anchor(floor);
    _lastAnchor = DateTime.now();
    source = via;
    _publish(force: true);
  }

  /// Dùng cho chế độ mô phỏng.
  void setSimulated(int floor, Offset p, double headingDeg) {
    position = UserPosition(
      floor: floor,
      pos: p,
      accuracy: 1.5,
      headingMapDeg: headingDeg,
      quality: FixQuality.good,
      source: 'Mô phỏng',
    );
    notifyListeners();
  }

  void setSimulation(bool on) {
    simulation = on;
    if (!on && position != null) anchorAt(position!.floor, position!.pos, via: 'Mô phỏng');
    notifyListeners();
  }

  UserPosition? _lastPublished;

  void _publish({bool force = false}) {
    if (simulation) return;
    final est = pf.estimate();
    if (est == null) {
      if (position != null) {
        position = null;
        notifyListeners();
      }
      return;
    }
    final sinceAnchor = _lastAnchor == null ? null : DateTime.now().difference(_lastAnchor!);
    final sinceWifi = _lastWifiFix == null ? null : DateTime.now().difference(_lastWifiFix!);
    final fresh = (sinceAnchor != null && sinceAnchor.inMinutes < 3) || (sinceWifi != null && sinceWifi.inMinutes < 1);
    final q = est.accuracy < 4 && fresh
        ? FixQuality.good
        : est.accuracy < 8
            ? FixQuality.fair
            : FixQuality.poor;
    final h = headingMapDeg;
    final p = UserPosition(
      floor: est.floor,
      pos: est.pos,
      accuracy: est.accuracy,
      headingMapDeg: h == null ? null : (h + pf.meanBias + 360) % 360,
      quality: q,
      source: source,
    );
    final last = _lastPublished;
    if (!force &&
        last != null &&
        last.floor == p.floor &&
        (last.pos - p.pos).distance < 0.05 &&
        last.quality == p.quality &&
        ((last.headingMapDeg ?? 0) - (p.headingMapDeg ?? 0)).abs() < 1.5) {
      return;
    }
    _lastPublished = p;
    position = p;
    notifyListeners();
  }

  /// Ghi một mẫu vân tay Wi‑Fi tại vị trí đã biết (chế độ khảo sát).
  Future<int> recordFingerprint(int floor, Offset pos) async {
    final samples = <Map<String, double>>[];
    for (var i = 0; i < 3; i++) {
      final done = Completer<void>();
      late StreamSubscription<List<WiFiAccessPoint>> s;
      s = WiFiScan.instance.onScannedResultsAvailable.listen((aps) {
        samples.add({for (final a in aps) a.bssid: a.level.toDouble()});
        s.cancel();
        if (!done.isCompleted) done.complete();
      });
      await WiFiScan.instance.startScan();
      await done.future.timeout(const Duration(seconds: 8), onTimeout: () async {
        await s.cancel();
        final r = await WiFiScan.instance.getScannedResults();
        samples.add({for (final a in r) a.bssid: a.level.toDouble()});
      });
    }
    final avg = <String, double>{};
    final cnt = <String, int>{};
    for (final s in samples) {
      s.forEach((k, v) {
        avg[k] = (avg[k] ?? 0) + v;
        cnt[k] = (cnt[k] ?? 0) + 1;
      });
    }
    final rss = {for (final k in avg.keys) k: avg[k]! / cnt[k]!};
    if (rss.isEmpty) return 0;
    final fp = Fingerprint(floor, pos, rss);
    wifi.db.add(fp);
    surveyed.add(fp);
    final f = await surveyFile();
    await f.writeAsString(exportSurvey());
    notifyListeners();
    return rss.length;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _wifiTimer?.cancel();
    super.dispose();
  }
}
