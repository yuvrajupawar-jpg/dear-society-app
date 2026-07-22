import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';

/// Admin — Manage scrolling banners (committee/admin).
/// Upload a photo, give it an optional caption + tap target, reorder, toggle,
/// or remove. Images: jpg/png/webp, max 3 MB. The home carousel shows the
/// active banners in this order.
class ManageBannersScreen extends StatefulWidget {
  const ManageBannersScreen({super.key});
  @override
  State<ManageBannersScreen> createState() => _ManageBannersScreenState();
}

class _ManageBannersScreenState extends State<ManageBannersScreen> {
  final _api = ApiClient();
  List<dynamic> _banners = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      _banners = await _api.bannersAll();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addBanner() async {
    setState(() { _error = null; });
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final f = picked.files.first;
    if (f.bytes == null) { setState(() => _error = 'Could not read the image'); return; }
    if (f.bytes!.length > 3 * 1024 * 1024) {
      setState(() => _error = 'Image exceeds the 3 MB limit (${(f.bytes!.length / 1024).round()} KB)');
      return;
    }
    // Ask for optional caption + link before saving.
    final meta = await _promptMeta();
    if (meta == null) return;

    setState(() => _busy = true);
    try {
      final imageUri = await _api.uploadBannerImage(f.bytes!, f.name);
      await _api.createBanner(
        imageUri: imageUri,
        title: meta['title']!.isEmpty ? null : meta['title'],
        linkTarget: meta['link']!.isEmpty ? null : meta['link'],
        active: true,
      );
      await _load();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Map<String, String>?> _promptMeta({String title = '', String link = ''}) {
    final t = TextEditingController(text: title);
    final l = TextEditingController(text: link);
    return showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Banner details'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: t, decoration: const InputDecoration(labelText: 'Caption (optional)')),
          const SizedBox(height: 8),
          TextField(controller: l, decoration: const InputDecoration(
            labelText: 'Tap link (optional)', hintText: 'https://dearsociety.in/…')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, {'title': t.text.trim(), 'link': l.text.trim()}),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleActive(Map b) async {
    try {
      await _api.updateBanner(b['id'], {'active': !(b['active'] == true)});
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _editMeta(Map b) async {
    final meta = await _promptMeta(title: b['title'] ?? '', link: b['linkTarget'] ?? '');
    if (meta == null) return;
    try {
      await _api.updateBanner(b['id'], {'title': meta['title'], 'linkTarget': meta['link']});
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _delete(Map b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove banner?'),
        content: const Text('This removes the banner from the home carousel.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.deleteBanner(b['id']);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _banners.removeAt(oldIndex);
      _banners.insert(newIndex, item);
    });
    try {
      await _api.reorderBanners(_banners.map((b) => b['id'].toString()).toList());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Banners')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _addBanner,
        icon: _busy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add_photo_alternate),
        label: const Text('Add banner'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Drag ⠿ to reorder · toggle to show/hide · jpg/png/webp, max 3 MB.',
                      style: TextStyle(color: Brand.muted, fontSize: 12)),
                ),
              ),
              if (_error != null)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(_error!, style: const TextStyle(color: Colors.red))),
              Expanded(
                child: _banners.isEmpty
                    ? const Center(child: Text('No banners yet. Tap “Add banner”.',
                        style: TextStyle(color: Brand.muted)))
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
                        itemCount: _banners.length,
                        onReorder: _onReorder,
                        itemBuilder: (context, i) {
                          final b = _banners[i] as Map;
                          final active = b['active'] == true;
                          return Card(
                            key: ValueKey(b['id']),
                            clipBehavior: Clip.antiAlias,
                            child: Column(children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: Image.network(
                                  '${_api.baseHost}${b['imageUri']}',
                                  height: 120, width: double.infinity, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    height: 120, color: const Color(0xFFF0F1F4),
                                    child: const Center(child: Icon(Icons.broken_image, color: Brand.muted)),
                                  ),
                                ),
                              ),
                              ListTile(
                                leading: ReorderableDragStartListener(
                                  index: i, child: const Icon(Icons.drag_indicator, color: Brand.muted)),
                                title: Text(b['title']?.toString().isNotEmpty == true ? b['title'] : '(no caption)',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                subtitle: Text(b['linkTarget']?.toString().isNotEmpty == true
                                    ? b['linkTarget'] : 'No tap link',
                                    style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis),
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Switch(value: active, onChanged: (_) => _toggleActive(b)),
                                  PopupMenuButton<String>(
                                    onSelected: (v) => v == 'edit' ? _editMeta(b) : _delete(b),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'edit', child: Text('Edit caption / link')),
                                      PopupMenuItem(value: 'delete', child: Text('Remove')),
                                    ],
                                  ),
                                ]),
                              ),
                            ]),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}
