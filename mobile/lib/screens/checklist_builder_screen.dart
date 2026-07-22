import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Admin — Checklist Builder (legal team / committee / admin).
/// Configure the document/answer checklist the members are asked to complete.
/// Each item has an answer type (document upload, a date, or free text), a
/// "required" flag, help text, and an "applies to" case so the right items show
/// for pre-registration / transfer / gift / release / death / associate.
class ChecklistBuilderScreen extends StatefulWidget {
  const ChecklistBuilderScreen({super.key});
  @override
  State<ChecklistBuilderScreen> createState() => _ChecklistBuilderScreenState();
}

class _ChecklistBuilderScreenState extends State<ChecklistBuilderScreen> {
  final _api = ApiClient();
  List<dynamic> _items = [];
  bool _loading = true;
  String? _error;

  static const _answerTypes = ['DOCUMENT', 'DATE', 'TEXT'];
  static const _appliesTo = ['ALL', 'ORIGINAL', 'TRANSFER', 'GIFT', 'RELEASE', 'DEATH', 'ASSOCIATE'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      _items = await _api.checklistItems();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map? existing]) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemEditor(item: existing, answerTypes: _answerTypes, appliesTo: _appliesTo),
    );
    if (result == null) return;
    try {
      if (existing == null) {
        await _api.createChecklistItem(result);
      } else {
        await _api.updateChecklistItem(existing['id'], result);
      }
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(Map item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete item?'),
        content: Text('Remove "${item['label']}" from the checklist?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.deleteChecklistItem(item['id']);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  IconData _iconFor(String? type) {
    switch (type) {
      case 'DATE': return Icons.event;
      case 'TEXT': return Icons.short_text;
      default: return Icons.attach_file;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checklist Builder')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('These items drive what members are asked to upload/enter. '
                      '“Applies to” limits an item to a specific case.',
                      style: TextStyle(color: Brand.muted, fontSize: 12)),
                ),
              ),
              if (_error != null)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(_error!, style: const TextStyle(color: Colors.red))),
              Expanded(
                child: _items.isEmpty
                    ? const Center(child: Text('No checklist items yet. Tap “Add item”.',
                        style: TextStyle(color: Brand.muted)))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 2),
                        itemBuilder: (context, i) {
                          final it = _items[i] as Map;
                          final applies = (it['appliesTo'] ?? 'ALL').toString();
                          final required = it['required'] == true;
                          return Card(
                            child: ListTile(
                              leading: Icon(_iconFor(it['answerType']?.toString()), color: Brand.amberDark),
                              title: Text(it['label'] ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              subtitle: Text([
                                it['answerType'] ?? 'DOCUMENT',
                                required ? 'Required' : 'Optional',
                                if (applies != 'ALL') 'Only: $applies',
                                if ((it['helpText'] ?? '').toString().isNotEmpty) it['helpText'],
                              ].join(' · '), style: const TextStyle(fontSize: 12)),
                              isThreeLine: (it['helpText'] ?? '').toString().isNotEmpty,
                              trailing: PopupMenuButton<String>(
                                onSelected: (v) => v == 'edit' ? _edit(it) : _delete(it),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              ),
                              onTap: () => _edit(it),
                            ),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}

/// Bottom-sheet editor for a single checklist item.
class _ItemEditor extends StatefulWidget {
  const _ItemEditor({this.item, required this.answerTypes, required this.appliesTo});
  final Map? item;
  final List<String> answerTypes;
  final List<String> appliesTo;
  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  late final TextEditingController _label;
  late final TextEditingController _help;
  late String _answerType;
  late String _applies;
  late bool _required;

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    _label = TextEditingController(text: it?['label'] ?? '');
    _help = TextEditingController(text: it?['helpText'] ?? '');
    _answerType = (it?['answerType'] ?? 'DOCUMENT').toString();
    _applies = (it?['appliesTo'] ?? 'ALL').toString();
    _required = it?['required'] == null ? true : it!['required'] == true;
  }

  @override
  void dispose() {
    _label.dispose();
    _help.dispose();
    super.dispose();
  }

  void _save() {
    if (_label.text.trim().isEmpty) return;
    Navigator.pop(context, {
      'label': _label.text.trim(),
      'answerType': _answerType,
      'appliesTo': _applies,
      'required': _required,
      'helpText': _help.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, insets + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.item == null ? 'New checklist item' : 'Edit item',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 12),
        TextField(controller: _label, decoration: const InputDecoration(
            labelText: 'Label', hintText: 'e.g. Registered agreement / sale deed')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _answerType,
              decoration: const InputDecoration(labelText: 'Answer type'),
              items: widget.answerTypes
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _answerType = v ?? 'DOCUMENT'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _applies,
              decoration: const InputDecoration(labelText: 'Applies to'),
              items: widget.appliesTo
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _applies = v ?? 'ALL'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        TextField(controller: _help, decoration: const InputDecoration(
            labelText: 'Help text (optional)', hintText: 'Rule / bye-law reference or a hint')),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Required'),
          value: _required,
          onChanged: (v) => setState(() => _required = v),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: _save, child: const Text('Save item')),
        ),
      ]),
    );
  }
}
