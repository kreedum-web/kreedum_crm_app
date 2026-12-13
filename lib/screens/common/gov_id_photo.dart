import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/gov_id.dart';
import '../../state/auth_provider.dart';
import '../../services/upload_service.dart';
import '../../widgets/ui.dart';
import '../tickets/attach_photo.dart' show FullPhoto;
import 'photo_capture_screen.dart';

/// Government ID PHOTO helpers.
///
/// The photo is stored PROTECTED on Cloudinary: it has no public link. Only an
/// admin can open it, through a link the server makes that stops working after
/// 15 minutes. Once saved it can never be changed or deleted.

/// Asks which ID it is, then camera or gallery, then uploads it.
/// Returns {url, idType} to send to the server, or null if cancelled.
/// [forUserId]: admin adding the photo for an employee.
Future<Map<String, String>?> captureGovIdPhoto(BuildContext context, {String? forUserId}) async {
  final idType = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Which ID is it?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
        for (final t in GovIdType.all)
          ListTile(leading: const Icon(Icons.badge_outlined), title: Text(t.label), onTap: () => Navigator.pop(ctx, t.value)),
      ]),
    ),
  );
  if (idType == null || !context.mounted) return null;

  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Take a photo of the card'),
          subtitle: const Text('Flat on a table, good light, all text readable'),
          onTap: () => Navigator.pop(ctx, 'camera'),
        ),
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, 'gallery')),
      ]),
    ),
  );
  if (source == null || !context.mounted) return null;

  String? path;
  if (source == 'camera') {
    path = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const PhotoCaptureScreen()));
  } else {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90);
    path = file?.path;
  }
  if (path == null || !context.mounted) return null;

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Uploading ID photo…'), duration: Duration(seconds: 60)));
  try {
    final url = await UploadService.uploadPhoto(path, purpose: 'govid', forUserId: forUserId);
    messenger.hideCurrentSnackBar();
    return {'url': url, 'idType': idType};
  } catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showError(context, e);
    return null;
  }
}

/// Employee: add their own ID photo later (if they skipped it at face registration).
Future<void> addMyGovIdPhoto(BuildContext context) async {
  if (!await confirm(context,
      title: 'Add government ID photo',
      message: 'Take a clear photo of your Aadhaar, PAN or other government ID. '
          'It is saved permanently for office paperwork, only admin can see it, and it can NOT be changed later.',
      confirmText: 'Continue')) {
    return;
  }
  if (!context.mounted) return;
  final picked = await captureGovIdPhoto(context);
  if (picked == null || !context.mounted) return;
  try {
    await ApiClient.instance.post('/me/gov-id-photo', picked);
    if (!context.mounted) return;
    await context.read<AuthProvider>().refreshMe();
    if (context.mounted) showMessage(context, 'ID photo saved');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Admin: fetches a short-lived link and shows the ID photo full screen.
Future<void> openGovIdPhoto(BuildContext context, String employeeId, {String? name}) async {
  try {
    final res = await ApiClient.instance.get('/employees/$employeeId/gov-id');
    final photo = res['photo'] as Map?;
    if (!context.mounted) return;
    if (photo == null) {
      showMessage(context, 'No government ID photo saved');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullPhoto(
          url: photo['viewUrl'] as String,
          title: [name, photo['label']].whereType<String>().join(' · '),
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Admin: one row that says whether the ID photo exists, with View / Add.
/// [govIdPhoto] is the employee's `govIdPhoto` from the server (null if none).
class GovIdPhotoTile extends StatelessWidget {
  const GovIdPhotoTile({super.key, required this.employeeId, required this.name, required this.govIdPhoto, this.onAdded, this.dense = true});
  final String employeeId;
  final String name;
  final Map? govIdPhoto;
  final VoidCallback? onAdded;
  final bool dense;

  Future<void> _add(BuildContext context) async {
    if (!await confirm(context,
        title: 'Add ID photo for $name?',
        message: 'Saved permanently for paperwork. It can NOT be changed or deleted later, so make sure the photo is clear.',
        confirmText: 'Continue')) {
      return;
    }
    if (!context.mounted) return;
    final picked = await captureGovIdPhoto(context, forUserId: employeeId);
    if (picked == null || !context.mounted) return;
    try {
      await ApiClient.instance.post('/employees/$employeeId/gov-id-photo', picked);
      if (context.mounted) showMessage(context, 'ID photo saved');
      onAdded?.call();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (govIdPhoto != null) {
      return ListTile(
        dense: dense,
        leading: const Icon(Icons.badge_outlined),
        title: Text('${govIdPhoto!['label'] ?? 'Government ID'} photo'),
        subtitle: const Text('Saved permanently, cannot be changed'),
        trailing: TextButton(onPressed: () => openGovIdPhoto(context, employeeId, name: name), child: const Text('View')),
      );
    }
    return ListTile(
      dense: dense,
      leading: Icon(Icons.badge_outlined, color: theme.colorScheme.error),
      title: const Text('No government ID photo'),
      trailing: TextButton(onPressed: () => _add(context), child: const Text('Add')),
    );
  }
}
