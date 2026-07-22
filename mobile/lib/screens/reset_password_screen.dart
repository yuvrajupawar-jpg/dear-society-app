import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';

/// Opened from the password-reset email link (`.../reset?token=...`).
/// Lets a team member set a new password. The token can also be pasted manually.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.token});
  final String? token;
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _api = ApiClient();
  late final TextEditingController _token;
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _token = TextEditingController(text: widget.token ?? '');
  }

  @override
  void dispose() {
    _token.dispose(); _pw.dispose(); _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pw.text.length < 8) { setState(() => _error = 'Password must be at least 8 characters'); return; }
    if (_pw.text != _confirm.text) { setState(() => _error = 'Passwords do not match'); return; }
    if (_token.text.trim().isEmpty) { setState(() => _error = 'Missing reset token'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await _api.resetPassword(_token.text.trim(), _pw.text);
      setState(() => _done = true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  void _toLogin() =>
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: _done ? _success() : _form(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _success() => Column(children: [
        const SizedBox(height: 40),
        const Icon(Icons.check_circle, color: Brand.green, size: 56),
        const SizedBox(height: 12),
        const Text('Password updated', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('You can now log in with your new password.',
            textAlign: TextAlign.center, style: TextStyle(color: Brand.muted)),
        const SizedBox(height: 18),
        ElevatedButton(onPressed: _toLogin, child: const Text('Go to login')),
      ]);

  Widget _form() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        const Text('Set a new password', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('For your Dear Society team account.', style: TextStyle(color: Brand.muted)),
        const SizedBox(height: 18),
        if (widget.token == null) ...[
          const Text('Reset token', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(controller: _token, decoration: const InputDecoration(hintText: 'Paste the token from your email')),
          const SizedBox(height: 14),
        ],
        const Text('New password', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _pw,
          obscureText: !_show,
          decoration: InputDecoration(
            hintText: 'At least 8 characters',
            suffixIcon: IconButton(
              icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _show = !_show),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text('Confirm password', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(controller: _confirm, obscureText: !_show,
            onSubmitted: (_) => _busy ? null : _submit(),
            decoration: const InputDecoration(hintText: 'Re-enter password')),
        if (_error != null) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_error!, style: const TextStyle(color: Colors.red)),
        ),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: _busy ? null : _submit, child: Text(_busy ? '...' : 'Update password')),
        TextButton(onPressed: _toLogin, child: const Text('Back to login')),
      ]);
}
