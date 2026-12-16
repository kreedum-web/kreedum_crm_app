import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/ticket_ui.dart';
import '../../state/auth_provider.dart';
import '../../widgets/select_field.dart';
import '../../widgets/ui.dart';
import 'attach_photo.dart';
import '../../services/categories.dart';
import '../../services/contact_picker.dart';
import '../../widgets/people_picker.dart';
import '../../widgets/voice_note.dart';

/// Create a ticket (anyone) or edit one (admin, pass [existing]).
/// When creating, pops the new ticket's id; when editing, pops 'saved'.
class TicketFormScreen extends StatefulWidget {
  const TicketFormScreen({super.key, this.existing, this.presetAssigneeId});
  final Map<String, dynamic>? existing;
  final String? presetAssigneeId; // e.g. opened from an employee's profile

  @override
  State<TicketFormScreen> createState() => _TicketFormScreenState();
}

class _TicketFormScreenState extends State<TicketFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _customerName;
  late final TextEditingController _customerPhone;
  String _type = 'task';
  String _priority = 'medium';
  List<String> _assignees = []; // one or more people
  DateTime? _due;
  final List<Map<String, dynamic>> _attachments = [];
  final List<String> _checklist = []; // to-do items (new ticket only)
  final _checkItem = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  bool get _dueChanged {
    final orig = widget.existing?['dueAt'] as String?;
    final origDate = orig == null ? null : DateTime.parse(orig).toLocal();
    if (origDate == null || _due == null) return origDate != _due;
    return origDate.difference(_due!).inMinutes.abs() >= 1;
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing ?? {};
    final customer = (e['customer'] as Map?) ?? {};
    _title = TextEditingController(text: e['title'] as String? ?? '');
    _description = TextEditingController(text: e['description'] as String? ?? '');
    _customerName = TextEditingController(text: customer['name'] as String? ?? '');
    _customerPhone = TextEditingController(text: customer['phone'] as String? ?? '');
    _type = e['type'] as String? ?? 'task';
    _priority = e['priority'] as String? ?? 'medium';
    _assignees = [
      for (final a in (e['assignees'] as List?) ?? [if (e['assignedTo'] != null) e['assignedTo']]) (a as Map)['id'].toString(),
    ];
    if (_assignees.isEmpty && widget.presetAssigneeId != null) _assignees = [widget.presetAssigneeId!];
    _due = e['dueAt'] != null ? DateTime.parse(e['dueAt'] as String).toLocal() : null;
    _loadPeople();
    _loadTypes();
  }

  void _addCheckItem() {
    final text = _checkItem.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklist.add(text);
      _checkItem.clear();
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _customerName, _customerPhone, _checkItem]) {
      c.dispose();
    }
    super.dispose();
  }

  // Ticket types come from the admin's list (Settings → Ticket types).
  List<Category> _types = [];
  Future<void> _loadTypes() async {
    try {
      final list = await Categories.load(Categories.ticketTypes, force: true);
      if (mounted) setState(() => _types = list);
    } catch (_) {/* the field shows the current type until it loads */}
  }

  /// Who the ticket can be for. Admin's tickets start right away; an employee's
  /// ticket (for themselves or a colleague) waits for admin approval.
  Future<void> _loadPeople() async {
    final me = context.read<AuthProvider>().user!;
    if (_assignees.isEmpty) _assignees = [me.id];
    try {
      final res = await ApiClient.instance.get('/people');
      setState(() => _people = List<Map<String, dynamic>>.from(res['people'] as List));
    } catch (_) {/* picker stays empty; server defaults to me */}
  }

  // Fill customer name + phone from the phone's contacts.
  Future<void> _pickContact() async {
    final c = await ContactPicker.pick();
    if (c == null) return;
    setState(() {
      if (c.name.isNotEmpty) _customerName.text = c.name;
      _customerPhone.text = c.phone10;
    });
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: _due != null ? TimeOfDay.fromDateTime(_due!) : const TimeOfDay(hour: 18, minute: 0));
    if (time == null) return;
    setState(() => _due = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _addPhoto() async {
    final a = await pickAttachment(context);
    if (a != null) setState(() => _attachments.add(a));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = context.read<AuthProvider>().user!;
    if (_assignees.isEmpty) {
      showMessage(context, 'Choose who this ticket is for');
      return;
    }
    setState(() => _saving = true);

    final customer = {
      if (_customerName.text.trim().isNotEmpty) 'name': _customerName.text.trim(),
      if (_customerPhone.text.trim().isNotEmpty) 'phone': _customerPhone.text.trim(),
    };
    // On edit, send the customer only if it changed ('' clears a field).
    final old = (widget.existing?['customer'] as Map?) ?? {};
    final customerChanged = _customerName.text.trim() != (old['name'] ?? '') || _customerPhone.text.trim() != (old['phone'] ?? '');
    try {
      if (_isEdit) {
        await ApiClient.instance.patch('/tickets/${widget.existing!['id']}', {
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'type': _type,
          'priority': _priority,
          if (me.isAdmin) 'assignees': _assignees,
          // Only send the due date if it changed (null clears it).
          if (_dueChanged) 'dueAt': _due?.toUtc().toIso8601String(),
          if (customerChanged) 'customer': {'name': _customerName.text.trim(), 'phone': _customerPhone.text.trim()},
        });
        if (mounted) Navigator.pop(context, 'saved');
      } else {
        final res = await ApiClient.instance.post('/tickets', {
          'title': _title.text.trim(),
          if (_description.text.trim().isNotEmpty) 'description': _description.text.trim(),
          'type': _type,
          'priority': _priority,
          'assignees': _assignees,
          if (_due != null) 'dueAt': _due!.toUtc().toIso8601String(),
          if (customer.isNotEmpty) 'customer': customer,
          'attachments': _attachments,
          if (_checklist.isNotEmpty || _checkItem.text.trim().isNotEmpty)
            'checklist': [..._checklist, if (_checkItem.text.trim().isNotEmpty) _checkItem.text.trim()],
        });
        if (mounted) Navigator.pop(context, (res['ticket'] as Map)['id'].toString());
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().user!;
    final theme = Theme.of(context);
    const gap = SizedBox(height: 14);

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit ticket' : 'New ticket')),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'What needs to be done? *'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Write a short title' : null,
          ),
          gap,
          TextFormField(
            controller: _description,
            maxLines: 4,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Details (optional)'),
          ),
          gap,
          SelectField<String>(
            label: 'Type',
            value: _type,
            options: [
              for (final t in _types) SelectOption(t.key, t.name, icon: TicketUi.typeIcon(t.key)),
              // Keep the ticket's current type selectable even if the list hasn't loaded.
              if (!_types.any((t) => t.key == _type)) SelectOption(_type, TicketUi.typeLabel(_type), icon: TicketUi.typeIcon(_type)),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'task'),
          ),
          gap,
          Text('Priority', style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          PriorityPicker(value: _priority, onChanged: (p) => setState(() => _priority = p)),
          if (me.isAdmin || !_isEdit) ...[
            gap,
            PeoplePickerField(
              key: ValueKey('people-${_people.length}'),
              label: 'Assign to *',
              people: _people,
              value: _assignees,
              meId: me.id,
              onChanged: (v) => setState(() => _assignees = v),
            ),
            if (_assignees.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 4),
                child: Text('Each person must accept it. Any of them can update the status.', style: theme.textTheme.bodySmall),
              ),
          ],
          gap,
          InkWell(
            onTap: _pickDue,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Due date',
                suffixIcon: _due == null
                    ? const Icon(Icons.event_outlined)
                    : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => _due = null)),
              ),
              child: Text(_due == null ? 'No due date' : DateFormat('EEE, d MMM yyyy · h:mm a').format(_due!)),
            ),
          ),
          // Customer: shown on every ticket type, filling it is optional.
          gap,
          Text('Customer (optional)', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          TextFormField(
            controller: _customerName,
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Customer name', prefixIcon: Icon(Icons.person_outline), counterText: ''),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _customerPhone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')), LengthLimitingTextInputFormatter(16)],
            decoration: InputDecoration(
              labelText: 'Customer phone',
              prefixIcon: const Icon(Icons.phone_outlined),
              suffixIcon: IconButton(tooltip: 'Pick from contacts', icon: const Icon(Icons.contacts_outlined), onPressed: _pickContact),
            ),
            // Empty is fine; if typed, it must look like a phone number.
            validator: (v) {
              final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
              if (digits.isEmpty) return null;
              return digits.length < 10 || digits.length > 13 ? 'Enter a 10-digit mobile number' : null;
            },
          ),
          if (!_isEdit) ...[
            gap,
            // Checklist: small steps for this work (optional). Shown as a progress bar on the ticket.
            Text('Checklist (optional)', style: theme.textTheme.titleSmall),
            for (var i = 0; i < _checklist.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_box_outline_blank, size: 20),
                title: Text(_checklist[i]),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _checklist.removeAt(i)),
                ),
              ),
            if (_checklist.length < 30)
              TextField(
                controller: _checkItem,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 200,
                decoration: InputDecoration(
                  hintText: 'e.g. Quote sent',
                  isDense: true,
                  counterText: '',
                  suffixIcon: IconButton(icon: const Icon(Icons.add_circle_outline), tooltip: 'Add', onPressed: _addCheckItem),
                ),
                onSubmitted: (_) => _addCheckItem(),
              ),
            gap,
            Row(children: [
              Text('Photos, PDFs & voice note', style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton.icon(onPressed: _addPhoto, icon: const Icon(Icons.attach_file), label: const Text('Attach')),
              // Hold to record a voice note for this ticket.
              if (!_attachments.any((a) => a['type'] == 'audio'))
                VoiceRecordButton(onRecorded: (v) async => setState(() => _attachments.add(v))),
            ]),
            AttachmentStrip(attachments: _attachments, onRemove: (i) => setState(() => _attachments.removeAt(i))),
            for (final v in _attachments.where((a) => a['type'] == 'audio').toList())
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: VoiceNotePlayer(attachment: v, onRemove: () => setState(() => _attachments.remove(v))),
              ),
          ],
          if (!_isEdit && !me.isAdmin) ...[
            const SizedBox(height: 16),
            Card(
              color: theme.colorScheme.tertiaryContainer,
              child: const ListTile(
                leading: Icon(Icons.verified_user_outlined),
                title: Text('Admin will approve this ticket first'),
                subtitle: Text('Work starts once it is approved. You will get a notification.'),
              ),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(_isEdit ? 'Save changes' : (me.isAdmin ? 'Create ticket' : 'Send for approval')),
            ),
          ),
        ]),
      ),
    );
  }
}
