import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sms_autofill/sms_autofill.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'owner_home.dart';
import 'committee_home.dart';

/// Silent (OTP-less) login is OFF by default. The original one-tap OTP is the
/// default for MEMBERS. TEAM/committee use User ID + Password.
const bool kSilentLoginEnabled = bool.fromEnvironment('SILENT_LOGIN', defaultValue: false);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with CodeAutoFill {
  final _api = ApiClient();

  // 'member' = flat owners (phone + OTP) · 'team' = committee/manager/admin (ID + password)
  // Web is team-only: members use the mobile app, so on web we default to (and lock) Team.
  String _mode = kIsWeb ? 'team' : 'member';

  // Member (OTP) state
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _otpSent = false;
  bool _detecting = false;
  bool _silentTrying = false;
  String? _devHint;

  // Team (password) state
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    await _tryPhoneHint();
    if (kSilentLoginEnabled) await _attemptSilent();
  }

  Future<bool> _attemptSilent() async {
    setState(() => _silentTrying = true);
    try {
      final s = await _api.silentStart(_phone.text.trim());
      if (s['available'] == true) {
        final mode = s['mode'];
        String? role;
        if (mode == 'truecaller') {
          // TODO: Truecaller SDK token -> _api.silentComplete(...)
        } else if (mode == 'sna') {
          // TODO: open s['authUrl'] over mobile data -> _api.silentComplete(...)
        }
        if (role != null && mounted) { _goHome(role); return true; }
      }
    } catch (_) {/* fall back to OTP */}
    if (mounted) setState(() => _silentTrying = false);
    return false;
  }

  void _goHome(String role) {
    final home = (role == 'COMMITTEE' || role == 'ADMIN' || role == 'STAFF')
        ? const CommitteeHome()
        : const OwnerHome();
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => home));
  }

  Future<void> _tryPhoneHint() async {
    setState(() => _detecting = true);
    try {
      final hint = await SmsAutoFill().hint;
      if (hint != null && mounted) _phone.text = _normalize(hint);
    } catch (_) {/* not supported here */}
    if (mounted) setState(() => _detecting = false);
  }

  @override
  void codeUpdated() {
    if (code != null && code!.isNotEmpty) {
      _code.text = code!;
      if (code!.length == 6 && !_busy) _verify();
    }
  }

  Future<void> _requestOtp() async {
    setState(() { _busy = true; _error = null; });
    try {
      final res = await _api.requestOtp(_phone.text.trim());
      try { await SmsAutoFill().listenForCode(); } catch (_) {/* web/iOS */}
      setState(() {
        _otpSent = true;
        _devHint = res['devCode'] != null ? 'Dev OTP: ${res['devCode']}' : null;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() { _busy = true; _error = null; });
    try {
      final role = await _api.verifyOtp(_phone.text.trim(), _code.text.trim());
      if (!mounted) return;
      _goHome(role);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  // ---- Team login ----
  Future<void> _teamLogin() async {
    setState(() { _busy = true; _error = null; });
    try {
      final role = await _api.loginPassword(_username.text.trim(), _password.text);
      if (!mounted) return;
      _goHome(role);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _username.text.trim());
    final go = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Forgot password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Enter your team User ID or email. We’ll send a reset link to your registered email.',
              style: TextStyle(fontSize: 13, color: Brand.muted)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'User ID or email')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Send link')),
        ],
      ),
    );
    if (go != true || ctrl.text.trim().isEmpty) return;
    try {
      final msg = await _api.forgotPassword(ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _normalize(String p) {
    var d = p.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length > 10) d = d.substring(d.length - 10);
    return d;
  }

  @override
  void dispose() {
    cancel();
    _phone.dispose(); _code.dispose(); _username.dispose(); _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFDF6E9), Brand.bg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        width: 76, height: 76,
                        decoration: BoxDecoration(
                          gradient: Brand.amberGradient,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: Brand.glowShadow,
                        ),
                        child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 40),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Center(child: Text('Dear Society',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Brand.ink, letterSpacing: -0.5))),
                    const SizedBox(height: 4),
                    const Center(child: Text('Membership & Records',
                        style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600, fontSize: 14))),
                    const SizedBox(height: 26),
                    AppCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Member/Team toggle — hidden on web (web is team-only).
                          if (!kIsWeb) ...[_modeToggle(), const SizedBox(height: 20)],
                          if (_mode == 'member') ..._memberForm() else ..._teamForm(),
                          if (_error != null) Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Brand.coralTint,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(children: [
                                const Icon(Icons.error_outline, color: Brand.coral, size: 18),
                                const SizedBox(width: 8),
                                Expanded(child: Text(_friendlyError(_error!),
                                    style: const TextStyle(color: Brand.coral, fontSize: 12.5, fontWeight: FontWeight.w600))),
                              ]),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _friendlyError(String raw) {
    final e = raw.toLowerCase();
    if (e.contains('401') || e.contains('unauthorized') || e.contains('invalid')) {
      return 'Incorrect User ID or password. Please try again.';
    }
    if (e.contains('failed to fetch') || e.contains('socket') || e.contains('timed out')) {
      return 'Can’t reach the server. Check your connection and try again.';
    }
    return raw.replaceAll('Exception: ', '');
  }

  Widget _modeToggle() => Container(
        decoration: BoxDecoration(
          color: const Color(0xFFEDEFF3),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(4),
        child: Row(children: [
          _tab('Member', 'member'),
          _tab('Team', 'team'),
        ]),
      );

  Widget _tab(String label, String value) {
    final sel = _mode == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() { _mode = value; _error = null; }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: sel ? [const BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))] : null,
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Brand.ink : Brand.muted)),
        ),
      ),
    );
  }

  // ---- Member (phone + OTP) ----
  List<Widget> _memberForm() {
    return [
      if (_silentTrying)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 8),
            Text('Verifying your number…', style: TextStyle(color: Brand.muted, fontSize: 12)),
          ]),
        ),
      if (!_otpSent) ...[
        Row(children: [
          const Text('Your registered mobile', style: TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          if (_detecting) const Text('detecting…', style: TextStyle(fontSize: 11, color: Brand.muted)),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            hintText: '10-digit mobile',
            suffixIcon: IconButton(
              tooltip: 'Detect SIM number',
              icon: const Icon(Icons.sim_card_outlined),
              onPressed: _tryPhoneHint,
            ),
          ),
        ),
        const SizedBox(height: 16),
        GradientButton(label: 'Send OTP', icon: Icons.sms_outlined, loading: _busy, onPressed: _requestOtp),
      ] else ...[
        const Text('OTP (auto-read on this device)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(hintText: '6-digit code'),
        ),
        if (_devHint != null) Text(_devHint!, style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        GradientButton(label: 'Verify & Continue', icon: Icons.check_rounded, loading: _busy, onPressed: _verify),
        const SizedBox(height: 4),
        TextButton(onPressed: _busy ? null : _requestOtp, child: const Text('Resend OTP')),
      ],
      const SizedBox(height: 14),
      const Center(child: Text('Members: your login is created from the society roster.\nTap your number, and the OTP fills itself.',
          textAlign: TextAlign.center, style: TextStyle(color: Brand.muted, fontSize: 12))),
    ];
  }

  // ---- Team (User ID + Password) ----
  List<Widget> _teamForm() {
    return [
      const Text('Team User ID', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      TextField(
        controller: _username,
        autofillHints: const [AutofillHints.username],
        decoration: const InputDecoration(hintText: 'e.g. admin'),
      ),
      const SizedBox(height: 14),
      const Text('Password', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      TextField(
        controller: _password,
        obscureText: !_showPassword,
        autofillHints: const [AutofillHints.password],
        onSubmitted: (_) => _busy ? null : _teamLogin(),
        decoration: InputDecoration(
          hintText: 'Your password',
          suffixIcon: IconButton(
            tooltip: _showPassword ? 'Hide password' : 'Show password',
            icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _showPassword = !_showPassword),
          ),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(onPressed: _busy ? null : _forgotPassword, child: const Text('Forgot password?')),
      ),
      const SizedBox(height: 8),
      GradientButton(label: 'Log in', icon: Icons.login_rounded, loading: _busy, onPressed: _teamLogin),
      const SizedBox(height: 16),
      Center(child: Text(
          kIsWeb
              ? 'For committee, office staff & legal team.\nSociety members use the mobile app to sign in.'
              : 'For committee, managers & legal team.\nMembers: switch to the “Member” tab and log in with your mobile.',
          textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted, fontSize: 12.5, height: 1.4))),
    ];
  }
}
