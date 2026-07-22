import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Reports (P5). Combine filters, see the summary + rows, export to Excel.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _api = ApiClient();
  final Map<String, dynamic> _filters = {};
  Map<String, dynamic>? _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      _data = await _api.reportsQuery(widget.societyId, _filters);
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  void _toggle(String key, dynamic value) {
    setState(() {
      if (_filters[key] == value) {
        _filters.remove(key);
      } else {
        _filters[key] = value;
      }
    });
    _run();
  }

  Future<void> _export() async {
    try {
      final url = await _api.reportsExport(widget.societyId, _filters);
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _data?['summary'] ?? {};
    final rows = (_data?['rows'] as List?) ?? [];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(10),
        child: Wrap(spacing: 7, runSpacing: 4, children: [
          _chip('Members', 'status', 'MEMBER'),
          _chip('Pending', 'status', 'PENDING'),
          _chip('Non-members', 'status', 'NON_MEMBER'),
          _chip('Docs pending', 'docsPending', true),
          _chip('No nomination', 'hasNomination', false),
          _chip('Has certificate', 'hasCertificate', true),
          _chip('Not activated', 'activation', 'INVITED'),
        ]),
      ),
      if (_data != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Text('${s['total'] ?? 0} rows', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            TextButton.icon(onPressed: _export, icon: const Icon(Icons.download), label: const Text('Export Excel')),
          ]),
        ),
      if (_busy) const LinearProgressIndicator(),
      Expanded(
        child: rows.isEmpty
            ? const Center(child: Text('No matching rows', style: TextStyle(color: Brand.muted)))
            : ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final r = rows[i];
                  return ListTile(
                    dense: true,
                    title: Text('${r['wing']}/${r['flatNo']} · ${r['owner']}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    subtitle: Text('${r['status']}'
                        '${r['caseType'] != '' ? ' · ${r['caseType']}' : ''}'
                        '${r['hasCertificate'] == true ? ' · cert' : ''}'),
                    trailing: Text(r['activation'] ?? '', style: const TextStyle(fontSize: 11, color: Brand.muted)),
                  );
                },
              ),
      ),
    ]);
  }

  Widget _chip(String label, String key, dynamic value) => FilterChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: _filters[key] == value,
        onSelected: (_) => _toggle(key, value),
      );
}
