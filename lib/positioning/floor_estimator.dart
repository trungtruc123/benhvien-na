import 'dart:math' as math;

/// Xác định tầng bằng áp kế. Áp suất giảm ~0,12 hPa mỗi mét lên cao, nên một
/// tầng 4 m tương đương ~0,48 hPa – đủ rõ để nhận ra. Áp kế chỉ cho độ cao
/// TƯƠNG ĐỐI, vì vậy cần một mốc (quét QR, Wi‑Fi, hoặc người dùng chọn tầng).
class FloorEstimator {
  FloorEstimator({required this.floorHeightM, required this.minFloor, required this.maxFloor});

  final double floorHeightM;
  final int minFloor, maxFloor;

  double? pressure; // hPa đã lọc
  double? _refPressure;
  int? _refFloor;
  int? floor;
  double? _candidateFloat;
  DateTime? _candidateSince;

  bool get available => pressure != null;
  bool get anchored => _refFloor != null;

  /// Trả về tầng mới nếu vừa đổi tầng, ngược lại null.
  int? addPressure(double hPa, DateTime t) {
    pressure = pressure == null ? hPa : pressure! + 0.15 * (hPa - pressure!);
    if (_refFloor == null) return null;
    _refPressure ??= pressure; // mốc được đặt trước khi có số đo đầu tiên
    final rel = 44330.0 * (1 - math.pow(pressure! / _refPressure!, 0.1903));
    final ff = _refFloor! + rel / floorHeightM;
    final target = ff.round().clamp(minFloor, maxFloor).toInt();
    if (target != floor && (ff - floor!).abs() > 0.65) {
      // Chỉ đổi khi giữ ổn định 1,5 s (tránh nhiễu khi mở cửa, điều hoà…)
      if (_candidateFloat == null || (target - _candidateFloat!).abs() > 0.1) {
        _candidateFloat = target.toDouble();
        _candidateSince = t;
      } else if (t.difference(_candidateSince!) > const Duration(milliseconds: 1500)) {
        floor = target;
        _candidateFloat = null;
        return target;
      }
    } else {
      _candidateFloat = null;
    }
    return null;
  }

  /// Gắn mốc: đang ở tầng [f] với áp suất hiện tại.
  void anchor(int f) {
    floor = f;
    _refFloor = f;
    _refPressure = pressure;
    _candidateFloat = null;
  }

  /// Độ cao tương đối so với mốc (m), dùng cho màn hình chẩn đoán.
  double? get relativeAltitude {
    if (_refPressure == null || pressure == null) return null;
    return 44330.0 * (1 - math.pow(pressure! / _refPressure!, 0.1903));
  }
}
