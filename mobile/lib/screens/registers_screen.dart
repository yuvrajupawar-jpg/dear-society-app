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

  static const _sheets = [
    ['Form J', 'List of Members — Rule 33', Icons.list_alt_rounded],
    ['Form I', 'Register of Members — Rule 32 · s.38', Icons.menu_book_rounded],
    ['Share Certificate Register', 'Per-wing numbering + सही column', Icons.workspace_premium_rounded],
    ['Nomination Register', 'Rules 106C-8 / 9', Icons.family_restroom_rounded],
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      AppCard(
        gradient: Brand.inkGradient,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.description_rounded, color: Brand.amber, size: 22),
            const SizedBox(width: 8),
            const Text('Statutory registers', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
          const SizedBox(height: 6),
          Text('One Excel workbook with every register, built from all flats. '
              'Renders Marathi & Hindi correctly — print, bind, seal & sign.',
              style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12.5, height: 1.35)),
        ]),
      ),
      const SizedBox(height: 12),
      ..._sheets.map((s) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              padding: const EdgeInsets.all(13),
              child: Row(children: [
                IconChip(s[2] as IconData, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s[0] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  Text(s[1] as String, style: const TextStyle(color: Brand.muted, fontSize: 12)),
                ])),
              ]),
            ),
          )),
      const SizedBox(height: 6),
      GradientButton(
        label: 'Generate Excel workbook',
        icon: Icons.table_view_rounded,
        loading: _busy,
        onPressed: _generate,
      ),
      if (_error != null) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(_error!, style: const TextStyle(color: Brand.coral)),
      ),
      ..._results.map((r) => Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppCard(
              onTap: () => _open(r['url']),
              color: Brand.greenTint,
              border: Border.all(color: const Color(0xFFBFE6CF)),
              child: Row(children: [
                IconChip(Icons.download_rounded, color: Brand.green, tint: Colors.white, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r['type']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  const Text('Tap to download the workbook', style: TextStyle(color: Brand.muted, fontSize: 12)),
                ])),
                const Icon(Icons.open_in_new_rounded, color: Brand.green),
              ]),
            ),
          )),
    ]);
  }
}
