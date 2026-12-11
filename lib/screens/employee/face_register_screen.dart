import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../services/face_service.dart';
import '../../services/upload_service.dart';
import '../../state/auth_provider.dart';
import 'face_capture_screen.dart';

/// One-time face registration: 3 selfies → 3 face fingerprints → sent to the
/// backend with one photo for the admin to check and approve.
class FaceRegisterScreen extends StatefulWidget {
  const FaceRegisterScreen({super.key});

  @override
  State<FaceRegisterScreen> createState() => _FaceRegisterScreenState();
}

enum _Stage { intro, working, done, failed }

class _FaceRegisterScreenState extends State<FaceRegisterScreen> {
  _Stage _stage = _Stage.intro;
  String _status = '';
  String? _error;

  static final _steps = [
    CaptureStep(instruction: 'Look straight at the camera', validate: lookStraight),
    CaptureStep(instruction: 'Again, look straight (move the phone slightly)', validate: lookStraight),
    CaptureStep(instruction: 'One more, look straight', validate: lookStraight),
  ];

  Future<void> _start() async {
    final photos = await Navigator.push<List<CapturedPhoto>>(
      context,
      MaterialPageRoute(builder: (_) => FaceCaptureScreen(title: 'Register your face', steps: _steps)),
    );
    if (photos == null || !mounted) return; // went back

    final auth = context.read<AuthProvider>();
    setState(() {
      _stage = _Stage.working;
      _error = null;
    });
    try {
      setState(() => _status = 'Reading your face…');
      final embeddings = <List<double>>[];
      for (final p in photos) {
        embeddings.add(await FaceService.instance.embedding(p.check.face!, p.bytes));
      }

      setState(() => _status = 'Uploading photo…');
      final photoUrl = await UploadService.uploadPhoto(photos.first.path, purpose: 'face');

      setState(() => _status = 'Saving…');
      await ApiClient.instance.post('/me/face', {'embeddings': embeddings, 'photoUrl': photoUrl});
      await auth.refreshMe();
      setState(() => _stage = _Stage.done);
    } catch (e) {
      setState(() {
        _stage = _Stage.failed;
        _error = e is ApiException ? e.message : 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget body;
    switch (_stage) {
      case _Stage.intro:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.face_retouching_natural, size: 72, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text('Register your face', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text(
            'You will take 3 selfies. Your admin checks the photo and approves it. After that you can check in and out with your face.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const _Tip(icon: Icons.wb_sunny_outlined, text: 'Stand facing a light or window'),
          const _Tip(icon: Icons.no_accounts_outlined, text: 'Remove cap, mask and sunglasses'),
          const _Tip(icon: Icons.smartphone, text: 'Hold the phone at eye level, about an arm away'),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _start, icon: const Icon(Icons.camera_alt), label: const Text('Start')),
        ]);
      case _Stage.working:
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(_status),
        ]);
      case _Stage.done:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.check_circle, size: 72, color: Colors.green),
          const SizedBox(height: 16),
          Text('Face registered', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Your admin has been notified. You can check in once they approve it.', textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
        ]);
      case _Stage.failed:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.error_outline, size: 72, color: theme.colorScheme.error),
          const SizedBox(height: 16),
          Text(_error ?? '', textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(onPressed: _start, child: const Text('Try again')),
        ]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Face registration')),
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: body)),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [Icon(icon, size: 20), const SizedBox(width: 10), Expanded(child: Text(text))]),
    );
  }
}
