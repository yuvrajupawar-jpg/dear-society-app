import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Member / pending / non-member list (P1) with case actions (P3).
/// Tap a flat: Non-member → Classify · Pending → Approve / Refer / Y-form.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key, required this.societyId});
  final String societyId;
  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final _api = ApiClient();
  late Future<List<dynamic>> _future;
  String _filter = 'all'; // all | member | pending | non

  @override
  void initState() {
    super.initState();
    _future = _api.rosterMembers(widget.societyId);
  }

  Future<void> _refresh() async {
    setState(() => _future = _api.rosterMembers(widget.societyId));
    await _future;
  }

  Future<void> _act(Future<void> Function() fn) async {
    try {
      await fn();
      if (mounted) Navigator.pop(context);
      await _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _openForm(String caseId, String type) =>
      _openUrl(() => _api.generateForm(caseId, type));

  Future<void> _openUrl(Future<String> Function() gen) async {
    try {
      final url = await gen();
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Generated: $url')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _actions(Map u) {
    final status = u['status'];
    final caseId = u['caseId'];
    final caseType = (u['caseType'] ?? '').toString();
    showModalBottomSheet(context: context, builder: (_) {
      final tiles = <Widget>[
        ListTile(
          title: Text('${u['wing'] ?? ''} / ${u['flatNo']} · ${u['owner'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('Status: $status${caseType.isNotEmpty ? ' · $caseType' : ''}'),
        ),
        const Divider(height: 1),
      ];
      if (status == 'NON_MEMBER') {
        tiles.add(ListTile(
          leading: const Icon(Icons.rule),
          title: const Text('Classify this flat'),
          subtitle: const Text('Detect pre-registration / transfer / release / death'),
          onTap: () => _act(() => _api.classifyUnit(u['unitId']).then((_) {})),
        ));
      }
      if (status == 'PENDING' && caseId != null) {
        tiles.add(ListTile(
          leading: const Icon(Icons.check_circle, color: Brand.green),
          title: const Text('Approve membership'),
          onTap: () => _act(() => _api.approveCase(caseId).then((_) {})),
        ));
        if (caseType.startsWith('DEATH')) {
          tiles.add(ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Generate Form Y-4 (provisional)'),
            onTap: () { Navigator.pop(context); _openForm(caseId, 'Y4'); },
          ));
          tiles.add(ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Generate Form Y-5 (family arrangement)'),
            onTap: () { Navigator.pop(context); _openForm(caseId, 'Y5'); },
          ));
        }
        tiles.add(ListTile(
          leading: const Icon(Icons.gavel, color: Brand.amberDark),
          title: const Text('Refer to advocate'),
          onTap: () => _act(() => _api.referCase(caseId, note: 'Referred from app').then((_) {})),
        ));
      }
      if (status == 'MEMBER') {
        final mid = u['membershipId'];
        tiles.add(ListTile(
          leading: const Icon(Icons.verified, color: Brand.green),
          title: Text('Member ${u['memberNo'] ?? ''} · ${u['type'] ?? ''}'),
        ));
        tiles.add(ListTile(
          leading: const Icon(Icons.confirmation_number_outlined),
          title: const Text('Allot shares'),
          onTap: () => _act(() => _api.allotShares(mid).then((_) {})),
        ));
        if (u['type'] != 'PROVISIONAL') {
          tiles.add(ListTile(
            leading: const Icon(Icons.workspace_premium_outlined, color: Brand.amberDark),
            title: const Text('Generate share certificate'),
            onTap: () { Navigator.pop(context); _openUrl(() => _api.generateCertificate(mid)); },
          ));
        }
      }
      return SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: tiles));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          _chip('All', 'all'), _chip('Members', 'member'),
          _chip('Pending', 'pending'), _chip('Non', 'non'),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<List<dynamic>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) return _msg(snap.error.toString());
              var items = snap.data ?? [];
              if (_filter == 'member') items = items.where((e) => e['status'] == 'MEMBER').toList();
              if (_filter == 'pending') items = items.where((e) => e['status'] == 'PENDING').toList();
              if (_filter == 'non') items = items.where((e) => e['status'] == 'NON_MEMBER').toList();
              if (items.isEmpty) return _msg('No flats. Import a roster from the Dashboard.');
              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final u = items[i];
                  return ListTile(
                    onTap: () => _actions(u),
                    leading: CircleAvatar(
                      backgroundColor: _bg(u['status']),
                      child: Text('${u['wing'] ?? ''}',
                          style: TextStyle(color: _fg(u['status']), fontWeight: FontWeight.w800)),
                    ),
                    title: Text('${u['wing'] ?? ''} / ${u['flatNo']} · ${u['owner'] ?? '—'}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    subtitle: Text(u['mobile'] ?? 'no mobile', style: const TextStyle(fontSize: 12)),
                    trailing: Chip(
                      label: Text(_label(u), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      backgroundColor: _bg(u['status']),
                      labelStyle: TextStyle(color: _fg(u['status'])),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ]);
  }

  String _label(Map u) {
    if (u['status'] == 'MEMBER') return u['type'] ?? 'Member';
    if (u['status'] == 'PENDING') return (u['caseType'] ?? 'Pending').toString().split('_').first;
    return 'Non-member';
  }

  Color _bg(String? s) => s == 'MEMBER'
      ? const Color(0x241FA463) // Brand.green @ ~14% — const avoids withOpacity deprecation
      : s == 'PENDING' ? const Color(0xFFFDF1DC) : const Color(0xFFFBECEB);
  Color _fg(String? s) => s == 'MEMBER' ? Brand.green : s == 'PENDING' ? Brand.amberDark : Colors.red;

  Widget _chip(String label, String value) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == value,
          onSelected: (_) => setState(() => _filter = value),
        ),
      );

  Widget _msg(String m) => ListView(children: [
        Padding(padding: const EdgeInsets.all(28),
            child: Text(m, textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted))),
      ]);
}
