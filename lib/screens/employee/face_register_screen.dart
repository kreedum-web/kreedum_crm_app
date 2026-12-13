import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/gov_id.dart';
import '../../widgets/ui.dart';
import '../../services/face_service.dart';
import '../../services/upload_service.dart';
import '../../state/auth_provider.dart';
import '../common/gov_id_photo.dart';
import 'face_capture_screen.dart';

/// One-time face registration: 3 selfies → 3 face fingerprints → then a photo
/// of their government ID card → all sent to the backend for the admin to check
/// and approve. The ID photo can be skipped; the admin decides what to do.
/// If an ID photo is already saved (e.g. registering again after a rejection),
/// that step is not shown: the ID photo is kept permanently.
class FaceRegisterScreen extends StatefulWidget {
  const FaceRegisterScreen({super.key});

  @override
  State<FaceRegisterScreen> createState() => _FaceRegisterScreenState();
}

enum _Stage { intro, idPhoto, working, done, failed }

class _FaceRegisterScreenState extends State<FaceRegisterScreen> {
  _Stage _stage = _Stage.intro;
  String _status = '';
  String? _error;
  List<CapturedPhoto>? _photos; // the 3 selfies, kept while the ID step is shown
  Map<String, String>? _govId; // {url, idType} once the ID card is uploaded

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
    _photos = photos;
    final hasId = context.read<AuthProvider>().user?.hasGovIdPhoto ?? false;
    if (hasId || _govId != null) {
      await _submit();
    } else {
      setState(() => _stage = _Stage.idPhoto);
    }
  }

  Future<void> _addIdPhoto() async {
    final picked = await captureGovIdPhoto(context);
    if (picked == null || !mounted) return;
    setState(() => _govId = picked);
  }

  Future<void> _submit() async {
    final photos = _photos;
    if (photos == null) return;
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
      await ApiClient.instance.post('/me/face', {
        'embeddings': embeddings,
        'photoUrl': photoUrl,
        if (_govId != null) 'govIdPhoto': _govId,
      });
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
            'You will take 3 selfies, then a photo of your government ID card (Aadhaar, PAN…). '
            'Your admin checks them and approves. After that you can check in and out with your face.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const _Tip(icon: Icons.wb_sunny_outlined, text: 'Stand facing a light or window'),
          const _Tip(icon: Icons.no_accounts_outlined, text: 'Remove cap, mask and sunglasses'),
          const _Tip(icon: Icons.smartphone, text: 'Hold the phone at eye level, about an arm away'),
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _start, icon: const Icon(Icons.camera_alt), label: const Text('Start')),
        ]);
      case _Stage.idPhoto:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.badge_outlined, size: 72, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text('Government ID photo', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text(
            'Selfies done. Now take a clear photo of your Aadhaar, PAN, Voter ID, Driving licence or Passport.\n\n'
            'It is kept permanently for office paperwork, only admin can see it, and it cannot be changed later.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const _Tip(icon: Icons.crop_free, text: 'Put the card flat on a table'),
          const _Tip(icon: Icons.wb_sunny_outlined, text: 'Good light, no shine or shadow on the card'),
          const _Tip(icon: Icons.text_fields, text: 'Name, photo and number must be readable'),
          const SizedBox(height: 20),
          if (_govId != null)
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text('${GovIdType.labelOf(_govId!['idType'])} photo added'),
                trailing: TextButton(onPressed: _addIdPhoto, child: const Text('Retake')),
              ),
            )
          else
            FilledButton.icon(onPressed: _addIdPhoto, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Add ID photo')),
          const SizedBox(height: 10),
          if (_govId != null)
            FilledButton(onPressed: _submit, child: const Text('Send for approval'))
          else
            TextButton(
              onPressed: () async {
                final skip = await confirm(context,
                    title: 'Send without ID photo?',
                    message: 'Your admin will see that the ID photo is missing and may not approve your face until you add it. '
                        'You can add it later from Account.',
                    confirmText: 'Send without');
                if (skip) _submit();
              },
              child: const Text("I don't have it right now"),
            ),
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
          FilledButton(onPressed: _photos == null ? _start : _submit, child: const Text('Try again')),
          if (_photos != null)
            TextButton(onPressed: _start, child: const Text('Retake selfies')),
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
