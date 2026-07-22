import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'members_screen.dart';
import 'roster_import_screen.dart';
import 'registers_screen.dart';
import 'reports_screen.dart';
import 'manage_banners_screen.dart';
import 'checklist_builder_screen.dart';

/// Committee shell — 4 tabs. Loads the society, shows the live dashboard and
/// the member-vs-non-member list, and lets you import a roster.
class CommitteeHome extends StatefulWidget {
  const CommitteeHome({super.key});
  @override
  State<CommitteeHome> createState() => _CommitteeHomeState();
}

class _CommitteeHomeState extends State<CommitteeHome> {
  final _api = ApiClient();
  int _tab = 0;
  String? _societyId;
  String _societyName = 'Society';
  bool _loading = true;
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();
    _loadSociety();
  }

  Future<void> _loadSociety() async {
    setState(() => _loading = true);
    try {
      final list = await _api.listSocieties();
      if (list.isNotEmpty) {
        _societyId = list.first['id'];
        _societyName = list.first['name'] ?? 'Society';
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openImport() async {
    if (_societyId == null) return;
    final done = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => RosterImportScreen(societyId: _societyId!)));
    if (done == true && mounted) setState(() => _refreshKey++);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_societyId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Committee')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('No society found. Create one via POST /api/societies, then reopen.',
                textAlign: TextAlign.center, style: TextStyle(color: Brand.muted)),
          ),
        ),
      );
    }

    final pages = [
      _dashboard(),
      MembersScreen(key: ValueKey('members-$_refreshKey'), societyId: _societyId!),
      RegistersScreen(societyId: _societyId!),
      ReportsScreen(societyId: _societyId!),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_societyName, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Import roster',
            icon: const Icon(Icons.upload_file),
            onPressed: _openImport,
          ),
        ],
      ),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Members'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Registers'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'Reports'),
        ],
      ),
    );
  }

  Widget _dashboard() => FutureBuilder<Map<String, dynamic>>(
        key: ValueKey('dash-$_refreshKey'),
        future: _api.statusSummary(_societyId!),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = snap.data ?? {};
          return ListView(padding: const EdgeInsets.all(14), children: [
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.05,
              mainAxisSpacing: 10, crossAxisSpacing: 10,
              children: [
                _stat('${d['members'] ?? 0}', 'Members', Brand.green),
                _stat('${d['nonMembers'] ?? 0}', 'Non-members', Colors.red),
                _stat('${d['pending'] ?? 0}', 'Pending', Brand.amberDark),
              ],
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.upload_file, color: Brand.amberDark),
                title: const Text('Import society roster'),
                subtitle: const Text('Upload the prescribed xlsx/csv to create flats & logins'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openImport,
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Text('Admin', style: TextStyle(fontWeight: FontWeight.w800, color: Brand.muted, fontSize: 12)),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Brand.amberDark),
                title: const Text('Manage banners'),
                subtitle: const Text('Upload & reorder the home carousel photos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ManageBannersScreen())),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.checklist_outlined, color: Brand.amberDark),
                title: const Text('Checklist builder'),
                subtitle: const Text('Configure the documents members must provide'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ChecklistBuilderScreen())),
              ),
            ),
          ]);
        },
      );

  Widget _stat(String n, String label, Color c) => Card(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(n, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: c)),
            Text(label, style: const TextStyle(fontSize: 11, color: Brand.muted)),
          ]),
        ),
      );
}
