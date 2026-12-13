import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../tickets/attach_photo.dart';

/// Quick links, often-used images (payment QR, equipment photos) and PDFs
/// (catalogues, price lists). Everyone can copy and share; only admin adds/deletes.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/resources');
      setState(() {
        _items = List<Map<String, dynamic>>.from(res['resources'] as List);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> _of(String kind) => _items.where((r) => r['kind'] == kind).toList();

  // ---- admin: add / delete -------------------------------------------------

  Future<void> _add(String kind) async {
    Map<String, String>? file;
    if (kind == 'image') {
      file = await pickAttachment(context, allowPdf: false, photoPurpose: 'library');
    } else if (kind == 'pdf') {
      file = await pickPdf(context, purpose: 'library_doc');
    }
    if (!mounted || (kind != 'link' && file == null)) return;

    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddSheet(kind: kind, presetTitle: file?['name'] == 'photo' ? null : file?['name']),
    );
    if (result == null) return;
    try {
      await ApiClient.instance.post('/resources', {
        'kind': kind,
        'title': result['title'],
        'url': kind == 'link' ? result['url'] : file!['url'],
        if ((result['note'] ?? '').isNotEmpty) 'note': result['note'],
      });
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    if (!await confirm(context, title: 'Delete "${r['title']}"?', message: 'It will be removed for everyone.', confirmText: 'Delete', danger: true)) return;
    try {
      await ApiClient.instance.delete('/resources/${r['id']}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  // ---- everyone: copy / share / open ---------------------------------------

  void _copy(Map<String, dynamic> r) {
    Clipboard.setData(ClipboardData(text: r['url'] as String));
    showMessage(context, 'Link copied');
  }

  Future<void> _shareText(Map<String, dynamic> r) =>
      SharePlus.instance.share(ShareParams(text: '${r['title']}\n${r['url']}${r['note'] != null ? '\n${r['note']}' : ''}'));

  /// Shares the actual picture (not just a link), e.g. the payment QR to a customer on WhatsApp.
  Future<void> _shareImage(Map<String, dynamic> r) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Preparing image…')));
    try {
      final res = await Dio().get<List<int>>(r['url'] as String, options: Options(responseType: ResponseType.bytes));
      final bytes = Uint8List.fromList(res.data!);
      messenger.hideCurrentSnackBar();
      await SharePlus.instance.share(ShareParams(
        text: r['title'] as String,
        files: [XFile.fromData(bytes, mimeType: 'image/jpeg', name: '${(r['title'] as String).replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.jpg')],
      ));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not download the image. Sharing the link instead.')));
      await _shareText(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().user!.isAdmin;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quick links & files'),
          bottom: const TabBar(tabs: [Tab(text: 'Links'), Tab(text: 'Images'), Tab(text: 'PDFs')]),
        ),
        floatingActionButton: isAdmin
            ? Builder(
                builder: (ctx) => FloatingActionButton.extended(
                  onPressed: () => _add(const ['link', 'image', 'pdf'][DefaultTabController.of(ctx).index]),
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              )
            : null,
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? RetryView(message: _error!, onRetry: _load)
                : TabBarView(children: [
                    _list(_of('link'), isAdmin, empty: 'No quick links yet', builder: (r) => _linkTile(r, isAdmin)),
                    _imageGrid(_of('image'), isAdmin),
                    _list(_of('pdf'), isAdmin, empty: 'No PDFs yet', builder: (r) => _pdfTile(r, isAdmin)),
                  ]),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>> items, bool isAdmin, {required String empty, required Widget Function(Map<String, dynamic>) builder}) {
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(isAdmin ? '$empty. Tap "Add".' : empty)))])
          : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [for (final r in items) builder(r)]),
    );
  }

  Widget _linkTile(Map<String, dynamic> r, bool isAdmin) => Card(
        child: ListTile(
          leading: const Icon(Icons.link),
          title: Text(r['title'] as String),
          subtitle: Text([r['note'], r['url']].whereType<String>().join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
          onTap: () => openExternal(context, r['url'] as String),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy(r)),
            IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareText(r)),
            if (isAdmin) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _delete(r)),
          ]),
        ),
      );

  Widget _pdfTile(Map<String, dynamic> r, bool isAdmin) => Card(
        child: ListTile(
          leading: Icon(Icons.picture_as_pdf, color: Theme.of(context).colorScheme.error),
          title: Text(r['title'] as String),
          subtitle: r['note'] != null ? Text(r['note'] as String) : null,
          onTap: () => openExternal(context, r['url'] as String),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Copy link', icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy(r)),
            IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareText(r)),
            if (isAdmin) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _delete(r)),
          ]),
        ),
      );

  Widget _imageGrid(List<Map<String, dynamic>> items, bool isAdmin) {
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(isAdmin ? 'No images yet. Tap "Add".' : 'No images yet')))])
          : GridView.count(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.85,
              children: [
                for (final r in items)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FullPhoto(url: r['url'] as String, actions: [
                            IconButton(icon: const Icon(Icons.share_outlined), onPressed: () => _shareImage(r)),
                          ]),
                        ),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: Image.network(r['url'] as String, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 0, 0),
                          child: Text(r['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Row(children: [
                          const Spacer(),
                          IconButton(tooltip: 'Share image', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareImage(r)),
                          if (isAdmin) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _delete(r)),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Admin: title (+ link) (+ note) for a new library item.
class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.kind, this.presetTitle});
  final String kind;
  final String? presetTitle;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.presetTitle?.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '') ?? '');
  final _url = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (widget.kind) { 'link' => 'quick link', 'image' => 'image', _ => 'PDF' };
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add $label', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 14),
          TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Title', hintText: widget.kind == 'image' ? 'e.g. UPI payment QR' : 'e.g. Product catalogue'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Give it a title' : null,
          ),
          if (widget.kind == 'link') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Link', hintText: 'https://…'),
              validator: (v) => RegExp(r'^https?://\S+\.\S+').hasMatch((v ?? '').trim()) ? null : 'Enter a full link starting with https://',
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'When to use it')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
              Navigator.pop(context, {'title': _title.text.trim(), 'url': _url.text.trim(), 'note': _note.text.trim()});
            },
            child: const Text('Add'),
          ),
        ]),
      ),
    );
  }
}

/// Lets someone pick a quick link to paste into a ticket comment. Returns the text.
Future<String?> pickQuickLink(BuildContext context) async {
  try {
    final res = await ApiClient.instance.get('/resources');
    final items = List<Map<String, dynamic>>.from(res['resources'] as List).where((r) => r['kind'] != 'image').toList();
    if (!context.mounted) return null;
    if (items.isEmpty) {
      showMessage(context, 'No quick links yet. Admin can add them in Settings.');
      return null;
    }
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Insert a quick link', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            for (final r in items)
              ListTile(
                leading: Icon(r['kind'] == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.link),
                title: Text(r['title'] as String),
                subtitle: Text(r['url'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, '${r['title']}: ${r['url']}'),
              ),
          ]),
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
}
