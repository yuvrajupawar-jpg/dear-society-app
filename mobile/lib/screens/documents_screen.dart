import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Document upload checklist (S04), grounded in Rule 106C-4/5/6 & the bye-laws.
/// The owner first declares how they acquired the flat; the app then shows the
/// exact document set for that case (the committee confirms the case later).
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, this.identityMatch, this.declaredReason});
  final String? identityMatch;   // SAME | DIFFERENT | null
  final String? declaredReason;  // ORIGINAL|TRANSFER|GIFT|RELEASE|DEATH|ASSOCIATE
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocItem {
  const _DocItem(this.docType, this.title, this.note);
  final String docType, title, note;
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final _api = ApiClient();
  final _uploaded = <String, String>{};
  String? _busyType;
  String? _error;
  String? _reason;

  @override
  void initState() {
    super.initState();
    _reason = widget.declaredReason;
  }

  static const _reasons = [
    ['ORIGINAL', 'Original member (since registration)'],
    ['TRANSFER', 'I bought the flat (transfer / sale)'],
    ['GIFT', 'Received as a gift'],
    ['RELEASE', 'By release / relinquishment'],
    ['DEATH', 'By inheritance (member deceased)'],
    ['ASSOCIATE', 'Associate (relative of a member)'],
  ];

  static const _common = [
    _DocItem('AGREEMENT', 'Registered agreement / sale deed', 'Ownership instrument · Rule 106C-4'),
    _DocItem('INDEX_II', 'Index-II of the agreement', 'Proof of registration'),
    _DocItem('PAN', 'PAN card', 'KYC'),
    _DocItem('ID', 'Aadhaar / photo ID', 'KYC'),
    _DocItem('PHOTO', 'Passport-size photograph', 'For records'),
    _DocItem('PAYMENT_RECEIPT', 'Entrance fee ₹500 + share money', '≥5 shares × ₹50 · Rule 106C-4'),
  ];
  static const _transfer = [
    _DocItem('SHARE_CERT_COPY', "Transferor's share certificate", 'Transfer · Bye-law 37'),
    _DocItem('NOC', 'NOC / dues clearance', 'Transfer'),
    _DocItem('TRANSFER_DEED', 'Registered transfer / sale deed', 'Transfer'),
  ];
  static const _gift = [
    _DocItem('GIFT_DEED', 'Registered gift deed', 'Rule 106C-4'),
  ];
  static const _release = [
    _DocItem('RELEASE_DEED', 'Registered release / relinquishment deed', 'Release'),
  ];
  static const _death = [
    _DocItem('DEATH_CERT', 'Death certificate', 'Rule 106C-6'),
    _DocItem('SHARE_CERT_COPY', "Deceased's share certificate", 'Rule 106C-6'),
    _DocItem('INDEMNITY', 'Indemnity bond', 'Form Y-4 / Y-5'),
    _DocItem('FAMILY_ARRANGEMENT', 'Registered family arrangement', 'If no nomination · Y-5'),
    _DocItem('SUCCESSION_CERT', 'Heirship / succession certificate', 'If disputed'),
  ];
  static const _associate = [
    _DocItem('RESOLUTION', "Member's written recommendation", 'Associate · Rule 106C-5'),
    _DocItem('ID', 'Relationship proof with the member', 'Associate'),
  ];

  List<Widget> _sectionsForReason() {
    switch (_reason) {
      case 'TRANSFER':
        return [_section('Transfer documents', _transfer)];
      case 'GIFT':
        return [_section('Gift documents', _gift)];
      case 'RELEASE':
        return [_section('Release documents', _release)];
      case 'DEATH':
        return [_section('Inheritance documents', _death)];
      case 'ASSOCIATE':
        return [_section('Associate documents', _associate)];
      default:
        return [];
    }
  }

  Future<void> _setReason(String code) async {
    setState(() => _reason = code);
    try {
      await _api.declare(code);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _pick(String docType) async {
    setState(() { _error = null; _busyType = docType; });
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
      if (picked == null || picked.files.isEmpty || picked.files.first.bytes == null) {
        setState(() => _busyType = null);
        return;
      }
      final f = picked.files.first;
      if (!f.name.toLowerCase().endsWith('.pdf')) {
        setState(() => _error = 'Only PDF files are allowed');
        return;
      }
      if (f.bytes!.length > 1024 * 1024) {
        setState(() => _error = 'File exceeds the 1 MB limit (${(f.bytes!.length / 1024).round()} KB)');
        return;
      }
      final res = await _api.uploadDocument(docType, f.bytes!, f.name);
      setState(() => _uploaded[docType] = f.name);
      if (docType == 'INDEX_II' && res['id'] != null) {
        _runOcr(res['id'].toString());
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busyType = null);
    }
  }

  /// Auto-read the Index-II with OCR and show what was extracted (owner confirms).
  Future<void> _runOcr(String docId) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reading Index-II…')));
    try {
      final o = await _api.ocrDocument(docId);
      final f = (o['fields'] ?? {}) as Map;
      final msg = (f['documentRef'] != null || f['documentDate'] != null)
          ? 'Read: ref ${f['documentRef'] ?? '-'} · date ${f['documentDate'] ?? '-'} — please confirm'
          : (o['note'] ?? 'Could not read automatically — enter details manually').toString();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {/* OCR is best-effort */}
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(14), children: [
      const Text('Upload once — your application fills itself.  PDF only, max 1 MB.',
          style: TextStyle(color: Brand.muted)),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('How did you acquire this flat?',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 6),
            DropdownButton<String>(
              isExpanded: true,
              value: _reason,
              hint: const Text('Select to see the exact documents'),
              items: _reasons
                  .map((r) => DropdownMenuItem(value: r[0], child: Text(r[1], style: const TextStyle(fontSize: 13))))
                  .toList(),
              onChanged: (v) { if (v != null) _setReason(v); },
            ),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      _section('Required for every member', _common),
      ..._sectionsForReason(),
      if (_error != null) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(_error!, style: const TextStyle(color: Colors.red)),
      ),
    ]);
  }

  Widget _section(String title, List<_DocItem> items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Brand.ink)),
          ),
          ...items.map((d) {
            final done = _uploaded.containsKey(d.docType);
            final busy = _busyType == d.docType;
            return Card(
              child: ListTile(
                leading: Icon(done ? Icons.check_circle : Icons.description_outlined,
                    color: done ? Brand.green : Brand.muted),
                title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(done ? _uploaded[d.docType]! : d.note),
                trailing: busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton(onPressed: () => _pick(d.docType), child: Text(done ? 'Replace' : 'Upload')),
              ),
            );
          }),
        ],
      );
}
