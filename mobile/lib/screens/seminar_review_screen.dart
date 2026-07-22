import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Advocate view at the seminar: each owner-submitted form, with Approve / Reject.
/// Approving folds the declared data into the authoritative record and clears the
/// flat's discrepancies; rejecting surfaces a discrepancy to the member.
class SeminarReviewScreen extends StatefulWidget {
  const SeminarReviewScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<SeminarReviewScreen> createState() => _SeminarReviewScreenState();
}

class _SeminarReviewScreenState extends State<SeminarReviewScreen> {
  final _api = ApiClient();
  bool _loading = true;
  String _filter = 'SUBMITTED';
  List<dynamic> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _items = await _api.listSubmissions(widget.societyId,
          status: _filter == 'ALL' ? null : _filter);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _decide(String id, String decision) async {
    String? note;
    if (decision == 'REJECTED') {
      note = await _askNote();
      if (note == null) return; // cancelled
    }
    try {
      await _api.decideSubmission(id, decision, note: note);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(decision == 'APPROVED' ? 'Approved — record updated' : 'Rejected — member notified')));
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<String?> _askNote() async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reason for rejection'),
        content: TextField(
          controller: ctrl, autofocus: true, maxLines: 3,
          decoration: const InputDecoration(hintText: 'What should the member correct?'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Reject')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Seminar Review')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                _filterBar(),
                const SizedBox(height: 12),
                if (_items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Column(children: [
                      Icon(Icons.inbox_rounded, size: 46, color: Brand.muted.withOpacity(0.5)),
                      const SizedBox(height: 10),
                      const Text('Nothing to review here', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700)),
                    ]),
                  )
                else
                  ..._items.map(_card),
              ]),
            ),
    );
  }

  Widget _filterBar() {
    Widget chip(String v, String label) {
      final sel = _filter == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: sel,
          onSelected: (_) => setState(() { _filter = v; _load(); }),
          selectedColor: Brand.amberTint,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: sel ? Brand.amberDeep : Brand.muted),
          side: BorderSide(color: sel ? Brand.amber : Brand.line),
        ),
      );
    }

    return Row(children: [
      chip('SUBMITTED', 'Pending'),
      chip('APPROVED', 'Approved'),
      chip('REJECTED', 'Rejected'),
      chip('ALL', 'All'),
    ]);
  }

  Widget _card(dynamic s) {
    final unit = s['unit'] ?? {};
    final flat = '${unit['wing'] ?? ''}-${unit['flatNo'] ?? ''}';
    final status = s['status'];
    final pending = status == 'SUBMITTED';
    final approved = status == 'APPROVED';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconChip(Icons.how_to_reg_rounded,
                color: approved ? Brand.green : (status == 'REJECTED' ? Brand.coral : Brand.amberDeep),
                tint: approved ? Brand.greenTint : (status == 'REJECTED' ? Brand.coralTint : Brand.amberTint),
                size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Flat $flat', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text(_statusLabel(status),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                        color: approved ? Brand.green : (status == 'REJECTED' ? Brand.coral : Brand.amberDeep))),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          _kv('Declared owner', s['declaredOwner']),
          if (s['declaredCoOwners'] != null) _kv('Joint owners', s['declaredCoOwners']),
          if (s['acquisitionMode'] != null) _kv('Acquisition', s['acquisitionMode']),
          if (s['mobile'] != null) _kv('Mobile', s['mobile']),
          if (s['advocateNote'] != null) _kv('Note', s['advocateNote']),
          if (pending) ...[
            const Divider(height: 22),
            Row(children: [
              Expanded(
                child: GradientButton(
                  label: 'Approve', icon: Icons.check_rounded,
                  onPressed: () => _decide(s['id'], 'APPROVED'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Brand.coral,
                    side: const BorderSide(color: Brand.coral),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _decide(s['id'], 'REJECTED'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Reject', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _kv(String k, dynamic v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(k, style: const TextStyle(color: Brand.muted, fontSize: 12.5, fontWeight: FontWeight.w600))),
          Expanded(child: Text('${v ?? '—'}', style: const TextStyle(fontSize: 13.5, color: Brand.ink))),
        ]),
      );

  String _statusLabel(String? s) {
    switch (s) {
      case 'SUBMITTED': return 'Awaiting advocate';
      case 'APPROVED': return 'Approved at seminar';
      case 'REJECTED': return 'Rejected — member notified';
      default: return s ?? '';
    }
  }
}
