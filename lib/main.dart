import 'package:flutter/material.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const SentinaApp());
}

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