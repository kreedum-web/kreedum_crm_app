import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../services/upload_service.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../employee/face_capture_screen.dart';

/// Only ADMINS change profile pictures: their own, or an employee's
/// ([employeeId] + that person's [photoUrl] / [facePhotoUrl]).
/// Options: take a new photo, pick one from the gallery, or go back to the
/// face-registration photo. [onChanged] runs after a change (e.g. reload a profile).
Future<void> showProfilePhotoOptions(
  BuildContext context, {
  String? employeeId,
  String? photoUrl,
  String? facePhotoUrl,
  VoidCallback? onChanged,
}) async {
  final me = context.read<AuthProvider>().user!;
  if (!me.isAdmin) {
    showMessage(context, 'Only admin can change profile photos.');
    return;
  }
  final current = employeeId == null ? me.photoUrl : photoUrl;
  final face = employeeId == null ? me.facePhotoUrl : facePhotoUrl;
  final hasOwnPhoto = current != null && current != face;
  final endpoint = employeeId == null ? '/me/photo' : '/employees/$employeeId/photo';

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
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Choose from gallery'),
          onTap: () => Navigator.pop(ctx, 'gallery'),
        ),
        if (hasOwnPhoto && face != null)
          ListTile(
            leading: const Icon(Icons.face_outlined),
            title: const Text('Use the face registration photo'),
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
      await ApiClient.instance.delete(endpoint);
    } else if (choice == 'gallery') {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 85);
      if (file == null) return;
      messenger.showSnackBar(const SnackBar(content: Text('Uploading photo…')));
      final url = await UploadService.uploadPhoto(file.path, purpose: 'profile');
      await ApiClient.instance.put(endpoint, {'photoUrl': url});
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
      await ApiClient.instance.put(endpoint, {'photoUrl': url});
    }
    await auth.refreshMe();
    onChanged?.call();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile photo updated')));
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not update the photo')));
  }
}

/// My avatar. Admins get a small camera badge to change it; employees can't
/// change their photo (admin does it from their profile).
class EditableAvatar extends StatelessWidget {
  const EditableAvatar({super.key, this.radius = 30});
  final double radius;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final scheme = Theme.of(context).colorScheme;
    if (!user.isAdmin) return PersonAvatar(name: user.name, photoUrl: user.photoUrl, radius: radius);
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
