import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../widgets/ui.dart';

/// Employee asks for leave. Every request goes to admin for approval.
/// Pops true when sent.
class LeaveRequestScreen extends StatefulWidget {
  const LeaveRequestScreen({super.key});

  @override
  State<LeaveRequestScreen> createState() => _LeaveRequestScreenState();
}

class _LeaveRequestScreenState extends State<LeaveRequestScreen> {
  DateTime? _from;
  DateTime? _to;
  String _type = 'full'; // full | half
  final _reason = TextEditingController();
  bool _sending = false;

  static final _fmt = DateFormat('EEE, d MMM yyyy');
  static String _api(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial, {DateTime? first}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate = first ?? today.subtract(const Duration(days: 2)); // backend allows 2 days back
    return showDatePicker(
      context: context,
      initialDate: initial ?? (firstDate.isAfter(today) ? firstDate : today),
      firstDate: firstDate,
      lastDate: today.add(const Duration(days: 365)),
    );
  }

  int get _days {
    if (_from == null) return 0;
    if (_type == 'half') return 1;
    return (_to ?? _from!).difference(_from!).inDays + 1;
  }

  Future<void> _send() async {
    if (_from == null) {
      showMessage(context, 'Choose the date');
      return;
    }
    if (_reason.text.trim().length < 3) {
      showMessage(context, 'Please write a reason');
      return;
    }
    setState(() => _sending = true);
    try {
      await ApiClient.instance.post('/leaves', {
        'from': _api(_from!),
        if (_type == 'full' && _to != null) 'to': _api(_to!),
        'type': _type,
        'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      showMessage(context, 'Leave request sent to admin');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Request leave')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'full', label: Text('Full day(s)')),
            ButtonSegment(value: 'half', label: Text('Half day')),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() {
            _type = s.first;
            if (_type == 'half') _to = null;
          }),
        ),
        const SizedBox(height: 16),
        _DateField(
          label: _type == 'half' ? 'Date' : 'From',
          value: _from == null ? null : _fmt.format(_from!),
          onTap: () async {
            final d = await _pick(_from);
            if (d != null) {
              setState(() {
                _from = d;
                if (_to != null && _to!.isBefore(d)) _to = null;
              });
            }
          },
        ),
        if (_type == 'full') ...[
          const SizedBox(height: 12),
          _DateField(
            label: 'To (leave empty for one day)',
            value: _to == null ? null : _fmt.format(_to!),
            onTap: _from == null
                ? null
                : () async {
                    final d = await _pick(_to ?? _from, first: _from);
                    if (d != null) setState(() => _to = d);
                  },
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _reason,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Reason', hintText: 'e.g. Family function'),
        ),
        const SizedBox(height: 12),
        if (_from != null)
          Text(_type == 'half' ? 'Half day leave' : '$_days day${_days == 1 ? '' : 's'} of leave',
              style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Send request'),
          ),
        ),
      ]),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.value, required this.onTap});
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined), enabled: onTap != null),
        child: Text(value ?? 'Choose date'),
      ),
    );
  }
}
