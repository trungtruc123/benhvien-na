import 'package:flutter/material.dart';

import '../models/hospital_map.dart';
import '../navigation/nav_controller.dart';
import '../positioning/positioning_engine.dart';
import 'qr_page.dart';
import 'search_page.dart';
import 'survey_page.dart';
import 'theme.dart';
import 'widgets/map_view.dart';
import 'widgets/panels.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.engine, required this.nav});
  final PositioningEngine engine;
  final NavController nav;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _mapKey = GlobalKey<MapViewState>();
  late int _floor = engine.map.floors.first.level;
  bool _pickMode = false; // chạm bản đồ để đặt vị trí của tôi
  int? _lastUserFloor;
  NavState _lastState = NavState.idle;

  PositioningEngine get engine => widget.engine;
  NavController get nav => widget.nav;
  HospitalMap get map => engine.map;

  @override
  void initState() {
    super.initState();
    engine.addListener(_syncFloor);
    nav.addListener(_syncFloor);
  }

  @override
  void dispose() {
    engine.removeListener(_syncFloor);
    nav.removeListener(_syncFloor);
    super.dispose();
  }

  /// Tự chuyển tầng hiển thị theo người dùng / lộ trình.
  void _syncFloor() {
    final p = engine.position;
    final s = nav.state;
    var f = _floor;
    if (p != null && p.floor != _lastUserFloor) {
      _lastUserFloor = p.floor;
      if (s == NavState.navigating || s == NavState.idle) f = p.floor;
    }
    if (s != _lastState) {
      if (s == NavState.preview) f = p?.floor ?? nav.destination?.floor ?? f;
      if (s == NavState.navigating && p != null) f = p.floor;
      if (s == NavState.arrived) f = nav.destination?.floor ?? f;
      _lastState = s;
      if (s == NavState.preview || s == NavState.idle) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _mapKey.currentState?.fit());
      }
    }
    if (f != _floor) setState(() => _floor = f);
  }

  Future<void> _openSearch() async {
    final room = await Navigator.push<Room>(
      context,
      MaterialPageRoute(builder: (_) => SearchPage(map: map)),
    );
    if (room != null) _select(room);
  }

  void _select(Room r) {
    nav.select(r);
    setState(() => _floor = engine.position?.floor ?? r.floor);
  }

  Future<void> _scan() async {
    final room = await Navigator.push<Room>(context, MaterialPageRoute(builder: (_) => QrPage(map: map)));
    if (room == null) return;
    engine.anchorAtRoom(room, via: 'QR');
    setState(() => _floor = room.floor);
    _toast('Đã xác định: bạn đang ở ${room.name}');
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), behavior: SnackBarBehavior.floating));

  void _locateOptions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Bạn đang ở đâu?', style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Sau đó ứng dụng tự theo dõi khi bạn đi, bằng cảm biến của điện thoại.'),
            const SizedBox(height: 12),
            _Option(
              icon: Icons.qr_code_scanner_rounded,
              color: AppColors.primary,
              title: 'Quét mã QR gần bạn',
              subtitle: 'Chính xác nhất — mã dán cạnh cửa các khoa',
              onTap: () {
                Navigator.pop(ctx);
                _scan();
              },
            ),
            _Option(
              icon: Icons.list_alt_rounded,
              color: AppColors.mint,
              title: 'Chọn nơi tôi đang đứng',
              subtitle: 'Chọn khoa, sảnh hoặc cổng gần nhất',
              onTap: () async {
                Navigator.pop(ctx);
                final r = await Navigator.push<Room>(
                  context,
                  MaterialPageRoute(builder: (_) => SearchPage(map: map, title: 'Bạn đang ở gần…', includeConnectors: true)),
                );
                if (r != null) {
                  engine.anchorAtRoom(r, via: 'Bạn chọn');
                  setState(() => _floor = r.floor);
                }
              },
            ),
            _Option(
              icon: Icons.touch_app_rounded,
              color: AppColors.sun,
              title: 'Chạm vào bản đồ',
              subtitle: 'Chọn tầng rồi chạm đúng chỗ bạn đứng',
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _pickMode = true);
              },
            ),
          ]),
        ),
      ),
    );
  }

  void _settings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([engine, nav]),
        builder: (ctx, _) {
          final t = Theme.of(ctx).textTheme;
          String yn(bool b) => b ? 'có' : 'không';
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Cài đặt', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.record_voice_over_rounded),
                  title: const Text('Đọc hướng dẫn bằng giọng nói'),
                  value: nav.voice,
                  onChanged: nav.setVoice,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.accessible_rounded),
                  title: const Text('Tránh cầu thang bộ'),
                  value: nav.avoidStairs,
                  onChanged: nav.setAvoidStairs,
                ),
                ListTile(
                  leading: const Icon(Icons.wifi_find_rounded),
                  title: const Text('Khảo sát Wi‑Fi (kỹ thuật viên)'),
                  subtitle: const Text('Ghi vân tay Wi‑Fi để định vị tự động'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => SurveyPage(engine: engine)));
                  },
                ),
                ExpansionTile(
                  leading: const Icon(Icons.sensors_rounded),
                  title: const Text('Trạng thái cảm biến'),
                  children: [
                    _diag('Bước chân đếm được', '${engine.steps.count}'),
                    _diag('Hướng (la bàn + con quay)',
                        engine.headingMapDeg == null ? '—' : '${engine.headingMapDeg!.round()}°${engine.heading.magDisturbed ? ' · từ trường nhiễu' : ''}'),
                    _diag('Áp kế', engine.barometerSupported ? '${engine.floors.pressure?.toStringAsFixed(2)} hPa' : 'không có'),
                    _diag('Độ cao so với mốc', engine.floors.relativeAltitude == null ? '—' : '${engine.floors.relativeAltitude!.toStringAsFixed(1)} m'),
                    _diag('Quét Wi‑Fi', '${yn(engine.wifiSupported)} · ${engine.lastScan.length} điểm phát'),
                    _diag('Mẫu vân tay Wi‑Fi', '${engine.wifi.db.length}'),
                    _diag('Hạt của bộ lọc', '${engine.pf.ps.length}'),
                  ],
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _diag(String k, String v) => ListTile(dense: true, title: Text(k), trailing: Text(v));

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([engine, nav]),
        builder: (context, _) {
          final p = engine.position;
          final s = nav.state;
          final navigating = s == NavState.navigating;
          return Stack(children: [
            Positioned.fill(
              child: MapView(
                key: _mapKey,
                map: map,
                floor: _floor,
                position: p,
                route: nav.route,
                progress: navigating ? nav.progress : 0,
                destination: nav.destination,
                follow: navigating,
                onTapRoom: _select,
                onTapPoint: _pickMode
                    ? (pt) {
                        engine.anchorAt(_floor, pt);
                        setState(() => _pickMode = false);
                        _toast('Đã đặt vị trí của bạn');
                      }
                    : null,
                padding: EdgeInsets.only(top: mq.padding.top + 150, bottom: 300, right: 70),
              ),
            ),
            // ---------- Thanh trên ----------
            Positioned(
              left: 12,
              right: 12,
              top: mq.padding.top + 8,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: navigating
                    ? ManeuverBanner(key: const ValueKey('banner'), nav: nav)
                    : Column(key: const ValueKey('search'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SearchBarCard(hospital: map.name, onTap: _openSearch, onSettings: _settings),
                        const SizedBox(height: 10),
                        _pickMode
                            ? Material(
                                color: AppColors.sun,
                                borderRadius: BorderRadius.circular(99),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Text('Chạm vào chỗ bạn đang đứng', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black)),
                                    IconButton(
                                      onPressed: () => setState(() => _pickMode = false),
                                      icon: const Icon(Icons.close_rounded, color: Colors.black),
                                    ),
                                  ]),
                                ),
                              )
                            : StatusChip(position: p, onTap: _locateOptions),
                      ]),
              ),
            ),
            // ---------- Nút bên phải ----------
            Positioned(
              right: 12,
              top: mq.padding.top + (navigating ? 150 : 140),
              child: Column(children: [
                FloorSwitcher(
                  floors: map.floors,
                  current: _floor,
                  userFloor: p?.floor,
                  routeFloors: nav.route?.floors ?? const {},
                  onChanged: (f) => setState(() => _floor = f),
                ),
                const SizedBox(height: 10),
                FloatCard(
                  padding: const EdgeInsets.all(4),
                  radius: 18,
                  child: IconButton(
                    tooltip: 'Về vị trí của tôi',
                    icon: Icon(p == null ? Icons.location_searching_rounded : Icons.my_location_rounded, color: AppColors.user),
                    onPressed: () {
                      if (p == null) {
                        _locateOptions();
                        return;
                      }
                      setState(() => _floor = p.floor);
                      WidgetsBinding.instance.addPostFrameCallback((_) => _mapKey.currentState?.centerOn(p.pos, scale: 1.2));
                    },
                  ),
                ),
              ]),
            ),
            // ---------- Thẻ dưới ----------
            Positioned(
              left: 12,
              right: 12,
              bottom: mq.padding.bottom + 12,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (c, a) => SlideTransition(
                  position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(a),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: switch (s) {
                  NavState.idle => Column(key: const ValueKey('idle'), mainAxisSize: MainAxisSize.min, children: [
                      if (p == null) ...[
                        _WelcomeCard(onScan: _scan, onOther: _locateOptions),
                        const SizedBox(height: 10),
                      ],
                      QuickCategories(map: map, onPick: _select, onScan: _scan),
                    ]),
                  NavState.preview => DestinationCard(
                      key: ValueKey('dest-${nav.destination?.id}'),
                      nav: nav,
                      hasPosition: p != null,
                      onStart: () {
                        nav.start();
                        if (p != null) setState(() => _floor = p.floor);
                      },
                      onLocate: _locateOptions,
                      onSimulate: () {
                        nav.simulateWalk();
                        if (p != null) setState(() => _floor = p.floor);
                      },
                    ),
                  NavState.navigating => NavBar(key: const ValueKey('nav'), nav: nav),
                  NavState.arrived => ArrivedCard(key: const ValueKey('arrived'), nav: nav),
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.onScan, required this.onOther});
  final VoidCallback onScan, onOther;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FloatCard(
      padding: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF1B7A9E)]),
        ),
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Xin chào!', style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Quét mã QR gần nhất để ứng dụng biết bạn đang ở đâu.',
                  style: t.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 12),
              Row(children: [
                FilledButton.icon(
                  onPressed: onScan,
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primary, minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Quét mã'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onOther,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Cách khác'),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.qr_code_2_rounded, size: 78, color: Colors.white24),
        ]),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          leading: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}
