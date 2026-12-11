import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';

/// Change my own password (employees and admin).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _saving = false;
  bool _show = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<AuthProvider>().changePassword(_current.text, _next.text);
      if (!mounted) return;
      showMessage(context, 'Password changed');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eye = IconButton(
      icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
      onPressed: () => setState(() => _show = !_show),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _current,
            obscureText: !_show,
            decoration: InputDecoration(labelText: 'Current password', suffixIcon: eye),
            validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _next,
            obscureText: !_show,
            decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 6 characters'),
            validator: (v) {
              if ((v ?? '').length < 6) return 'At least 6 characters';
              if (v == _current.text) return 'Choose a different password';
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _repeat,
            obscureText: !_show,
            decoration: const InputDecoration(labelText: 'Repeat new password'),
            validator: (v) => v != _next.text ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('Change password'),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Other phones logged in to this account will be logged out.', textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
