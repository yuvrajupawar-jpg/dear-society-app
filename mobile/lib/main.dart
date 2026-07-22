import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'screens/login_screen.dart';

void main() => runApp(const DearSocietyApp());

class DearSocietyApp extends StatelessWidget {
  const DearSocietyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dear Society',
      debugShowCheckedModeBanner: false,
      theme: Brand.theme(),
      home: const LoginScreen(),
    );
  }
}
