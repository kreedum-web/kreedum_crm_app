import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../models/app_user.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';

/// Employee picks their weekly off.
/// First time: saved straight away. After that: a request the admin approves.
Future<void> showWeeklyOffSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _WeeklyOffSheet(),
  );
}

class _WeeklyOffSheet extends StatefulWidget {
  const _WeeklyOffSheet();

  @override
  State<_WeeklyOffSheet> createState() => _WeeklyOffSheetState();
}

class _WeeklyOffSheetState extends State<_WeeklyOffSheet> {
  bool _busy = false;

  Future<void> _choose(int day) async {
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context); // still usable after the sheet closes
    try {
      final res = await ApiClient.instance.post('/me/weekly-off', {'day': day});
      await auth.refreshMe();
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(res['message'] as String? ?? 'Saved')));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest() async {
    setState(() => _busy = true);
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ApiClient.instance.delete('/me/weekly-off/request');
      await auth.refreshMe();
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Request cancelled')));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final current = user.weeklyOffDay;
    final requested = user.requestedWeeklyOffDay;
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Weekly off', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            current == null
                ? 'Choose your weekly off day.'
                : 'Your weekly off is ${weekDays[current]}. Choosing another day sends a request to admin.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline),
          ),
          if (requested != null) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.tertiaryContainer,
              child: ListTile(
                title: Text('Change to ${weekDays[requested]} is waiting for approval'),
                trailing: TextButton(onPressed: _busy ? null : _cancelRequest, child: const Text('Cancel')),
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (var i = 0; i < 7; i++)
            ListTile(
              title: Text(weekDays[i]),
              leading: Icon(i == current ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: i == current ? theme.colorScheme.primary : null),
              trailing: i == requested ? const Text('requested') : null,
              enabled: !_busy && i != current && i != requested,
              onTap: () => _choose(i),
            ),
        ]),
      ),
    );
  }
}
