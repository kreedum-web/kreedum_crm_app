import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../services/location_service.dart';
import '../../widgets/ui.dart';

/// Admin: attendance rules, shop location and reminder times.
/// GET /api/settings to load, PATCH /api/settings to save.
class AttendanceSettingsScreen extends StatefulWidget {
  const AttendanceSettingsScreen({super.key});

  @override
  State<AttendanceSettingsScreen> createState() => _AttendanceSettingsScreenState();
}

class _AttendanceSettingsScreenState extends State<AttendanceSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _locating = false;
  String? _error;

  // Form values
  String _shiftStart = '11:00';
  String _lateAfter = '12:30';
  String _halfDayAfter = '14:00';
  final _officeName = TextEditingController();
  double? _lat;
  double? _lng;
  double? _lastAccuracy;
  double _radius = 150;
  double _threshold = 0.45;
  bool _reminders = true;
  int _retentionDays = 30;
  String _checkInReminder = '12:00';
  String _checkOutReminder = '20:30';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _officeName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = Map<String, dynamic>.from((await ApiClient.instance.get('/settings'))['settings'] as Map);
      final office = Map<String, dynamic>.from((s['office'] as Map?) ?? {});
      setState(() {
        _shiftStart = s['shiftStart'] as String;
        _lateAfter = s['lateAfter'] as String;
        _halfDayAfter = s['halfDayAfter'] as String;
        _officeName.text = office['name'] as String? ?? '';
        _lat = (office['lat'] as num?)?.toDouble();
        _lng = (office['lng'] as num?)?.toDouble();
        _radius = ((office['radiusMeters'] as num?) ?? 150).toDouble().clamp(50.0, 500.0);
        _threshold = ((s['faceMatchThreshold'] as num?) ?? 0.45).toDouble().clamp(0.3, 0.8);
        _reminders = s['remindersEnabled'] as bool? ?? true;
        _checkInReminder = s['checkInReminderAt'] as String? ?? '12:00';
        _checkOutReminder = s['checkOutReminderAt'] as String? ?? '20:30';
        _retentionDays = (s['selfieRetentionDays'] as num?)?.toInt() ?? 30;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<String?> _pickTime(String current) async {
    final parts = current.split(':').map(int.parse).toList();
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: parts[0], minute: parts[1]));
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      final p = await LocationService.current();
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
        _lastAccuracy = p.accuracy;
      });
      if (mounted && p.accuracy > 40) {
        showMessage(context, 'GPS accuracy is ${p.accuracy.round()} m. Try again near the shop entrance for a better fix.');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ApiClient.instance.patch('/settings', {
        'shiftStart': _shiftStart,
        'lateAfter': _lateAfter,
        'halfDayAfter': _halfDayAfter,
        'office': {
          if (_officeName.text.trim().isNotEmpty) 'name': _officeName.text.trim(),
          if (_lat != null) 'lat': _lat,
          if (_lng != null) 'lng': _lng,
          'radiusMeters': _radius.round(),
        },
        'faceMatchThreshold': double.parse(_threshold.toStringAsFixed(2)),
        'remindersEnabled': _reminders,
        'checkInReminderAt': _checkInReminder,
        'checkOutReminderAt': _checkOutReminder,
        'selfieRetentionDays': _retentionDays,
      });
      if (!mounted) return;
      showMessage(context, 'Settings saved');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _timeTile(String label, String value, String help, ValueChanged<String> onChanged) {
    return ListTile(
      title: Text(label),
      subtitle: Text(help),
      trailing: Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      onTap: () async {
        final v = await _pickTime(value);
        if (v != null) setState(() => onChanged(v));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    if (_error != null) return Scaffold(appBar: AppBar(), body: RetryView(message: _error!, onRetry: _load));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Attendance settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Timings', style: theme.textTheme.titleSmall),
        Card(
          child: Column(children: [
            _timeTile('Shift starts', _shiftStart, 'Shown to employees', (v) => _shiftStart = v),
            _timeTile('Late after', _lateAfter, 'Check-in after this = Late', (v) => _lateAfter = v),
            _timeTile('Half day after', _halfDayAfter, 'Check-in after this = Half day', (v) => _halfDayAfter = v),
          ]),
        ),
        const SizedBox(height: 16),

        Text('Shop location', style: theme.textTheme.titleSmall),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: _officeName, decoration: const InputDecoration(labelText: 'Name', isDense: true)),
              const SizedBox(height: 12),
              Text(_lat == null
                  ? 'Not set yet: check-in works from anywhere until you set it.'
                  : 'Lat ${_lat!.toStringAsFixed(6)}, Lng ${_lng!.toStringAsFixed(6)}'
                      '${_lastAccuracy != null ? '  (±${_lastAccuracy!.round()} m)' : ''}'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location),
                label: const Text('Use my current location (stand inside the shop)'),
              ),
              const SizedBox(height: 12),
              Text('Check-in allowed within ${_radius.round()} m'),
              Slider(
                value: _radius,
                min: 50,
                max: 500,
                divisions: 45,
                label: '${_radius.round()} m',
                onChanged: (v) => setState(() => _radius = v),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        Text('Face match strictness', style: theme.textTheme.titleSmall),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Current: ${_threshold.toStringAsFixed(2)} (recommended 0.45)'),
              Slider(
                value: _threshold,
                min: 0.3,
                max: 0.8,
                divisions: 50,
                label: _threshold.toStringAsFixed(2),
                onChanged: (v) => setState(() => _threshold = v),
              ),
              Text(
                'If real employees often get "Face did not match", lower it a little. '
                'If it ever accepts the wrong person, raise it.',
                style: theme.textTheme.bodySmall,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        Text('Reminders', style: theme.textTheme.titleSmall),
        Card(
          child: Column(children: [
            SwitchListTile(
              title: const Text('Send daily reminders'),
              value: _reminders,
              onChanged: (v) => setState(() => _reminders = v),
            ),
            if (_reminders) ...[
              _timeTile('Check-in reminder', _checkInReminder, 'To anyone not checked in yet', (v) => _checkInReminder = v),
              _timeTile('Check-out reminder', _checkOutReminder, 'To anyone who forgot to check out', (v) => _checkOutReminder = v),
            ],
          ]),
        ),
        const SizedBox(height: 16),

        Text('Photo storage', style: theme.textTheme.titleSmall),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DropdownButtonFormField<int>(
                initialValue: [7, 15, 30, 60, 90, 180].contains(_retentionDays) ? _retentionDays : 30,
                decoration: const InputDecoration(labelText: 'Delete check-in selfies after'),
                items: const [
                  DropdownMenuItem(value: 7, child: Text('7 days')),
                  DropdownMenuItem(value: 15, child: Text('15 days')),
                  DropdownMenuItem(value: 30, child: Text('30 days (recommended)')),
                  DropdownMenuItem(value: 60, child: Text('60 days')),
                  DropdownMenuItem(value: 90, child: Text('90 days')),
                  DropdownMenuItem(value: 180, child: Text('180 days')),
                ],
                onChanged: (v) => setState(() => _retentionDays = v ?? 30),
              ),
              const SizedBox(height: 8),
              Text(
                'Saves space on Cloudinary. Times and attendance status are kept forever; '
                'only the selfie photos are removed. Face registration photos are never deleted.',
                style: theme.textTheme.bodySmall,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Save settings'),
          ),
        ),
      ]),
    );
  }
}
