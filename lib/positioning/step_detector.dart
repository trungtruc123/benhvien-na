import 'dart:math' as math;

/// Phát hiện bước chân từ gia tốc kế (có trọng lực, m/s²) và ước lượng độ dài
/// bước theo công thức Weinberg: L = K · (aMax − aMin)^(1/4).
class StepDetector {
  StepDetector({this.k = 0.45, this.onStep});

  /// Hệ số Weinberg; tự hiệu chỉnh được qua [calibrate].
  double k;
  void Function(double lengthM, DateTime t)? onStep;

  double _smooth = 9.81;
  double _max = -1e9, _min = 1e9;
  bool _rising = false;
  DateTime? _lastStep;
  int count = 0;

  static const _peakThreshold = 10.6; // ~ g + 0.8
  static const _valleyThreshold = 9.2;
  static const _minInterval = Duration(milliseconds: 280);
  static const _maxInterval = Duration(milliseconds: 2000);

  void add(double x, double y, double z, DateTime t) {
    final mag = math.sqrt(x * x + y * y + z * z);
    _smooth += 0.25 * (mag - _smooth); // lọc thông thấp ~ 4 Hz ở 50 Hz
    _max = math.max(_max, _smooth);
    _min = math.min(_min, _smooth);

    if (!_rising && _smooth < _valleyThreshold) {
      _rising = true; // đã qua đáy, chờ đỉnh kế tiếp
    }
    if (_rising && _smooth > _peakThreshold) {
      final last = _lastStep;
      final dt = last == null ? _maxInterval : t.difference(last);
      if (dt >= _minInterval) {
        final range = (_max - _min).clamp(0.5, 12.0);
        final len = (k * math.pow(range, 0.25)).clamp(0.35, 0.95).toDouble();
        _lastStep = t;
        count++;
        onStep?.call(len, t);
      }
      _rising = false;
      _max = _smooth;
      _min = _smooth;
    }
  }

  /// Hiệu chỉnh K khi biết quãng đường thật đã đi với [steps] bước.
  void calibrate(double trueMeters, double estimatedMeters) {
    if (estimatedMeters < 5) return;
    k = (k * trueMeters / estimatedMeters).clamp(0.3, 0.7);
  }

  bool get isWalking =>
      _lastStep != null && DateTime.now().difference(_lastStep!) < const Duration(seconds: 2);
}
