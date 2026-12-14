import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../services/categories.dart';
import '../../widgets/ui.dart';

/// Admin: manage an admin-made list, like departments.
/// Used for ticket types and for library categories.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key, required this.group, required this.title, required this.itemWord, required this.icon});
  final String group; // Categories.ticketTypes or Categories.library
  final String title; // 'Ticket types'
  final String itemWord; // 'ticket type' / 'category'
  final IconData icon;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<Category> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Categories.load(widget.group, force: true);
      setState(() {
        _items = list;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final name = await askText(context, title: 'New ${widget.itemWord}', label: 'Name', confirmText: 'Add', minLength: 2);
    if (name == null) return;
    try {
      await ApiClient.instance.post('/categories', {'group': widget.group, 'name': name});
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _rename(Category c) async {
    final name = await askText(context, title: 'Rename ${c.name}', label: 'New name', confirmText: 'Rename', minLength: 2);
    if (name == null) return;
    try {
      await ApiClient.instance.patch('/categories/${c.id}', {'name': name});
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Category c) async {
    if (!await confirm(context, title: 'Delete ${c.name}?', message: 'It will no longer be offered in the list.', confirmText: 'Delete', danger: true)) {
      return;
    }
    try {
      await ApiClient.instance.delete('/categories/${c.id}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: Text('Add ${widget.itemWord}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                if (_error != null) RetryView(message: _error!, onRetry: _load),
                Card(
                  child: Column(children: [
                    for (final c in _items)
                      ListTile(
                        leading: Icon(widget.icon),
                        title: Text(c.name),
                        subtitle: Text([
                          if (c.uses != null) '${c.uses} item(s)',
                          if (c.builtin) 'Built in (can rename, not delete)',
                        ].join(' · ')),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => v == 'rename' ? _rename(c) : _delete(c),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'rename', child: Text('Rename')),
                            if (!c.builtin) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
    );
  }
}
