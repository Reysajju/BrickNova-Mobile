import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ads/ad_manager.dart';
import 'ui/game_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // Initialize Mobile Ads asynchronously so app launch stays instant.
  AdManager.instance.init();
  runApp(const BlockCrushApp());
}

class BlockCrushApp extends StatelessWidget {
  const BlockCrushApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Block Crush',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF130A05),
      ),
      home: const Scaffold(
        backgroundColor: Color(0xFF130A05),
        body: GameScreen(),
      ),
    );
  }
}
