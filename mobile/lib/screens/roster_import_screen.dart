import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Roster import (P1). Committee picks the fixed-format xlsx/csv and uploads it;
/// the backend converts each row into a Unit + owner Person + owner login.
class RosterImportScreen extends StatefulWidget {
  const RosterImportScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<RosterImportScreen> createState() => _RosterImportScreenState();
}

class _RosterImportScreenState extends State<RosterImportScreen> {
  final _api = ApiClient();
  bool _busy = false;
  Map<String, dynamic>? _result;
  String? _error;
  String? _fileName;

  Future<void> _pickAndUpload() async {
    setState(() { _error = null; _result = null; });
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final f = picked.files.first;
    if (f.bytes == null) {
      setState(() => _error = 'Could not read file bytes');
      return;
    }
    setState(() { _busy = true; _fileName = f.name; });
    try {
      final res = await _api.importRoster(widget.societyId, f.bytes!, f.name);
      setState(() => _result = res);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import Roster')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Upload your office member list (xlsx): one sheet per wing with '
              'Building No., Flat No., Name1–Name4, Byelaws Sign. If it has a "Form Responses" '
              'sheet, mobile & email are matched to each flat automatically.',
              style: TextStyle(color: Brand.muted)),
          const SizedBox(height: 16),
          InkWell(
            onTap: _busy ? null : _pickAndUpload,
            child: DottedBox(
              child: Column(children: [
                const Icon(Icons.upload_file, size: 30, color: Brand.amberDark),
                const SizedBox(height: 6),
                Text(_fileName ?? 'Choose file & upload',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.amberDark)),
                const SizedBox(height: 4),
                const Text('xlsx / xls / csv', style: TextStyle(color: Brand.muted, fontSize: 12)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (_busy) const Center(child: CircularProgressIndicator()),
          if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
          if (_result != null) _resultCard(_result!),
        ]),
      ),
    );
  }

  Widget _resultCard(Map<String, dynamic> r) {
    final errors = (r['errors'] as List?) ?? [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: const [
            Icon(Icons.check_circle, color: Brand.green),
            SizedBox(width: 8),
            Text('Roster imported', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
          const SizedBox(height: 8),
          Text('Flats imported: ${r['flats'] ?? r['totalRows']}'),
          Text('Member logins created: ${r['created']}'),
          Text('Joint-owner flats: ${r['jointOwners'] ?? 0}'),
          Text('Bye-laws signed: ${r['byelawsSigned'] ?? 0}'),
          Text('Warnings: ${errors.length}',
              style: TextStyle(color: errors.isEmpty ? Brand.green : Brand.amberDark)),
          if (errors.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...errors.take(5).map((e) => Text('• Row ${e['row']}: ${e['reason']}',
                style: const TextStyle(fontSize: 12, color: Brand.muted))),
          ],
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Done — refresh members'),
          ),
        ]),
      ),
    );
  }
}

class DottedBox extends StatelessWidget {
  const DottedBox({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDF6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.amber, width: 2),
        ),
        child: child,
      );
}
