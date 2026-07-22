import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'members_screen.dart';
import 'roster_import_screen.dart';
import 'registers_screen.dart';
import 'reports_screen.dart';
import 'manage_banners_screen.dart';
import 'checklist_builder_screen.dart';
import 'team_users_screen.dart';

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
  String? _role;
  List<dynamic> _societies = [];
  bool _loading = true;
  int _refreshKey = 0;

  bool get _isAdmin => _role == 'ADMIN';                       // manage users + create societies
  bool get _isGlobal => _role == 'ADMIN' || _role == 'STAFF';  // office: switch across societies

  @override
  void initState() {
    super.initState();
    _loadSociety();
  }

  Future<void> _loadSociety() async {
    setState(() => _loading = true);
    try {
      _role = await _api.currentRole();
      final active = await _api.currentSocietyId();
      _societies = await _api.listSocieties();
      if (_societies.isNotEmpty) {
        final chosen = (active == null)
            ? _societies.first
            : _societies.firstWhere((s) => s['id'].toString() == active, orElse: () => _societies.first);
        _societyId = chosen['id'].toString();
        _societyName = chosen['name']?.toString() ?? 'Society';
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  /// Office admin: switch between societies or create a new one.
  Future<void> _switchSociety() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('Switch society', style: TextStyle(fontWeight: FontWeight.w800))),
        ..._societies.map((s) => ListTile(
          leading: Icon(s['id'].toString() == _societyId ? Icons.check : Icons.apartment_outlined,
              color: s['id'].toString() == _societyId ? Brand.green : Brand.muted),
          title: Text('${s['name']}'),
          onTap: () => Navigator.pop(context, s['id'].toString()),
        )),
        if (_isAdmin) const Divider(height: 1),
        if (_isAdmin) ListTile(leading: const Icon(Icons.add, color: Brand.amberDark),
            title: const Text('Create new society'), onTap: () => Navigator.pop(context, '__new__')),
      ])),
    );
    if (picked == null) return;
    if (picked == '__new__') { await _createSociety(); return; }
    await _api.setActiveSociety(picked);
    await _loadSociety();
    setState(() => _refreshKey++);
  }

  Future<void> _createSociety() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('New society'),
      content: TextField(controller: ctrl, autofocus: true,
          decoration: const InputDecoration(labelText: 'Society name')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
      ],
    ));
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      final s = await _api.createSociety(ctrl.text.trim());
      await _api.setActiveSociety(s['id'].toString());
      await _loadSociety();
      setState(() => _refreshKey++);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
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
        appBar: AppBar(title: const Text('Dear Society')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('No society yet.', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 6),
              Text(_isAdmin ? 'Create your first society to get started.' : 'Ask your office to set up your society.',
                  textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted)),
              const SizedBox(height: 16),
              if (_isAdmin) ElevatedButton.icon(
                  onPressed: _createSociety, icon: const Icon(Icons.add), label: const Text('Create society')),
            ]),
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
        title: GestureDetector(
          onTap: _isGlobal ? _switchSociety : null,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(_societyName, overflow: TextOverflow.ellipsis)),
            if (_isGlobal) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.unfold_more, size: 18)),
          ]),
        ),
        actions: [
          if (_isGlobal)
            IconButton(tooltip: 'Switch society', icon: const Icon(Icons.swap_horiz), onPressed: _switchSociety),
          IconButton(tooltip: 'Import roster', icon: const Icon(Icons.upload_file), onPressed: _openImport),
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
            if (_isAdmin)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.group_outlined, color: Brand.amberDark),
                  title: const Text('Team & Users'),
                  subtitle: const Text('Add/remove committee, managers & office staff'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const TeamUsersScreen())),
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
