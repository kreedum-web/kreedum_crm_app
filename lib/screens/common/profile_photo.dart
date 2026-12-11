import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../services/upload_service.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../employee/face_capture_screen.dart';

/// Lets anyone (employee or admin) change their profile picture.
/// Options: take a new photo, or go back to using the face-registration photo.
Future<void> showProfilePhotoOptions(BuildContext context) async {
  final user = context.read<AuthProvider>().user!;
  final hasOwnPhoto = user.photoUrl != null && user.photoUrl != user.facePhotoUrl;

  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Take a new photo'),
          onTap: () => Navigator.pop(ctx, 'camera'),
        ),
        if (hasOwnPhoto && user.facePhotoUrl != null)
          ListTile(
            leading: const Icon(Icons.face_outlined),
            title: const Text('Use my face registration photo'),
            onTap: () => Navigator.pop(ctx, 'face'),
          ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;

  final auth = context.read<AuthProvider>();
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (choice == 'face') {
      await ApiClient.instance.delete('/me/photo');
    } else {
      final photos = await Navigator.push<List<CapturedPhoto>>(
        context,
        MaterialPageRoute(
          builder: (_) => FaceCaptureScreen(
            title: 'Profile photo',
            steps: [CaptureStep(instruction: 'Look at the camera and smile', validate: (c, _) => basicFaceProblem(c))],
          ),
        ),
      );
      if (photos == null) return;
      messenger.showSnackBar(const SnackBar(content: Text('Uploading photo…')));
      final url = await UploadService.uploadPhoto(photos.first.path, purpose: 'profile');
      await ApiClient.instance.put('/me/photo', {'photoUrl': url});
    }
    await auth.refreshMe();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile photo updated')));
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not update the photo')));
  }
}

/// My avatar with a small camera badge; tap to change.
class EditableAvatar extends StatelessWidget {
  const EditableAvatar({super.key, this.radius = 30});
  final double radius;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => showProfilePhotoOptions(context),
      child: Stack(clipBehavior: Clip.none, children: [
        PersonAvatar(name: user.name, photoUrl: user.photoUrl, radius: radius),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
            child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}
