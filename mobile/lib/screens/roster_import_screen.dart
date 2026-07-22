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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Format hint
          AppCard(
            color: Brand.amberTint,
            border: Border.all(color: const Color(0xFFF3E2BC)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: const [
              Icon(Icons.info_outline_rounded, color: Brand.amberDeep, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Upload your office member list (xlsx): one sheet per wing with Building No., '
                  'Flat No., Name1–Name4 and Byelaws Sign. A “Form Responses” sheet, if present, '
                  'auto-matches mobile & email to each flat.',
                  style: TextStyle(color: Color(0xFF7A5A12), fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          // Dropzone
          _Dropzone(fileName: _fileName, busy: _busy, onTap: _busy ? null : _pickAndUpload),
          const SizedBox(height: 16),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
                SizedBox(width: 10),
                Text('Importing…', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600)),
              ]),
            ),
          if (_error != null)
            AppCard(
              color: Brand.coralTint,
              border: Border.all(color: const Color(0xFFF6CFCC)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.error_outline_rounded, color: Brand.coral, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(_error!, style: const TextStyle(color: Brand.coral, fontSize: 12.5, fontWeight: FontWeight.w600))),
              ]),
            ),
          if (_result != null) _resultCard(_result!),
        ],
      ),
    );
  }

  Widget _resultCard(Map<String, dynamic> r) {
    final errors = (r['errors'] as List?) ?? [];
    final flats = '${r['flats'] ?? r['totalRows'] ?? 0}';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconChip(Icons.check_circle_rounded, color: Brand.green, tint: Brand.greenTint),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Roster imported', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Brand.ink)),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _miniStat(flats, 'Flats', Brand.blue, Brand.blueTint)),
          const SizedBox(width: 10),
          Expanded(child: _miniStat('${r['created'] ?? 0}', 'Logins', Brand.green, Brand.greenTint)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _miniStat('${r['jointOwners'] ?? 0}', 'Joint owners', Brand.amberDeep, Brand.amberTint)),
          const SizedBox(width: 10),
          Expanded(child: _miniStat('${r['byelawsSigned'] ?? 0}', 'Bye-laws signed', Brand.ink, const Color(0xFFEDEFF3))),
        ]),
        if (errors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('${errors.length} warning${errors.length == 1 ? '' : 's'}',
              style: const TextStyle(color: Brand.amberDeep, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 6),
          ...errors.take(5).map((e) => Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('• Row ${e['row']}: ${e['reason']}',
                    style: const TextStyle(fontSize: 12, color: Brand.muted)),
              )),
        ],
        const SizedBox(height: 18),
        GradientButton(
          label: 'Done — refresh members',
          icon: Icons.done_all_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
      ]),
    );
  }

  Widget _miniStat(String value, String label, Color color, Color tint) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color, letterSpacing: -0.5)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: Brand.muted, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Dropzone extends StatelessWidget {
  const _Dropzone({required this.fileName, required this.busy, required this.onTap});
  final String? fileName;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Brand.radius),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFCFCFD),
            borderRadius: BorderRadius.circular(Brand.radius),
            border: Border.all(color: Brand.amber.withOpacity(0.5), width: 1.6),
          ),
          child: Column(children: [
            Container(
              width: 58, height: 58,
              decoration: BoxDecoration(gradient: Brand.amberGradient, borderRadius: BorderRadius.circular(18), boxShadow: Brand.glowShadow),
              child: const Icon(Icons.cloud_upload_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(height: 14),
            Text(fileName ?? 'Choose file & upload',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.ink, fontSize: 15)),
            const SizedBox(height: 4),
            const Text('xlsx · xls · csv', style: TextStyle(color: Brand.muted, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
