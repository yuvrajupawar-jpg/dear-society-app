import 'package:flutter/material.dart';
import 'package:sms_autofill/sms_autofill.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'owner_home.dart';
import 'committee_home.dart';

/// Silent (OTP-less) login is OFF by default — the paid providers (Truecaller /
/// carrier SNA) are not used. The original one-tap OTP system is the default.
/// Flip on ONLY with a freely-available provider:  --dart-define=SILENT_LOGIN=true
const bool kSilentLoginEnabled = bool.fromEnvironment('SILENT_LOGIN', defaultValue: false);

/// One-tap login:
///  1) Phone Number Hint shows the SIM number(s) → user taps → we prefill it
///     (Android; iOS has no such API, so the user types once).
///  2) OTP is sent, then the SMS Retriever auto-reads the code and we verify —
///     no typing. Manual entry remains as a fallback everywhere.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with CodeAutoFill {
  final _api = ApiClient();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  bool _detecting = false;
  bool _silentTrying = false;
  String? _error;
  String? _devHint;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  /// Default: original one-tap OTP (prefill SIM number, auto-read OTP).
  /// Silent verification is attempted first ONLY if enabled with a free provider.
  Future<void> _init() async {
    await _tryPhoneHint();                 // prefill the SIM number for OTP
    if (kSilentLoginEnabled) {
      await _attemptSilent();              // opt-in, free providers only
    }
  }

  /// Attempt silent, OTP-less verification. Returns true if it logged in.
  Future<bool> _attemptSilent() async {
    setState(() => _silentTrying = true);
    try {
      final s = await _api.silentStart(_phone.text.trim());
      if (s['available'] == true) {
        final mode = s['mode'];
        String? role;
        if (mode == 'truecaller') {
          // TODO: invoke the Truecaller SDK to get an access token, then:
          // role = await _api.silentComplete({'mode': 'truecaller', 'token': tcToken});
        } else if (mode == 'sna') {
          // TODO: open s['authUrl'] OVER MOBILE DATA (provider SDK / cellular bind), then:
          // role = await _api.silentComplete({'mode': 'sna', 'sessionId': s['sessionId']});
        }
        if (role != null && mounted) { _goHome(role); return true; }
      }
    } catch (_) {/* fall back to OTP */}
    if (mounted) setState(() => _silentTrying = false);
    return false;
  }

  void _goHome(String role) {
    final home = (role == 'COMMITTEE' || role == 'ADMIN') ? const CommitteeHome() : const OwnerHome();
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => home));
  }

  /// Ask the OS for the SIM number(s). One tap fills the field — no permission,
  /// no typing. Silent no-op on iOS / when unavailable.
  Future<void> _tryPhoneHint() async {
    setState(() => _detecting = true);
    try {
      final hint = await SmsAutoFill().hint; // shows the device's phone-number picker
      if (hint != null && mounted) {
        _phone.text = _normalize(hint);
      }
    } catch (_) {/* not supported here — fall back to manual */}
    if (mounted) setState(() => _detecting = false);
  }

  /// Called by the CodeAutoFill mixin when the OTP SMS is auto-read.
  @override
  void codeUpdated() {
    if (code != null && code!.isNotEmpty) {
      _code.text = code!;
      if (code!.length == 6 && !_busy) _verify(); // auto-login
    }
  }

  Future<void> _requestOtp() async {
    setState(() { _busy = true; _error = null; });
    try {
      final res = await _api.requestOtp(_phone.text.trim());
      await SmsAutoFill().listenForCode(); // start auto-reading the OTP SMS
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

  String _normalize(String p) {
    var d = p.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length > 10) d = d.substring(d.length - 10); // keep last 10 digits
    return d;
  }

  @override
  void dispose() {
    cancel(); // stop SMS listener
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64, height: 64,
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFCBD0D8), width: 2),
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFFF7F8FA),
                  ),
                  child: const Center(child: Text('LOGO',
                      style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w800, fontSize: 10))),
                ),
              ),
              const SizedBox(height: 12),
              const Center(child: Text('Dear Society', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
              const Center(child: Text('Membership & Records', style: TextStyle(color: Brand.muted))),
              const SizedBox(height: 26),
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
                const SizedBox(height: 14),
                ElevatedButton(onPressed: _busy ? null : _requestOtp, child: Text(_busy ? '...' : 'Send OTP')),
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
                const SizedBox(height: 8),
                ElevatedButton(onPressed: _busy ? null : _verify, child: Text(_busy ? '...' : 'Verify & Continue')),
                TextButton(onPressed: _busy ? null : _requestOtp, child: const Text('Resend OTP')),
              ],
              if (_error != null) Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 18),
              const Center(child: Text('Your login is created from the society roster.\nTap your number, and the OTP fills itself.',
                  textAlign: TextAlign.center, style: TextStyle(color: Brand.muted, fontSize: 12))),
            ],
          ),
        ),
      ),
    );
  }
}
