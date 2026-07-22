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
import 'discrepancies_screen.dart';
import 'seminar_review_screen.dart';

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
          final total = (d['members'] ?? 0) + (d['nonMembers'] ?? 0) + (d['pending'] ?? 0);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            // Greeting + total flats banner
            AppCard(
              gradient: Brand.inkGradient,
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_societyName,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17, height: 1.2)),
                    const SizedBox(height: 4),
                    Text('$total flats on record',
                        style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.domain_rounded, color: Brand.amber, size: 26),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 120,
              child: Row(children: [
                Expanded(child: StatTile(value: '${d['members'] ?? 0}', label: 'Members', icon: Icons.verified_user_rounded, color: Brand.green, tint: Brand.greenTint)),
                const SizedBox(width: 12),
                Expanded(child: StatTile(value: '${d['nonMembers'] ?? 0}', label: 'Non-members', icon: Icons.person_off_rounded, color: Brand.coral, tint: Brand.coralTint)),
                const SizedBox(width: 12),
                Expanded(child: StatTile(value: '${d['pending'] ?? 0}', label: 'Pending', icon: Icons.hourglass_bottom_rounded, color: Brand.amberDeep, tint: Brand.amberTint)),
              ]),
            ),
            const SectionLabel('Data'),
            _actionCard(
              icon: Icons.upload_file_rounded, color: Brand.blue, tint: Brand.blueTint,
              title: 'Import society roster',
              subtitle: 'Upload the office member list to create flats & logins',
              onTap: _openImport,
            ),
            const SectionLabel('Membership workflow'),
            _actionCard(
              icon: Icons.compare_arrows_rounded, color: Brand.coral, tint: Brand.coralTint,
              title: 'Discrepancies',
              subtitle: 'Compare committee list vs office record; flag & resolve',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => DiscrepanciesScreen(societyId: _societyId!))),
            ),
            const SizedBox(height: 12),
            _actionCard(
              icon: Icons.how_to_reg_rounded, color: Brand.green, tint: Brand.greenTint,
              title: 'Seminar review',
              subtitle: 'Advocate approves or rejects owner submissions',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => SeminarReviewScreen(societyId: _societyId!))),
            ),
            const SectionLabel('Setup'),
            _actionCard(
              icon: Icons.photo_library_rounded, color: Brand.amberDeep, tint: Brand.amberTint,
              title: 'Manage banners',
              subtitle: 'Upload & reorder the home carousel photos',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ManageBannersScreen())),
            ),
            const SizedBox(height: 12),
            _actionCard(
              icon: Icons.checklist_rounded, color: Brand.green, tint: Brand.greenTint,
              title: 'Checklist builder',
              subtitle: 'Configure the documents members must provide',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChecklistBuilderScreen())),
            ),
            if (_isAdmin) ...[
              const SizedBox(height: 12),
              _actionCard(
                icon: Icons.group_rounded, color: Brand.blue, tint: Brand.blueTint,
                title: 'Team & Users',
                subtitle: 'Add or remove committee & office staff',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeamUsersScreen())),
              ),
            ],
          ]);
        },
      );

  Widget _actionCard({
    required IconData icon, required Color color, required Color tint,
    required String title, required String subtitle, required VoidCallback onTap,
  }) =>
      AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          IconChip(icon, color: color, tint: tint),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.ink)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: Brand.muted, fontSize: 12.5, height: 1.3)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: Brand.muted),
        ]),
      );
}
