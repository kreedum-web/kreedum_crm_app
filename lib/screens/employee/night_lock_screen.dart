import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../state/auth_provider.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/ui.dart';

/// Shown to employees during night lock (Settings → Night lock, set by admin).
/// Opens by itself at the unlock time, or when the admin unlocks it.
class NightLockScreen extends StatefulWidget {
  const NightLockScreen({super.key});

  @override
  State<NightLockScreen> createState() => _NightLockScreenState();
}

class _NightLockScreenState extends State<NightLockScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await context.read<AuthProvider>().refreshMe();
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _ask() async {
    final reason = await askText(
      context,
      title: 'Ask admin to unlock',
      label: 'Why do you need the app? (optional)',
      hint: 'e.g. Delivery running late',
      confirmText: 'Send request',
      required: false,
    );
    if (reason == null || !mounted) return;
    try {
      final res = await ApiClient.instance.post('/me/unlock-request', {if (reason.trim().isNotEmpty) 'reason': reason.trim()});
      if (mounted) showMessage(context, res['message'] as String? ?? 'Request sent');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final unlockAt = auth.lock?['unlockAt'] as String? ?? 'morning';
    return Scaffold(
      backgroundColor: const Color(0xFF101828),
      body: SafeArea(
        child: PullToRefresh(
          onRefresh: _check,
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const AppLogo(size: 56),
              const SizedBox(height: 28),
              const Icon(Icons.nightlight_round, size: 72, color: Color(0xFFFFD27A)),
              const SizedBox(height: 16),
              const Text('App is locked for the night',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text('It opens again automatically at $unlockAt.\nGood night, ${auth.user?.name.split(' ').first ?? ''}!',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 15)),
              const SizedBox(height: 32),
              FilledButton.icon(onPressed: _ask, icon: const Icon(Icons.lock_open), label: const Text('Ask admin to unlock')),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _checking ? null : _check,
                icon: _checking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, color: Colors.white70),
                label: const Text('Check again', style: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 24),
              const Text('Alarms from admin still ring while the app is locked.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }
}
