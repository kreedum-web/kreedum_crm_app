import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../services/categories.dart';
import '../../widgets/select_field.dart';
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
  // Search box and category filter (apply to all three tabs).
  final _search = TextEditingController();
  String? _category; // null = all

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await Categories.load(Categories.library, force: true).catchError((_) => <Category>[]);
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

  String _catName(Map r) => Categories.nameOf(Categories.library, r['category'] as String? ?? 'other');

  /// Items of one tab, after the search box and category filter.
  List<Map<String, dynamic>> _of(String kind) {
    final q = _search.text.trim().toLowerCase();
    return _items.where((r) {
      if (r['kind'] != kind) return false;
      if (_category != null && (r['category'] ?? 'other') != _category) return false;
      if (q.isEmpty) return true;
      return [r['title'], r['note'], _catName(r), if (kind == 'link') r['url']].whereType<String>().any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  // ---- admin: add / delete -------------------------------------------------

  Future<void> _add(String kind) async {
    // Photos and PDFs: choose one or many at once (up to 20).
    List<Map<String, String>> files = const [];
    if (kind == 'image') {
      files = await pickAttachments(context, max: 20, allowPdf: false, allowLibrary: false, photoPurpose: 'library');
    } else if (kind == 'pdf') {
      files = await pickPdfs(context, purpose: 'library_doc', max: 20);
    }
    if (!mounted || (kind != 'link' && files.isEmpty)) return;
    // One file: suggest its name as the title (a PDF's file name; photos have none).
    final String? firstName = files.length == 1 && files.first['name'] != 'photo' ? files.first['name'] : null;

    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddSheet(
        kind: kind,
        count: files.length,
        presetTitle: firstName,
        presetCategory: _category,
      ),
    );
    if (result == null) return;

    // One item per file. Many photos: "Name 1", "Name 2"…; many PDFs keep their file names.
    final List<Map<String, String>> toSave = kind == 'link'
        ? [{'title': result['title']!, 'url': result['url']!}]
        : [
            for (var i = 0; i < files.length; i++)
              {
                'title': files.length == 1
                    ? result['title']!
                    : kind == 'pdf'
                        ? files[i]['name']!.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
                        : '${result['title']} ${i + 1}',
                'url': files[i]['url']!,
              },
          ];
    var category = result['category']; // a key, or the name of a NEW category
    var saved = 0;
    try {
      for (final item in toSave) {
        final res = await ApiClient.instance.post('/resources', {
          'kind': kind,
          'title': item['title'],
          'url': item['url'],
          if ((result['note'] ?? '').isNotEmpty) 'note': result['note'],
          'category': category,
        });
        // A new category is made by the first item: the rest use its key (no duplicates).
        category = ((res['resource'] as Map?)?['category'] as String?) ?? category;
        saved++;
      }
      if (mounted && toSave.length > 1) showMessage(context, 'Added $saved items');
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _load();
  }

  // Admin: change name, category, note (and the address of a link).
  Future<void> _editItem(Map<String, dynamic> r) async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddSheet(kind: r['kind'] as String, existing: r),
    );
    if (result == null) return;
    try {
      await ApiClient.instance.patch('/resources/${r['id']}', {
        'title': result['title'],
        'note': result['note'] ?? '',
        'category': result['category'],
        if (r['kind'] == 'link') 'url': result['url'],
      });
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _adminMenu(Map<String, dynamic> r) => PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, size: 20),
        onSelected: (v) => v == 'edit' ? _editItem(r) : _delete(r),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit name / category')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      );

  Widget _catChip(Map r) => Text(_catName(r), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600));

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
                ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load))
                : Column(children: [
                    _filters(),
                    Expanded(
                      child: TabBarView(children: [
                        _list(_of('link'), isAdmin, empty: 'No quick links', builder: (r) => _linkTile(r, isAdmin)),
                        _imageGrid(_of('image'), isAdmin),
                        _list(_of('pdf'), isAdmin, empty: 'No PDFs', builder: (r) => _pdfTile(r, isAdmin)),
                      ]),
                    ),
                  ]),
      ),
    );
  }

  // Search box + category chips (only categories that have items).
  Widget _filters() {
    final used = {for (final r in _items) (r['category'] as String?) ?? 'other'};
    final cats = Categories.nameOf; // shorthand
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search by name or category',
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _search.clear())),
          ),
        ),
        if (used.length > 1)
          SizedBox(
            height: 46,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: const Text('All'), selected: _category == null, onSelected: (_) => setState(() => _category = null)),
              ),
              for (final key in used.toList()..sort((a, b) => cats(Categories.library, a).compareTo(cats(Categories.library, b))))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cats(Categories.library, key)),
                    selected: _category == key,
                    onSelected: (on) => setState(() => _category = on ? key : null),
                  ),
                ),
            ]),
          ),
      ]),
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
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _catChip(r),
            Text([r['note'], r['url']].whereType<String>().join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
          ]),
          onTap: () => openExternal(context, r['url'] as String),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy(r)),
            IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareText(r)),
            if (isAdmin) _adminMenu(r),
          ]),
        ),
      );

  Widget _pdfTile(Map<String, dynamic> r, bool isAdmin) => Card(
        child: ListTile(
          leading: Icon(Icons.picture_as_pdf, color: Theme.of(context).colorScheme.error),
          title: Text(r['title'] as String),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _catChip(r),
            if (r['note'] != null) Text(r['note'] as String),
          ]),
          onTap: () => openExternal(context, r['url'] as String),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Copy link', icon: const Icon(Icons.copy, size: 20), onPressed: () => _copy(r)),
            IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareText(r)),
            if (isAdmin) _adminMenu(r),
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
              childAspectRatio: 0.8,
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
                          const SizedBox(width: 10),
                          Expanded(child: _catChip(r)),
                          IconButton(tooltip: 'Share image', icon: const Icon(Icons.share_outlined, size: 20), onPressed: () => _shareImage(r)),
                          if (isAdmin) _adminMenu(r),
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
  const _AddSheet({required this.kind, this.presetTitle, this.presetCategory, this.existing, this.count = 1});
  final String kind;
  final int count; // adding many files at once
  final String? presetTitle;
  final String? presetCategory;
  final Map<String, dynamic>? existing; // editing an item

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(
      text: widget.existing?['title'] as String? ?? widget.presetTitle?.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '') ?? '');
  late final _url = TextEditingController(text: widget.existing?['url'] as String? ?? '');
  late final _note = TextEditingController(text: widget.existing?['note'] as String? ?? '');

  // Category: picked from the admin's list, or a new one typed here.
  List<Category> _cats = [];
  late String _category = widget.existing?['category'] as String? ?? widget.presetCategory ?? 'other';
  String? _newCategory; // name typed for a new category
  int _rev = 0;
  static const _newValue = '__new__';

  @override
  void initState() {
    super.initState();
    Categories.load(Categories.library).then((l) {
      if (mounted) setState(() => _cats = l);
    }).catchError((_) {});
  }

  Future<void> _pickNewCategory() async {
    final name = await askText(context, title: 'New category', label: 'Category name', hint: 'e.g. Gym equipment', confirmText: 'Use', minLength: 2);
    if (name == null) return;
    // Typed a name that already exists: just select it.
    final match = _cats.where((c) => c.name.toLowerCase() == name.trim().toLowerCase());
    setState(() {
      if (match.isNotEmpty) {
        _category = match.first.key;
        _newCategory = null;
      } else {
        _newCategory = name.trim();
        _category = _newValue;
      }
    });
  }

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
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.count > 1 ? 'Add ${widget.count} ${label}s' : '${editing ? 'Edit' : 'Add'} $label', style: Theme.of(context).textTheme.titleLarge),
          if (widget.count > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.kind == 'pdf'
                    ? 'Each PDF keeps its own file name. Choose the category for all of them.'
                    : 'They will be named "Name 1", "Name 2"… You can rename any of them later.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 14),
          if (!(widget.count > 1 && widget.kind == 'pdf')) TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Name', hintText: widget.kind == 'image' ? 'e.g. UPI payment QR' : 'e.g. Product catalogue'),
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
          SelectField<String>(
            key: ValueKey('$_category-${_cats.length}-$_newCategory-$_rev'),
            label: 'Category',
            value: _category,
            options: [
              for (final c in _cats) SelectOption(c.key, c.name, icon: c.key == Categories.qrCode ? Icons.qr_code_2 : Icons.folder_outlined),
              if (_newCategory != null) SelectOption(_newValue, '$_newCategory (new)', icon: Icons.create_new_folder_outlined),
              if (_cats.isNotEmpty && !_cats.any((c) => c.key == _category) && _category != _newValue)
                SelectOption(_category, Categories.nameOf(Categories.library, _category), icon: Icons.folder_outlined),
              const SelectOption('__new__+', '+ Create a new category…', icon: Icons.add),
            ],
            onChanged: (v) {
              if (v == '__new__+') {
                setState(() => _rev++); // show the current choice again if they cancel
                _pickNewCategory();
              } else if (v != null) {
                setState(() => _category = v);
              }
            },
          ),
          if (widget.kind == 'image')
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text('Images in "QR code" show on everyone\'s QR codes page.', style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'When to use it')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
              Navigator.pop(context, {
                'title': _title.text.trim(),
                'url': _url.text.trim(),
                'note': _note.text.trim(),
                'category': _category == _newValue ? _newCategory! : _category,
              });
            },
            child: Text(editing ? 'Save' : 'Add'),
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
