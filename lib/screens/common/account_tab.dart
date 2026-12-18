import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../models/app_user.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../employee/weekly_off_sheet.dart';
import 'change_password_screen.dart';
import 'color_guide_screen.dart';
import 'library_screen.dart';
import 'profile_photo.dart';
import 'gov_id_photo.dart';
import 'qr_codes_screen.dart';

/// "Me" tab for employees and the account part of the admin's Settings tab:
/// profile card, test notification, logout.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key, this.extra = const []});

  /// Extra tiles shown above the account section (admin settings later).
  final List<Widget> extra;

  Future<void> _testPush(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ApiClient.instance.post('/notifications/test');
      final pushed = res['pushedToPhone'] == true;
      messenger.showSnackBar(SnackBar(
        content: Text(pushed
            ? 'Test sent. You should see it in a moment.'
            : (res['hint'] as String?) ?? 'Saved in the app, but not pushed to the phone.'),
      ));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await confirm(context,
        title: 'Log out?',
        message: "You'll stop getting notifications on this phone until you log in again.",
        confirmText: 'Log out');
    if (ok && context.mounted) await context.read<AuthProvider>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () => context.read<AuthProvider>().refreshMe(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const EditableAvatar(radius: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(user.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    Text([user.department].whereType<String>().join(' · ').ifEmpty(user.isAdmin ? 'Admin' : 'Employee'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
                    Text(user.phone, style: theme.textTheme.bodySmall),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          if (!user.isAdmin)
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.event_repeat),
                  title: const Text('Weekly off'),
                  subtitle: Text(user.weeklyOffDay == null ? 'Not set yet' : weekDays[user.weeklyOffDay!]),
                  trailing: user.requestedWeeklyOffDay != null
                      ? Chip(label: Text('${weekDays[user.requestedWeeklyOffDay!]} pending'))
                      : const Icon(Icons.chevron_right),
                  onTap: () => showWeeklyOffSheet(context),
                ),
                if (user.hasGovIdPhoto)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: Text('${user.govIdPhotoLabel} photo saved'),
                    subtitle: const Text('Kept for office paperwork. Only admin can see it.'),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('Government ID photo'),
                    subtitle: const Text('Not added yet. Tap to add (Aadhaar, PAN…)'),
                    trailing: const Icon(Icons.add_a_photo_outlined),
                    onTap: () => addMyGovIdPhoto(context),
                  ),
                if (user.govIdMasked != null)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: Text(user.govIdLabel ?? 'Government ID'),
                    subtitle: Text(user.govIdMasked!),
                  ),
                ListTile(
                  leading: const Icon(Icons.face_retouching_natural),
                  title: const Text('Face registration'),
                  subtitle: Text(_faceLabel(user.faceStatus)),
                ),
              ]),
            ),
          ...extra,
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: const Text('QR codes'),
                subtitle: const Text('Payment QR and others, ready to show or share'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QrCodesScreen())),
              ),
              if (!user.isAdmin)
                ListTile(
                  leading: const Icon(Icons.collections_bookmark_outlined),
                  title: const Text('Quick links & files'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen())),
                ),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Learn the colours'),
                subtitle: const Text('What every colour in the app means'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ColorGuideScreen())),
              ),
              ListTile(
                leading: const Icon(Icons.password),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Send me a test notification'),
                subtitle: const Text('Checks that push notifications reach this phone'),
                onTap: () => _testPush(context),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Open-source licenses'),
                subtitle: const Text('Includes the face recognition models (Google MediaPipe, Intel)'),
                onTap: () => showLicensePage(context: context, applicationName: AppConfig.appName),
              ),
              ListTile(
                leading: Icon(Icons.logout, color: theme.colorScheme.error),
                title: Text('Log out', style: TextStyle(color: theme.colorScheme.error)),
                onTap: () => _logout(context),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Text('${AppConfig.appName} · Developed by Vibhor Jain',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
        ],
      ),
    );
  }

  String _faceLabel(String s) => switch (s) {
        'approved' => 'Approved. You can check in.',
        'pending' => 'Waiting for admin approval',
        'rejected' => 'Rejected. Please register again.',
        _ => 'Not registered yet',
      };
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
