import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../models/hospital_map.dart';
import '../../navigation/nav_controller.dart';
import '../../positioning/positioning_engine.dart';
import '../theme.dart';

/// Thẻ nổi bo tròn dùng chung.
class FloatCard extends StatelessWidget {
  const FloatCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.radius = 24});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: color ?? cs.surface,
      elevation: 0,
      borderRadius: BorderRadius.circular(radius),
      shadowColor: Colors.black26,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

class SearchBarCard extends StatelessWidget {
  const SearchBarCard({super.key, required this.hospital, required this.onTap, required this.onSettings});
  final String hospital;
  final VoidCallback onTap;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return FloatCard(
      padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
      radius: 22,
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.primary, Color(0xFF1B7A9E)]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.local_hospital_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Bạn muốn đến đâu?', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(hospital, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
        ),
        IconButton(onPressed: onTap, icon: const Icon(Icons.search_rounded), tooltip: 'Tìm khoa phòng'),
        IconButton(onPressed: onSettings, icon: const Icon(Icons.tune_rounded), tooltip: 'Cài đặt'),
      ]),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.position, required this.onTap});
  final UserPosition? position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final (Color c, String label) = switch (p?.quality) {
      null => (AppColors.sun, 'Chưa rõ vị trí — chạm để quét mã QR'),
      FixQuality.good => (const Color(0xFF2BA84A), 'Định vị tốt · ±${p!.accuracy.round()} m · ${p.source}'),
      FixQuality.fair => (AppColors.user, 'Đang định vị · ±${p!.accuracy.round()} m · ${p.source}'),
      FixQuality.poor => (AppColors.sun, 'Vị trí chưa chắc — quét mã QR gần bạn'),
      FixQuality.none => (AppColors.sun, 'Chưa rõ vị trí'),
    };
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(99),
      elevation: 3,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _Dot(color: c),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color});
  final Color color;
  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
        child: Container(width: 10, height: 10, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
      );
}

class FloorSwitcher extends StatelessWidget {
  const FloorSwitcher({super.key, required this.floors, required this.current, required this.onChanged, this.userFloor, this.routeFloors = const {}});
  final List<FloorInfo> floors;
  final int current;
  final int? userFloor;
  final Set<int> routeFloors;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FloatCard(
      padding: const EdgeInsets.all(5),
      radius: 20,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final f in floors.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => onChanged(f.level),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: f.level == current ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Stack(children: [
                    Center(
                      child: Text('${f.level}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: f.level == current ? Colors.white : cs.onSurface,
                          )),
                    ),
                    if (userFloor == f.level)
                      const Positioned(
                        left: 6,
                        top: 6,
                        child: CircleAvatar(radius: 4, backgroundColor: AppColors.user),
                      ),
                    if (routeFloors.contains(f.level) && f.level != current)
                      const Positioned(
                        right: 6,
                        top: 6,
                        child: CircleAvatar(radius: 4, backgroundColor: AppColors.accent),
                      ),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

IconData maneuverIcon(ManeuverType t) => switch (t) {
      ManeuverType.left => Icons.turn_left_rounded,
      ManeuverType.right => Icons.turn_right_rounded,
      ManeuverType.slightLeft => Icons.turn_slight_left_rounded,
      ManeuverType.slightRight => Icons.turn_slight_right_rounded,
      ManeuverType.uTurn => Icons.u_turn_left_rounded,
      ManeuverType.lift => Icons.elevator_rounded,
      ManeuverType.stairs => Icons.stairs_rounded,
      ManeuverType.arrive => Icons.flag_rounded,
      _ => Icons.straight_rounded,
    };

/// Biển chỉ dẫn lớn ở đầu màn hình khi đang dẫn đường.
class ManeuverBanner extends StatelessWidget {
  const ManeuverBanner({super.key, required this.nav});
  final NavController nav;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = nav.next;
    if (m == null) return const SizedBox.shrink();
    final d = nav.distanceToNext;
    final then = nav.afterNext;
    return FloatCard(
      color: AppColors.primary,
      padding: EdgeInsets.zero,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
          child: Row(children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Container(
                key: ValueKey(m.type),
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
                child: Icon(maneuverIcon(m.type), color: Colors.white, size: 42),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  d < 3 ? 'Ngay bây giờ' : 'Sau ${formatMeters(d)}',
                  style: t.titleSmall?.copyWith(color: Colors.white70, fontWeight: FontWeight.w600),
                ),
                Text(
                  m.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15),
                ),
              ]),
            ),
          ]),
        ),
        if (then != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: const BoxDecoration(
              color: AppColors.primaryDeep,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Row(children: [
              Text('Tiếp theo  ', style: t.labelLarge?.copyWith(color: Colors.white60)),
              Icon(maneuverIcon(then.type), color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(then.text,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
      ]),
    );
  }
}

class RoomAvatar extends StatelessWidget {
  const RoomAvatar({super.key, required this.room, this.size = 52});
  final Room room;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = categoryOf(room.category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.color, Color.lerp(c.color, Colors.black, 0.25)!],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [BoxShadow(color: c.color.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Icon(c.icon, color: Colors.white, size: size * 0.5),
    );
  }
}

/// Thẻ xem trước điểm đến.
class DestinationCard extends StatelessWidget {
  const DestinationCard({
    super.key,
    required this.nav,
    required this.hasPosition,
    required this.onStart,
    required this.onLocate,
    required this.onSimulate,
  });
  final NavController nav;
  final bool hasPosition;
  final VoidCallback onStart;
  final VoidCallback onLocate;
  final VoidCallback onSimulate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final room = nav.destination!;
    final r = nav.route;
    final cat = categoryOf(room.category);
    return FloatCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          RoomAvatar(room: room),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(room.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.15)),
              const SizedBox(height: 2),
              Text('Tầng ${room.floor} · ${cat.label}', style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
          IconButton.filledTonal(onPressed: nav.cancel, icon: const Icon(Icons.close_rounded), tooltip: 'Đóng'),
        ]),
        const SizedBox(height: 14),
        if (r != null)
          Row(children: [
            _Stat(icon: Icons.schedule_rounded, value: formatEta(r.etaSec), label: 'thời gian'),
            _Stat(icon: Icons.directions_walk_rounded, value: formatMeters(r.walkMeters), label: 'đi bộ'),
            _Stat(
              icon: r.maneuvers.any((m) => m.type == ManeuverType.lift)
                  ? Icons.elevator_rounded
                  : r.maneuvers.any((m) => m.type == ManeuverType.stairs)
                      ? Icons.stairs_rounded
                      : Icons.layers_rounded,
              value: r.floors.length > 1 ? '${r.floors.length - 1} lần' : 'Cùng tầng',
              label: r.floors.length > 1 ? 'đổi tầng' : 'không đổi tầng',
            ),
          ])
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.sun.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.qr_code_scanner_rounded),
              const SizedBox(width: 10),
              Expanded(child: Text('Quét mã QR gần bạn (dán trên tường mỗi khoa) để ứng dụng biết bạn đang đứng ở đâu.', style: t.bodyMedium)),
            ]),
          ),
        const SizedBox(height: 6),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          secondary: const Icon(Icons.accessible_rounded),
          title: const Text('Tránh cầu thang bộ'),
          subtitle: const Text('Cho xe lăn, xe đẩy, người lớn tuổi'),
          value: nav.avoidStairs,
          onChanged: nav.setAvoidStairs,
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: hasPosition
                ? FilledButton.icon(
                    onPressed: r == null ? null : onStart,
                    icon: const Icon(Icons.navigation_rounded),
                    label: const Text('Bắt đầu chỉ đường'),
                  )
                : FilledButton.icon(
                    onPressed: onLocate,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('Xác định vị trí của tôi'),
                  ),
          ),
          if (r != null) ...[
            const SizedBox(width: 10),
            IconButton.outlined(
              onPressed: onSimulate,
              icon: const Icon(Icons.play_arrow_rounded),
              tooltip: 'Xem mô phỏng đường đi',
              style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
            ),
          ],
        ]),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value, label;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(height: 4),
          Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(label, style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

/// Thanh dưới khi đang dẫn đường.
class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.nav});
  final NavController nav;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final arrive = DateTime.now().add(Duration(seconds: nav.remainingSec.round()));
    String two(int x) => x.toString().padLeft(2, '0');
    return FloatCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(formatEta(nav.remainingSec),
                style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: const Color(0xFF2BA84A))),
            Text('${formatMeters(nav.remaining)} · đến lúc ${two(arrive.hour)}:${two(arrive.minute)}',
                style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
            Text(nav.destination?.name ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
          ]),
        ),
        IconButton.filledTonal(
          onPressed: () => nav.setVoice(!nav.voice),
          icon: Icon(nav.voice ? Icons.volume_up_rounded : Icons.volume_off_rounded),
          tooltip: 'Giọng nói',
          style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: nav.cancel,
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size(72, 52)),
          child: const Text('Thoát'),
        ),
      ]),
    );
  }
}

class ArrivedCard extends StatelessWidget {
  const ArrivedCard({super.key, required this.nav});
  final NavController nav;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FloatCard(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFF2BA84A), Color(0xFF1F7A37)]),
            ),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 46),
          ),
        ),
        const SizedBox(height: 12),
        Text('Bạn đã đến nơi', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(nav.destination?.name ?? '', textAlign: TextAlign.center, style: t.titleMedium),
        Text('Tầng ${nav.destination?.floor}', style: t.bodyMedium),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: nav.cancel, child: const Text('Xong'))),
      ]),
    );
  }
}

/// Dải lối tắt các dịch vụ hay dùng.
class QuickCategories extends StatelessWidget {
  const QuickCategories({super.key, required this.map, required this.onPick, required this.onScan});
  final HospitalMap map;
  final ValueChanged<Room> onPick;
  final VoidCallback onScan;

  static const _quick = ['emergency', 'reception', 'lab', 'imaging', 'pharmacy', 'payment', 'wc', 'food'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final items = [
      for (final c in _quick)
        if (map.rooms.any((r) => r.category == c)) c,
    ];
    return FloatCard(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Expanded(child: Text('Đi nhanh tới', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
            TextButton.icon(onPressed: onScan, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Quét QR')),
          ]),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 96,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final c = categoryOf(items[i]);
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _pick(context, items[i]),
                child: SizedBox(
                  width: 78,
                  child: Column(children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(color: c.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
                      child: Icon(c.icon, color: c.color, size: 28),
                    ),
                    const SizedBox(height: 6),
                    Text(c.label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  void _pick(BuildContext context, String cat) {
    final rooms = map.rooms.where((r) => r.category == cat).toList();
    if (rooms.length == 1) {
      onPick(rooms.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final r in rooms)
            ListTile(
              leading: RoomAvatar(room: r, size: 42),
              title: Text(r.name),
              subtitle: Text('Tầng ${r.floor}'),
              onTap: () {
                Navigator.pop(ctx);
                onPick(r);
              },
            ),
        ]),
      ),
    );
  }
}
