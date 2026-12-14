import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../widgets/ui.dart';

/// Admin: the list of departments the employee form offers.
/// Add new ones, rename (moves everyone in it), delete (only when empty).
class DepartmentsScreen extends StatefulWidget {
  const DepartmentsScreen({super.key});

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> {
  List<Map<String, dynamic>> _deps = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/departments');
      setState(() {
        _deps = List<Map<String, dynamic>>.from(res['departments'] as List);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final name = await askText(context, title: 'New department', label: 'Name', hint: 'e.g. Gym Installation', confirmText: 'Add', minLength: 2);
    if (name == null) return;
    try {
      await ApiClient.instance.post('/departments', {'name': name});
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _rename(Map<String, dynamic> d) async {
    final name = await askText(context, title: 'Rename ${d['name']}', label: 'New name', confirmText: 'Rename', minLength: 2);
    if (name == null) return;
    try {
      final res = await ApiClient.instance.patch('/departments/${d['id']}', {'name': name});
      if (mounted) showMessage(context, 'Renamed. ${res['moved']} employee(s) updated.');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    if (!await confirm(context, title: 'Delete ${d['name']}?', message: 'It will no longer be offered when adding employees.', confirmText: 'Delete', danger: true)) {
      return;
    }
    try {
      await ApiClient.instance.delete('/departments/${d['id']}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Departments')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add department')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                    Card(
                      child: Column(children: [
                        for (final d in _deps)
                          ListTile(
                            leading: const Icon(Icons.apartment_outlined),
                            title: Text(d['name'] as String),
                            subtitle: Text('${d['people'] ?? 0} employee(s)'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) => v == 'rename' ? _rename(d) : _delete(d),
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'rename', child: Text('Rename')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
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
