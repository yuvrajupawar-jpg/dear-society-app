import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'documents_screen.dart';

/// Owner shell (P2). Loads /me, shows the tracker, my-unit identity match,
/// document upload, and the membership-application generator.
class OwnerHome extends StatefulWidget {
  const OwnerHome({super.key});
  @override
  State<OwnerHome> createState() => _OwnerHomeState();
}

class _OwnerHomeState extends State<OwnerHome> {
  final _api = ApiClient();
  int _tab = 0;
  Map<String, dynamic>? _me;
  bool _loading = true;
  String? _error;
  List<dynamic> _discrepancies = [];
  bool _submitting = false;
  final _nominee = TextEditingController();
  final _relationship = TextEditingController();
  final _decOwner = TextEditingController();
  final _decCo = TextEditingController();
  final _decMobile = TextEditingController();
  String _acq = 'ORIGINAL';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await _api.me();
      List<dynamic> disc = [];
      try { disc = await _api.myDiscrepancies(); } catch (_) {}
      _decOwner.text = (me['person']?['name'] ?? '').toString();
      _decMobile.text = (me['person']?['mobile'] ?? '').toString();
      setState(() { _me = me; _discrepancies = disc; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _submitSeminar() async {
    final unitId = _me?['unit']?['id']?.toString();
    if (unitId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No flat linked to your login')));
      return;
    }
    if (_decOwner.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter the owner name')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await _api.submitSeminar(unitId, {
        'declaredOwner': _decOwner.text.trim(),
        'declaredCoOwners': _decCo.text.trim().isEmpty ? null : _decCo.text.trim(),
        'acquisitionMode': _acq,
        'mobile': _decMobile.text.trim().isEmpty ? null : _decMobile.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Submitted — the advocate will review it')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _nominee.dispose(); _relationship.dispose();
    _decOwner.dispose(); _decCo.dispose(); _decMobile.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final name = _me?['person']?['name'] ?? 'there';
    final pages = [
      _homeTab(),
      _myUnitTab(),
      DocumentsScreen(identityMatch: _me?['identityMatch'], declaredReason: _me?['declaredReason']),
      _downloadsTab(),
    ];
    return Scaffold(
      appBar: AppBar(title: Text('Hello, ${name.toString().split(' ').first} 👋')),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.apartment_outlined), label: 'My Unit'),
          NavigationDestination(icon: Icon(Icons.folder_outlined), label: 'Documents'),
          NavigationDestination(icon: Icon(Icons.download_outlined), label: 'Downloads'),
        ],
      ),
    );
  }

  Widget _homeTab() {
    final flat = _me?['unit'] != null ? '${_me!['unit']['wing'] ?? ''} / ${_me!['unit']['flatNo']}' : '—';
    return ListView(padding: const EdgeInsets.all(14), children: [
      if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
      if (_discrepancies.isNotEmpty) ...[_discrepancyBanner(), const SizedBox(height: 12)],
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Your membership', style: TextStyle(color: Brand.muted)),
            Text('Flat $flat · In progress', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 14),
            _stepper(1),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      _seminarForm(),
    ]);
  }

  Widget _discrepancyBanner() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Brand.coralTint,
          borderRadius: BorderRadius.circular(Brand.radius),
          border: Border.all(color: const Color(0xFFF6CFCC)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: const [
            Icon(Icons.report_problem_rounded, color: Brand.coral, size: 20),
            SizedBox(width: 8),
            Text('Action needed on your records', style: TextStyle(fontWeight: FontWeight.w800, color: Brand.coral)),
          ]),
          const SizedBox(height: 8),
          ..._discrepancies.map((d) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• ${_note(d)}', style: const TextStyle(fontSize: 13, color: Color(0xFF8A2E2A))),
              )),
          const SizedBox(height: 6),
          const Text('Please confirm your details below so the advocate can verify them.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF8A2E2A))),
        ]),
      );

  String _note(dynamic d) {
    final n = d['note'];
    if (n != null && '$n'.isNotEmpty) return '$n';
    return 'Please verify the ${(d['field'] ?? 'record').toString().toLowerCase().replaceAll('_', ' ')} for your flat.';
  }

  Widget _seminarForm() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Confirm your details (seminar)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const Text('Fill this once; the advocate approves it at the seminar.',
                style: TextStyle(color: Brand.muted, fontSize: 12)),
            const SizedBox(height: 12),
            TextField(controller: _decOwner, decoration: const InputDecoration(labelText: 'Owner full name (as per agreement)')),
            const SizedBox(height: 10),
            TextField(controller: _decCo, decoration: const InputDecoration(labelText: 'Joint owners (if any)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _acq,
              decoration: const InputDecoration(labelText: 'How did you acquire this flat?'),
              items: const [
                DropdownMenuItem(value: 'ORIGINAL', child: Text('Original purchase')),
                DropdownMenuItem(value: 'TRANSFER', child: Text('Transfer / resale')),
                DropdownMenuItem(value: 'GIFT', child: Text('Gift')),
                DropdownMenuItem(value: 'RELEASE', child: Text('Release / relinquishment')),
                DropdownMenuItem(value: 'DEATH', child: Text('Inheritance / nomination')),
              ],
              onChanged: (v) => setState(() => _acq = v ?? 'ORIGINAL'),
            ),
            const SizedBox(height: 10),
            TextField(controller: _decMobile, keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Contact mobile')),
            const SizedBox(height: 14),
            GradientButton(label: 'Submit for seminar', icon: Icons.send_rounded, loading: _submitting, onPressed: _submitSeminar),
          ]),
        ),
      );

  Widget _myUnitTab() {
    final unit = _me?['unit'];
    if (unit == null) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No flat is linked to your login yet.\nAsk the committee to add you to the roster.',
            textAlign: TextAlign.center, style: TextStyle(color: Brand.muted)),
      ));
    }
    final match = _me?['identityMatch'];
    final same = match == 'SAME';
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(
        color: Brand.charcoal,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Flat ${unit['wing'] ?? ''} / ${unit['flatNo']}',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text(_me?['person']?['name'] ?? '',
                style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: Icon(same ? Icons.verified_user : Icons.swap_horiz,
              color: same ? Brand.green : Brand.amberDark),
          title: Text(same ? 'Same as registration signatory' : 'Different owner — transfer applies'),
          subtitle: Text(same
              ? 'Membership application can be generated'
              : 'Share-transfer flow (Phase 3)'),
        ),
      ),
      Card(child: ListTile(title: const Text('Society'), trailing: Text('${unit['society'] ?? '—'}'))),
      Card(child: ListTile(title: const Text('Area'), trailing: Text('${unit['area'] ?? '—'} sq.ft'))),
    ]);
  }

  Widget _downloadsTab() => ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Membership application', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const Text('Print-ready application (Rule 106C-4).', style: TextStyle(color: Brand.muted, fontSize: 12)),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                  icon: const Icon(Icons.download), label: const Text('Generate application'), onPressed: _generate),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Nomination', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const Text('Add a nominee (no fee for first nomination).',
                  style: TextStyle(color: Brand.muted, fontSize: 12)),
              const SizedBox(height: 10),
              TextField(controller: _nominee, decoration: const InputDecoration(hintText: 'Nominee full name')),
              const SizedBox(height: 8),
              TextField(controller: _relationship, decoration: const InputDecoration(hintText: 'Relationship (e.g. Wife)')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: _addNominee, child: const Text('Add nominee'))),
                const SizedBox(width: 10),
                Expanded(child: ElevatedButton(onPressed: _genNomination, child: const Text('Generate form'))),
              ]),
            ]),
          ),
        ),
      ]);

  Future<void> _addNominee() async {
    if (_nominee.text.trim().isEmpty) return;
    try {
      await _api.addNomination(_nominee.text.trim(),
          relationship: _relationship.text.trim().isEmpty ? null : _relationship.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nominee saved')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _genNomination() async {
    try {
      final url = await _api.generateNomination();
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

  Future<void> _generate() async {
    try {
      final url = await _api.generateApplication();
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

  Widget _stepper(int current) {
    const steps = ['Upload', 'Verify', 'Approve', 'Certificate'];
    return Row(
      children: List.generate(steps.length, (i) {
        final isDone = i < current, isNow = i == current;
        return Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: isDone ? Brand.green : (isNow ? Brand.amber : const Color(0xFFE2E5EA)),
              child: Text('${i + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800,
                  color: isNow ? const Color(0xFF3A2A06) : Colors.white)),
            ),
            const SizedBox(height: 4),
            Text(steps[i], style: const TextStyle(fontSize: 10)),
          ]),
        );
      }),
    );
  }
}
