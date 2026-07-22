import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Registers (P4). One tap generates Form I / Form J / Nomination register PDFs.
class RegistersScreen extends StatefulWidget {
  const RegistersScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<RegistersScreen> createState() => _RegistersScreenState();
}

class _RegistersScreenState extends State<RegistersScreen> {
  final _api = ApiClient();
  bool _busy = false;
  List<dynamic> _results = [];
  String? _error;

  Future<void> _generate() async {
    setState(() { _busy = true; _error = null; });
    try {
      _results = await _api.generateRegisters(widget.societyId);
    } catch (e) {
      _error = e.toString();
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(
        color: const Color(0xFFE4F0E2),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Auto-generate all registers',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const Text('Form I · Form J · Nomination — print, bind, seal & sign.',
                style: TextStyle(color: Brand.muted, fontSize: 12)),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              icon: _busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.settings),
              label: Text(_busy ? 'Generating…' : 'Generate'),
              onPressed: _busy ? null : _generate,
            ),
          ]),
        ),
      ),
      if (_error != null) Padding(
        padding: const EdgeInsets.all(8),
        child: Text(_error!, style: const TextStyle(color: Colors.red)),
      ),
      ..._results.map((r) => Card(
            child: ListTile(
              leading: const Icon(Icons.menu_book, color: Brand.amberDark),
              title: Text('${r['type']} register'),
              subtitle: const Text('Tap to open the PDF'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => _open(r['url']),
            ),
          )),
    ]);
  }
}
