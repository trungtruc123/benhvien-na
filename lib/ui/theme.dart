import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary = Color(0xFF0B4F6C); // xanh y tế đậm
  static const primaryDeep = Color(0xFF063447);
  static const accent = Color(0xFFE5383B); // đỏ lộ trình / cấp cứu
  static const user = Color(0xFF1E88E5); // chấm xanh vị trí
  static const mint = Color(0xFF2EC4B6);
  static const sun = Color(0xFFFFB703);
}

class Category {
  const Category(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

const categories = <String, Category>{
  'emergency': Category('Cấp cứu', Icons.emergency_rounded, Color(0xFFE5383B)),
  'reception': Category('Tiếp đón', Icons.how_to_reg_rounded, Color(0xFF0B4F6C)),
  'clinic': Category('Phòng khám', Icons.medical_services_rounded, Color(0xFF2A9D8F)),
  'lab': Category('Xét nghiệm', Icons.biotech_rounded, Color(0xFF7B61FF)),
  'imaging': Category('Chẩn đoán hình ảnh', Icons.monitor_heart_rounded, Color(0xFF3A86FF)),
  'pharmacy': Category('Nhà thuốc', Icons.medication_rounded, Color(0xFF06A77D)),
  'payment': Category('Thu ngân', Icons.payments_rounded, Color(0xFFF4A261)),
  'surgery': Category('Phẫu thuật – Hồi sức', Icons.local_hospital_rounded, Color(0xFFD62828)),
  'wc': Category('Nhà vệ sinh', Icons.wc_rounded, Color(0xFF6C757D)),
  'food': Category('Căng tin', Icons.restaurant_rounded, Color(0xFFE76F51)),
  'admin': Category('Hành chính', Icons.badge_rounded, Color(0xFF577590)),
  'entrance': Category('Lối vào', Icons.door_front_door_rounded, Color(0xFF0B4F6C)),
  'lift': Category('Thang máy', Icons.elevator_rounded, Color(0xFF495057)),
  'stairs': Category('Cầu thang', Icons.stairs_rounded, Color(0xFF495057)),
};

Category categoryOf(String c) => categories[c] ?? categories['clinic']!;

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: b,
    primary: dark ? const Color(0xFF7CC6E4) : AppColors.primary,
    secondary: AppColors.accent,
    surface: dark ? const Color(0xFF0E1D24) : Colors.white,
  );
  final text = GoogleFonts.beVietnamProTextTheme(ThemeData(brightness: b).textTheme);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: dark ? const Color(0xFF08151B) : const Color(0xFFEFF5F7),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(56, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
  );
}
