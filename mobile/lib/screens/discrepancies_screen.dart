import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Committee / office view of flagged discrepancies between the committee list
/// and the office authoritative record. Lets you run the comparison and act on
/// each flag (resolve, dismiss, or make it visible to the member).
class DiscrepanciesScreen extends StatefulWidget {
  const DiscrepanciesScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<DiscrepanciesScreen> createState() => _DiscrepanciesScreenState();
}

class _DiscrepanciesScreenState extends State<DiscrepanciesScreen> {
  final _api = ApiClient();
  bool _loading = true;
  bool _comparing = false;
  Map<String, dynamic> _summary = {};
  List<dynamic> _items = [];
  String _filter = 'active'; // active | resolved | all

  static const _fieldLabel = {
    'OWNER_NAME': 'Owner name',
    'CO_OWNERS': 'Joint owners',
    'ADDRESS': 'Address',
    'ACQUISITION': 'Acquisition',
    'CONTACT': 'Contact',
    'MISSING_OWNER': 'Missing owner',
    'OTHER': 'Other',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _summary = await _api.discrepancySummary(widget.societyId);
      final all = await _api.listDiscrepancies(widget.societyId);
      _items = all.where((d) {
        final s = d['status'];
        if (_filter == 'active') return s == 'OPEN' || s == 'FLAGGED_TO_COMMITTEE';
        if (_filter == 'resolved') return s == 'RESOLVED' || s == 'DISMISSED';
        return true;
      }).toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _compare() async {
    setState(() => _comparing = true);
    try {
      final r = await _api.runCompare(widget.societyId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Compared ${r['comparedUnits']} records · ${r['raised']} flagged · ${r['cleared']} cleared')));
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _comparing = false);
    }
  }

  Future<void> _act(String id, {String? status, bool? visible}) async {
    try {
      await _api.updateDiscrepancy(id, {
        if (status != null) 'status': status,
        if (visible != null) 'visibleToMember': visible,
      });
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Discrepancies')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                _summaryRow(),
                const SizedBox(height: 14),
                GradientButton(
                  label: 'Run comparison',
                  icon: Icons.compare_arrows_rounded,
                  loading: _comparing,
                  onPressed: _compare,
                ),
                const SizedBox(height: 6),
                const Text('Diffs the committee list against the office authoritative record.',
                    style: TextStyle(color: Brand.muted, fontSize: 12)),
                const SizedBox(height: 16),
                _filterBar(),
                const SizedBox(height: 12),
                if (_items.isEmpty)
                  _empty()
                else
                  ..._items.map(_card),
              ]),
            ),
    );
  }

  Widget _summaryRow() => SizedBox(
        height: 116,
        child: Row(children: [
          Expanded(child: StatTile(value: '${_summary['openDiscrepancies'] ?? 0}', label: 'Open flags', icon: Icons.flag_rounded, color: Brand.coral, tint: Brand.coralTint)),
          const SizedBox(width: 12),
          Expanded(child: StatTile(value: '${_summary['officeRecords'] ?? 0}', label: 'Office records', icon: Icons.folder_shared_rounded, color: Brand.blue, tint: Brand.blueTint)),
          const SizedBox(width: 12),
          Expanded(child: StatTile(value: '${_summary['pendingSubmissions'] ?? 0}', label: 'Pending forms', icon: Icons.pending_actions_rounded, color: Brand.amberDeep, tint: Brand.amberTint)),
        ]),
      );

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

    return Row(children: [chip('active', 'Active'), chip('resolved', 'Resolved'), chip('all', 'All')]);
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Column(children: [
          Icon(Icons.check_circle_outline_rounded, size: 48, color: Brand.green.withOpacity(0.6)),
          const SizedBox(height: 10),
          const Text('No discrepancies here', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.muted)),
          const SizedBox(height: 4),
          const Text('Run a comparison after the office record is prepared.',
              textAlign: TextAlign.center, style: TextStyle(color: Brand.muted, fontSize: 12.5)),
        ]),
      );

  Widget _card(dynamic d) {
    final unit = d['unit'] ?? {};
    final flat = '${unit['wing'] ?? ''}-${unit['flatNo'] ?? ''}';
    final resolved = d['status'] == 'RESOLVED' || d['status'] == 'DISMISSED';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconChip(Icons.flag_rounded,
                color: resolved ? Brand.green : Brand.coral,
                tint: resolved ? Brand.greenTint : Brand.coralTint, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Flat $flat · ${_fieldLabel[d['field']] ?? d['field']}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                Text(_statusLabel(d['status']),
                    style: TextStyle(fontSize: 12, color: resolved ? Brand.green : Brand.amberDeep, fontWeight: FontWeight.w600)),
              ]),
            ),
            if (d['visibleToMember'] == true)
              const Tooltip(message: 'Visible to member', child: Icon(Icons.visibility_rounded, size: 18, color: Brand.blue)),
          ]),
          const SizedBox(height: 12),
          _diffRow('Committee', d['committeeValue'], Brand.amberTint),
          const SizedBox(height: 6),
          _diffRow('Office', d['officeValue'], Brand.blueTint),
          if (d['ownerValue'] != null) ...[
            const SizedBox(height: 6),
            _diffRow('Owner', d['ownerValue'], Brand.greenTint),
          ],
          if (!resolved) ...[
            const Divider(height: 22),
            Row(children: [
              TextButton.icon(
                onPressed: () => _act(d['id'], status: 'RESOLVED'),
                icon: const Icon(Icons.check_rounded, size: 18, color: Brand.green),
                label: const Text('Resolve', style: TextStyle(color: Brand.green, fontWeight: FontWeight.w700)),
              ),
              TextButton.icon(
                onPressed: () => _act(d['id'], status: 'DISMISSED'),
                icon: const Icon(Icons.close_rounded, size: 18, color: Brand.muted),
                label: const Text('Dismiss', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _act(d['id'], visible: !(d['visibleToMember'] == true)),
                child: Text(d['visibleToMember'] == true ? 'Hide from member' : 'Show member',
                    style: const TextStyle(color: Brand.blue, fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _diffRow(String who, dynamic value, Color tint) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 78,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(8)),
          child: Text(who, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Brand.ink)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(
            (value == null || '$value'.isEmpty) ? '—' : '$value',
            style: const TextStyle(fontSize: 13.5, color: Brand.ink))),
      ]);

  String _statusLabel(String? s) {
    switch (s) {
      case 'OPEN': return 'Open';
      case 'FLAGGED_TO_COMMITTEE': return 'Flagged to committee';
      case 'RESOLVED': return 'Resolved';
      case 'DISMISSED': return 'Dismissed';
      default: return s ?? '';
    }
  }
}
