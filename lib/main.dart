import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/hospital_map.dart';
import 'navigation/nav_controller.dart';
import 'positioning/positioning_engine.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final map = await HospitalMap.loadAsset('assets/hospital_map.json');
  final engine = PositioningEngine(map);
  final nav = NavController(map, engine);
  runApp(HospitalNavApp(engine: engine, nav: nav));
  // Bật cảm biến sau khung hình đầu để mở app nhanh.
  WidgetsBinding.instance.addPostFrameCallback((_) => engine.start());
}

class HospitalNavApp extends StatelessWidget {
  const HospitalNavApp({super.key, required this.engine, required this.nav});
  final PositioningEngine engine;
  final NavController nav;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Chỉ đường bệnh viện',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: HomePage(engine: engine, nav: nav),
      );
}
