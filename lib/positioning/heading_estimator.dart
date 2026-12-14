import 'dart:math' as math;

import '../models/hospital_map.dart';

/// Ước lượng hướng đi bằng cách kết hợp la bàn (từ kế + gia tốc kế, có bù
/// nghiêng) với con quay hồi chuyển (bộ lọc bù – complementary filter).
///
/// Con quay cho hướng mượt và không bị nhiễu từ trường do thép, máy chụp
/// X-quang…; la bàn kéo dần về hướng tuyệt đối để chống trôi. Khi độ lớn từ
/// trường bất thường, la bàn gần như bị bỏ qua.
class HeadingEstimator {
  final List<double> _g = [0, 0, 9.81];
  double? _headingDeg; // phương vị từ tính của đỉnh điện thoại
  DateTime? _lastGyro;
  double magStrength = 0;
  bool magDisturbed = false;

  double? get headingDeg => _headingDeg;

  void addAccel(double x, double y, double z) {
    const a = 0.1;
    _g[0] += a * (x - _g[0]);
    _g[1] += a * (y - _g[1]);
    _g[2] += a * (z - _g[2]);
  }

  void addMag(double mx, double my, double mz) {
    magStrength = math.sqrt(mx * mx + my * my + mz * mz);
    // Từ trường Trái Đất ~25–65 µT; ngoài khoảng này là có nhiễu cục bộ.
    magDisturbed = magStrength < 22 || magStrength > 70;

    final ax = _g[0], ay = _g[1], az = _g[2];
    // H = E × A (hướng Đông), M = A × H (hướng Bắc) – như SensorManager.getRotationMatrix.
    var hx = my * az - mz * ay, hy = mz * ax - mx * az, hz = mx * ay - my * ax;
    final normH = math.sqrt(hx * hx + hy * hy + hz * hz);
    if (normH < 0.1) return;
    hx /= normH;
    hy /= normH;
    hz /= normH;
    final normA = math.sqrt(ax * ax + ay * ay + az * az);
    final nax = ax / normA, nay = ay / normA, naz = az / normA;
    final myN = naz * hx - nax * hz;
    final az0 = radToDeg(math.atan2(hy, myN)); // phương vị trục y (đỉnh máy)
    final mag = (az0 + 360) % 360;

    if (_headingDeg == null) {
      _headingDeg = mag;
      return;
    }
    final gain = magDisturbed ? 0.002 : 0.03;
    _headingDeg = (_headingDeg! + gain * wrapDeg(mag - _headingDeg!) + 360) % 360;
  }

  void addGyro(double wx, double wy, double wz, DateTime t) {
    final last = _lastGyro;
    _lastGyro = t;
    if (last == null || _headingDeg == null) return;
    final dt = t.difference(last).inMicroseconds / 1e6;
    if (dt <= 0 || dt > 0.2) return;
    final ax = _g[0], ay = _g[1], az = _g[2];
    final n = math.sqrt(ax * ax + ay * ay + az * az);
    if (n < 1) return;
    // Tốc độ quay quanh trục thẳng đứng (hướng lên). Quay ngược chiều kim
    // đồng hồ (nhìn từ trên) làm phương vị giảm.
    final yawRate = (wx * ax + wy * ay + wz * az) / n;
    _headingDeg = (_headingDeg! - radToDeg(yawRate) * dt + 360) % 360;
  }
}
