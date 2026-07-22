import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/reset_password_screen.dart';

void main() => runApp(const DearSocietyApp());

class DearSocietyApp extends StatelessWidget {
  const DearSocietyApp({super.key});
  @override
  Widget build(BuildContext context) {
    // If opened from a password-reset link (.../reset?token=...), go straight there.
    final token = Uri.base.queryParameters['token'];
    final isReset = token != null && (Uri.base.path.contains('reset') || Uri.base.fragment.contains('reset') || token.isNotEmpty);
    return MaterialApp(
      title: 'Dear Society',
      debugShowCheckedModeBanner: false,
      theme: Brand.theme(),
      home: isReset ? ResetPasswordScreen(token: token) : const LoginScreen(),
    );
  }
}
