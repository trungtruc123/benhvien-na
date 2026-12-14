import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/hospital_map.dart';
import 'theme.dart';

/// Đọc nội dung mã QR định vị. Chấp nhận:
///   BVNAV:<room-id>           (mã do tools/make_qr_codes.py sinh)
///   https://...#tu-<room-id>  (liên kết của bản web demo)
Room? parseLocationCode(HospitalMap map, String raw) {
  final s = raw.trim();
  String? id;
  if (s.toUpperCase().startsWith('BVNAV:')) id = s.substring(6);
  final m = RegExp(r'#tu-([a-z0-9-]+)').firstMatch(s);
  if (m != null) id = m.group(1);
  if (id == null) return null;
  return map.roomById[id.trim()];
}

class QrPage extends StatefulWidget {
  const QrPage({super.key, required this.map});
  final HospitalMap map;
  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  final _ctrl = MobileScannerController(detectionSpeed: DetectionSpeed.normal);
  bool _done = false;
  String? _msg;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture cap) {
    if (_done) return;
    for (final b in cap.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final room = parseLocationCode(widget.map, raw);
      if (room != null) {
        _done = true;
        Navigator.pop(context, room);
        return;
      }
      setState(() => _msg = 'Mã này không phải mã vị trí của bệnh viện');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(child: MobileScanner(controller: _ctrl, onDetect: _onDetect)),
        Positioned.fill(child: CustomPaint(painter: _FramePainter())),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              const Spacer(),
              IconButton.filledTonal(onPressed: _ctrl.toggleTorch, icon: const Icon(Icons.flashlight_on_rounded)),
            ]),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.qr_code_2_rounded, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('Quét mã “Bạn đang ở đây”',
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Colors.black87)),
                    Text(_msg ?? 'Mã được dán cạnh cửa mỗi khoa, sảnh thang máy và lối vào.',
                        style: t.bodyMedium?.copyWith(color: _msg == null ? Colors.black54 : AppColors.accent)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.68;
    final r = Rect.fromCenter(center: size.center(const Offset(0, -40)), width: side, height: side);
    final hole = RRect.fromRectAndRadius(r, const Radius.circular(28));
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(hole)),
      Paint()..color = Colors.black54,
    );
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 38.0;
    for (final (c, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(c + Offset(0, dy * 22), c + Offset(0, dy * (22 + l)), p);
      canvas.drawLine(c + Offset(dx * 22, 0), c + Offset(dx * (22 + l), 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
