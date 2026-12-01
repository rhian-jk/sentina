import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'models/equipment.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://lzhfeqlmqczzwjaitivb.supabase.co',
    publishableKey: 'sb_publishable_8Vh-qNZxZpcJW4yInjx0eQ_RCtrqlUd',
  );
  await syncLabsAndEquipmentFromSupabase(Supabase.instance.client);
  runApp(SentinaApp());
}
final supabase=Supabase.instance.client;

class SentinaApp extends StatelessWidget {
  const SentinaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SENTINA - Laboratory Equipment Borrowing System',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: const LoginScreen(),
    );
  }
}