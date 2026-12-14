import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/hospital_map.dart';
import '../positioning/positioning_engine.dart';
import 'theme.dart';
import 'widgets/map_view.dart';
import 'widgets/panels.dart';

/// Chế độ khảo sát dành cho kỹ thuật viên: đứng tại một điểm, chạm vị trí đó
/// trên bản đồ rồi bấm "Ghi mẫu". Lặp lại mỗi 3–5 m dọc hành lang ở mọi tầng.
class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key, required this.engine});
  final PositioningEngine engine;
  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  int floor = 1;
  Offset? point;
  bool busy = false;

  HospitalMap get map => widget.engine.map;

  @override
  void initState() {
    super.initState();
    floor = widget.engine.position?.floor ?? map.floors.first.level;
  }

  Future<void> _record() async {
    final p = point;
    if (p == null) return;
    setState(() => busy = true);
    final n = await widget.engine.recordFingerprint(floor, p);
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(n == 0 ? 'Không thu được sóng Wi‑Fi nào. Kiểm tra quyền vị trí.' : 'Đã ghi $n điểm phát Wi‑Fi tại vị trí này'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = widget.engine;
    return ListenableBuilder(
      listenable: e,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Khảo sát Wi‑Fi'),
          actions: [
            IconButton(
              tooltip: 'Sao chép dữ liệu JSON',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: e.exportSurvey()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Đã sao chép. Dán vào assets/wifi_fingerprints.json để dùng cho mọi máy.'),
                  ));
                }
              },
            ),
            IconButton(
              tooltip: 'Xoá dữ liệu khảo sát trên máy này',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Xoá dữ liệu khảo sát?'),
                    content: Text('${e.surveyed.length} mẫu đã ghi trên máy này sẽ bị xoá.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Xoá')),
                    ],
                  ),
                );
                if (ok == true) await e.clearSurvey();
              },
            ),
          ],
        ),
        body: Stack(children: [
          Positioned.fill(
            child: MapView(
              map: map,
              floor: floor,
              markers: [
                for (final f in e.wifi.db) (f.floor, f.pos),
                if (point != null) (floor, point!),
              ],
              onTapPoint: (p) => setState(() => point = map.snap(floor, p)?.point ?? p),
              padding: const EdgeInsets.only(right: 70, bottom: 200),
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: FloorSwitcher(
              floors: map.floors,
              current: floor,
              onChanged: (f) => setState(() {
                floor = f;
                point = null;
              }),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              child: FloatCard(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${e.wifi.db.length} mẫu (${e.surveyed.length} ghi trên máy này)',
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    !e.wifiSupported
                        ? 'Máy này không quét được Wi‑Fi (iOS hoặc thiếu quyền vị trí). Hãy khảo sát bằng điện thoại Android.'
                        : point == null
                            ? 'Đứng yên, chạm vào đúng chỗ bạn đứng trên bản đồ.'
                            : 'Giữ máy ngang ngực, đứng yên ~10 giây khi ghi.',
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Áp kế: ${e.floors.pressure?.toStringAsFixed(2) ?? '—'} hPa · Từ trường: ${e.heading.magStrength.toStringAsFixed(0)} µT'
                    '${e.heading.magDisturbed ? ' (nhiễu)' : ''} · Bước: ${e.steps.count}',
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: point == null || busy || !e.wifiSupported ? null : _record,
                      style: FilledButton.styleFrom(backgroundColor: AppColors.mint),
                      icon: busy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : const Icon(Icons.wifi_find_rounded),
                      label: Text(busy ? 'Đang ghi (3 lần quét)…' : 'Ghi mẫu tại điểm này'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
