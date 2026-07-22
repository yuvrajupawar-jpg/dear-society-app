import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Office-admin screen to manage team accounts across all societies.
/// Add committee/manager (scoped to a society) or office staff (global),
/// send the "set your password" invite link, enable/disable, or delete.
class TeamUsersScreen extends StatefulWidget {
  const TeamUsersScreen({super.key});
  @override
  State<TeamUsersScreen> createState() => _TeamUsersScreenState();
}

class _TeamUsersScreenState extends State<TeamUsersScreen> {
  final _api = ApiClient();
  List<dynamic> _users = [];
  List<dynamic> _societies = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      _societies = await _api.listSocieties();
      _users = await _api.listTeamUsers();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addUser() async {
    final created = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddUserSheet(societies: _societies),
    );
    if (created == null) return;
    try {
      final res = await _api.createTeamUser(created);
      await _load();
      if (mounted && res['inviteLink'] != null) _showInvite(res['username']?.toString() ?? '', res['inviteLink'].toString());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _showInvite(String username, String link) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Invite for "$username"'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Send this "set your password" link to the user. It also went to their email if one was given.',
              style: TextStyle(fontSize: 13, color: Brand.muted)),
          const SizedBox(height: 10),
          SelectableText(link, style: const TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(
            onPressed: () { Clipboard.setData(ClipboardData(text: link)); Navigator.pop(ctx); },
            child: const Text('Copy link'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  Future<void> _menu(Map u) async {
    final active = u['status'] == 'ACTIVE';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(active ? Icons.block : Icons.check_circle, color: active ? Colors.red : Brand.green),
          title: Text(active ? 'Disable login' : 'Enable login'),
          onTap: () => Navigator.pop(context, active ? 'disable' : 'enable'),
        ),
        ListTile(leading: const Icon(Icons.mail_outline), title: const Text('Resend set-password link'),
            onTap: () => Navigator.pop(context, 'resend')),
        ListTile(leading: const Icon(Icons.delete_outline, color: Colors.red), title: const Text('Delete user'),
            onTap: () => Navigator.pop(context, 'delete')),
      ])),
    );
    if (choice == null) return;
    try {
      if (choice == 'disable') { await _api.setTeamUserStatus(u['id'], 'DISABLED'); await _load(); }
      else if (choice == 'enable') { await _api.setTeamUserStatus(u['id'], 'ACTIVE'); await _load(); }
      else if (choice == 'resend') {
        final res = await _api.resendInvite(u['id']);
        if (mounted && res['inviteLink'] != null) _showInvite(u['username']?.toString() ?? '', res['inviteLink'].toString());
      } else if (choice == 'delete') {
        final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Delete user?'),
          content: Text('Remove "${u['username']}" permanently?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
          ],
        ));
        if (ok == true) { await _api.deleteTeamUser(u['id']); await _load(); }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Color _statusColor(String? s) => s == 'ACTIVE' ? Brand.green : s == 'DISABLED' ? Colors.red : Brand.amberDark;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Team & Users')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addUser, icon: const Icon(Icons.person_add), label: const Text('Add user'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(alignment: Alignment.centerLeft, child: Text(
                    'Committee/manager are tied to one society. Office staff (Admin/Legal) are global.',
                    style: TextStyle(color: Brand.muted, fontSize: 12))),
              ),
              if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(_error!, style: const TextStyle(color: Colors.red))),
              Expanded(
                child: _users.isEmpty
                    ? const Center(child: Text('No team users yet. Tap "Add user".', style: TextStyle(color: Brand.muted)))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                        itemCount: _users.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 2),
                        itemBuilder: (context, i) {
                          final u = _users[i] as Map;
                          return Card(child: ListTile(
                            onTap: () => _menu(u),
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFEFF1F4),
                              child: Text('${u['role']}'.characters.first, style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                            title: Text('${u['username'] ?? ''}  ·  ${u['name'] ?? ''}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            subtitle: Text([
                              u['role'],
                              (u['society'] ?? (u['societyId'] == null ? 'All societies' : '—')),
                              if ((u['email'] ?? '').toString().isNotEmpty) u['email'],
                            ].join('  ·  '), style: const TextStyle(fontSize: 12)),
                            trailing: Chip(
                              label: Text('${u['status']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                              backgroundColor: _statusColor(u['status']?.toString()).withValues(alpha: 0.14),
                              labelStyle: TextStyle(color: _statusColor(u['status']?.toString())),
                            ),
                          ));
                        },
                      ),
              ),
            ]),
    );
  }
}

/// Add-user form. Role decides whether a society is required.
class _AddUserSheet extends StatefulWidget {
  const _AddUserSheet({required this.societies});
  final List<dynamic> societies;
  @override
  State<_AddUserSheet> createState() => _AddUserSheetState();
}

class _AddUserSheetState extends State<_AddUserSheet> {
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  String _role = 'COMMITTEE';
  String? _societyId;
  String? _error;

  // COMMITTEE = society (needs a society) · STAFF/ADMIN = office (global).
  static const _roles = ['COMMITTEE', 'STAFF', 'ADMIN'];
  bool get _perSociety => _role == 'COMMITTEE';

  @override
  void dispose() { _username.dispose(); _name.dispose(); _email.dispose(); super.dispose(); }

  void _save() {
    if (_username.text.trim().length < 3) { setState(() => _error = 'Username must be at least 3 characters'); return; }
    if (_name.text.trim().isEmpty) { setState(() => _error = 'Name is required'); return; }
    if (_perSociety && _societyId == null) { setState(() => _error = 'Pick a society for committee/manager'); return; }
    Navigator.pop(context, {
      'username': _username.text.trim(),
      'name': _name.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      'role': _role,
      if (_perSociety) 'societyId': _societyId,
    });
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, insets + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add team user', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 12),
          TextField(controller: _username, decoration: const InputDecoration(labelText: 'User ID (login)', hintText: 'e.g. gokuldham_mgr')),
          const SizedBox(height: 10),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 10),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email (for the set-password link)')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: _roles.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
            onChanged: (v) => setState(() => _role = v ?? 'COMMITTEE'),
          ),
          if (_perSociety) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _societyId,
              decoration: const InputDecoration(labelText: 'Society'),
              hint: const Text('Select the society'),
              items: widget.societies.map((s) => DropdownMenuItem(
                  value: s['id'].toString(), child: Text('${s['name']}'))).toList(),
              onChanged: (v) => setState(() => _societyId = v),
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity,
              child: ElevatedButton(onPressed: _save, child: const Text('Create & get invite link'))),
        ]),
      ),
    );
  }
}
