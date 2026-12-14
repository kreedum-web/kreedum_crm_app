import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../widgets/ui.dart';

/// Admin: company holidays. Nobody is marked absent on these dates.
class HolidaysScreen extends StatefulWidget {
  const HolidaysScreen({super.key});

  @override
  State<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends State<HolidaysScreen> {
  int _year = DateTime.now().year;
  List<Map<String, dynamic>> _holidays = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.instance.get('/holidays', query: {'year': '$_year'});
      setState(() {
        _holidays = List<Map<String, dynamic>>.from(res['holidays'] as List);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(_year, DateTime.now().month, DateTime.now().day),
      firstDate: DateTime(_year - 1),
      lastDate: DateTime(_year + 1, 12, 31),
    );
    if (date == null || !mounted) return;
    final name = await askText(context, title: 'Holiday name', label: 'Name', hint: 'e.g. Diwali', confirmText: 'Add', minLength: 2);
    if (name == null) return;
    try {
      await ApiClient.instance.post('/holidays', {'date': DateFormat('yyyy-MM-dd').format(date), 'name': name});
      if (mounted) showMessage(context, '$name added');
      if (date.year != _year) _year = date.year;
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Map<String, dynamic> h) async {
    if (!await confirm(context, title: 'Remove ${h['name']}?', message: 'People without a check-in that day will show as absent.', confirmText: 'Remove', danger: true)) {
      return;
    }
    try {
      await ApiClient.instance.delete('/holidays/${h['id']}');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Holidays')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add holiday')),
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () { _year--; _load(); }, icon: const Icon(Icons.chevron_left)),
          Text('$_year', style: Theme.of(context).textTheme.titleLarge),
          IconButton(onPressed: () { _year++; _load(); }, icon: const Icon(Icons.chevron_right)),
        ]),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load))
                  : _holidays.isEmpty
                      ? PullToRefresh(onRefresh: _load, child: const Text('No holidays added for this year'))
                      : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
                          for (final h in _holidays)
                            Card(
                              child: ListTile(
                                leading: const Icon(Icons.celebration_outlined),
                                title: Text(h['name'] as String),
                                subtitle: Text(DateFormat('EEEE, d MMMM').format(DateTime.parse(h['date'] as String))),
                                trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(h)),
                              ),
                            ),
                        ])),
        ),
      ]),
    );
  }
}
