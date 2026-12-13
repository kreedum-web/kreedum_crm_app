import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/upload_service.dart';
import '../../widgets/ui.dart';
import '../common/photo_capture_screen.dart';

/// Asks "Camera or Gallery?", uploads the photo, and returns the attachment
/// ({url, name}) to send with a ticket, status change or comment. Null if cancelled.
Future<Map<String, String>?> pickTicketPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(ctx, 'camera')),
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, 'gallery')),
      ]),
    ),
  );
  if (source == null || !context.mounted) return null;

  String? path;
  if (source == 'camera') {
    path = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const PhotoCaptureScreen()));
  } else {
    // Android's photo picker: no storage permission needed.
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
    path = file?.path;
  }
  if (path == null || !context.mounted) return null;

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Uploading photo…'), duration: Duration(seconds: 30)));
  try {
    final url = await UploadService.uploadPhoto(path, purpose: 'ticket');
    messenger.hideCurrentSnackBar();
    return {'url': url, 'name': 'photo'};
  } catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showError(context, e);
    return null;
  }
}

/// Row of photo thumbnails; tap to view full screen; optional remove button.
class AttachmentStrip extends StatelessWidget {
  const AttachmentStrip({super.key, required this.attachments, this.onRemove, this.size = 72});
  final List<Map<String, dynamic>> attachments;
  final void Function(int index)? onRemove;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final url = attachments[i]['url'] as String;
          return Stack(children: [
            GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _FullPhoto(url: url))),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(url, width: size, height: size, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(width: size, height: size, color: Colors.black12, child: const Icon(Icons.broken_image_outlined))),
              ),
            ),
            if (onRemove != null)
              Positioned(
                right: 2,
                top: 2,
                child: GestureDetector(
                  onTap: () => onRemove!(i),
                  child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _FullPhoto extends StatelessWidget {
  const _FullPhoto({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(child: InteractiveViewer(child: Image.network(url))),
    );
  }
}
