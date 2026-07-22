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
  final _nominee = TextEditingController();
  final _relationship = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await _api.me();
      setState(() { _me = me; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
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
    ]);
  }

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
