import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/gov_id.dart';
import '../../models/app_user.dart';
import '../../widgets/select_field.dart';
import '../../widgets/ui.dart';

/// Add a new employee, or edit one (pass [existing]).
/// Pops `true` when saved, so the previous screen knows to reload.
///
/// The government ID is entered only when ADDING someone. It can never be
/// changed afterwards (not even by the admin), so the edit screen doesn't show it.
class EmployeeFormScreen extends StatefulWidget {
  const EmployeeFormScreen({super.key, this.existing});

  /// The employee as returned by the backend. Null = adding a new one.
  final Map<String, dynamic>? existing;

  @override
  State<EmployeeFormScreen> createState() => _EmployeeFormScreenState();
}

class _EmployeeFormScreenState extends State<EmployeeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _govIdNumber = TextEditingController();
  String? _department;
  List<String> _departments = [];
  int? _weeklyOff;
  DateTime? _joinedOn;
  String _role = 'employee';
  String _govIdType = 'aadhaar';
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  GovIdType get _idType => GovIdType.byValue(_govIdType)!;

  @override
  void initState() {
    super.initState();
    final e = widget.existing ?? {};
    _name = TextEditingController(text: e['name'] as String? ?? '');
    _phone = TextEditingController(text: e['phone'] as String? ?? '');
    _email = TextEditingController(text: e['email'] as String? ?? '');
    _department = e['department'] as String?;
    _weeklyOff = (e['weeklyOff'] as Map?)?['day'] as int?;
    _joinedOn = e['joinedOn'] != null ? DateTime.parse(e['joinedOn'] as String).toLocal() : null;
    _role = e['role'] as String? ?? 'employee';
    _loadDepartments();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _password, _govIdNumber]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDepartments() async {
    try {
      final res = await ApiClient.instance.get('/departments');
      setState(() {
        _departments = [for (final d in res['departments'] as List) (d as Map)['name'] as String];
        // An old free-typed department that's no longer in the list still shows.
        if (_department != null && !_departments.contains(_department)) _departments.add(_department!);
      });
    } catch (_) {/* picker stays empty; can retry by reopening */}
  }

  Future<void> _pickJoinDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedOn ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) setState(() => _joinedOn = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isEdit && _role == 'employee') {
      final ok = await confirm(context,
          title: 'Save government ID?',
          message: '${_idType.label}: ${GovIdType.normalize(_govIdNumber.text)}\n\n'
              'This can NOT be changed later by anyone. Please check it is correct.',
          confirmText: 'Yes, save');
      if (!ok) return;
    }
    setState(() => _saving = true);

    // Only send fields that have a value (the backend rejects empty email etc.).
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'role': _role,
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_department != null) 'department': _department,
      if (_weeklyOff != null) 'weeklyOffDay': _weeklyOff,
      // Date only, sent as midday UTC so it can never slip to the previous day.
      if (_joinedOn != null) 'joinedOn': DateTime.utc(_joinedOn!.year, _joinedOn!.month, _joinedOn!.day, 12).toIso8601String(),
      if (!_isEdit) 'password': _password.text,
      if (!_isEdit && _govIdNumber.text.trim().isNotEmpty) ...{
        'govIdType': _govIdType,
        'govIdNumber': GovIdType.normalize(_govIdNumber.text),
      },
    };

    try {
      if (_isEdit) {
        await ApiClient.instance.patch('/employees/${widget.existing!['id']}', body);
      } else {
        await ApiClient.instance.post('/employees', body);
      }
      if (!mounted) return;
      if (!_isEdit) {
        // Remind the admin what to tell the new employee.
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Employee added'),
            content: Text(
              'Tell ${_name.text.trim()} to install the app and log in with:\n\n'
              'Mobile: ${_phone.text.trim()}\nPassword: ${_password.text}\n\n'
              'Their account will lock to the first phone they log in from. '
              'Ask them to change the password from the Me tab.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: 'Kreedum CRM login\nMobile: ${_phone.text.trim()}\nPassword: ${_password.text}'));
                  Navigator.pop(ctx);
                },
                child: const Text('Copy & close'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final theme = Theme.of(context);
    final needsGovId = !_isEdit && _role == 'employee';
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit employee' : 'Add employee')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name *'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the name' : null,
            ),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(15)],
              decoration: const InputDecoration(labelText: 'Mobile number * (login ID)'),
              validator: (v) {
                final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                final ten = d.length > 10 ? d.substring(d.length - 10) : d;
                return RegExp(r'^[6-9]\d{9}$').hasMatch(ten) ? null : 'Enter a valid 10-digit mobile number';
              },
            ),
            if (!_isEdit) ...[
              gap,
              TextFormField(
                controller: _password,
                decoration: const InputDecoration(
                  labelText: 'Starting password *',
                  helperText: 'You will tell them this. They can change it later.',
                ),
                validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
              ),
            ],
            gap,
            SelectField<String>(
              label: 'Department',
              value: _department,
              hint: _departments.isEmpty ? 'Loading…' : 'Choose department',
              helperText: 'Add new departments in Settings → Departments',
              options: [for (final d in _departments) SelectOption(d, d)],
              onChanged: (v) => setState(() => _department = v),
            ),
            gap,
            SelectField<int?>(
              label: 'Weekly off',
              value: _weeklyOff,
              options: [
                const SelectOption<int?>(null, 'Not set (employee chooses)'),
                for (var i = 0; i < 7; i++) SelectOption<int?>(i, weekDays[i]),
              ],
              onChanged: (v) => setState(() => _weeklyOff = v),
            ),
            gap,
            InkWell(
              onTap: _pickJoinDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Joining date',
                  helperText: 'No "absent" marks before this date',
                  suffixIcon: Icon(Icons.event_outlined),
                ),
                child: Text(_joinedOn == null ? 'Today' : DateFormat('d MMM yyyy').format(_joinedOn!)),
              ),
            ),
            gap,
            SelectField<String>(
              label: 'Access',
              value: _role,
              options: const [
                SelectOption('employee', 'Employee', subtitle: 'Own attendance, tickets and leave'),
                SelectOption('admin', 'Admin', subtitle: 'Full access to everything'),
              ],
              onChanged: (v) => setState(() => _role = v ?? 'employee'),
            ),
            if (needsGovId) ...[
              const SizedBox(height: 22),
              Text('Government ID', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Required. Saved securely and can never be changed later.', style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              SelectField<String>(
                label: 'ID type *',
                value: _govIdType,
                options: [for (final t in GovIdType.all) SelectOption(t.value, t.label)],
                onChanged: (v) => setState(() {
                  _govIdType = v ?? 'aadhaar';
                  _formKey.currentState?.validate();
                }),
              ),
              gap,
              TextFormField(
                controller: _govIdNumber,
                keyboardType: _idType.numeric ? TextInputType.number : TextInputType.text,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [LengthLimitingTextInputFormatter(24)],
                decoration: InputDecoration(labelText: '${_idType.label} number *', helperText: _idType.hint),
                validator: (v) => _idType.check(v ?? ''),
              ),
            ],
            gap,
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (optional)')),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(_isEdit ? 'Save changes' : 'Add employee'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
