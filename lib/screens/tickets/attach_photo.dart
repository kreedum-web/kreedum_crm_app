import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/upload_service.dart';
import '../../widgets/ui.dart';
import '../common/photo_capture_screen.dart';

/// Asks "Camera, Gallery or PDF?", uploads the file, and returns the attachment
/// ({url, name, type}) to send with a ticket, status change or comment. Null if cancelled.
/// Set [allowPdf] to false where only pictures make sense.
Future<Map<String, String>?> pickAttachment(BuildContext context, {bool allowPdf = true, String photoPurpose = 'ticket', String pdfPurpose = 'document'}) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(ctx, 'camera')),
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Photo from gallery'), onTap: () => Navigator.pop(ctx, 'gallery')),
        if (allowPdf)
          ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: const Text('PDF document'), onTap: () => Navigator.pop(ctx, 'pdf')),
      ]),
    ),
  );
  if (source == null || !context.mounted) return null;
  if (source == 'pdf') return pickPdf(context, purpose: pdfPurpose);

  String? path;
  if (source == 'camera') {
    path = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const PhotoCaptureScreen()));
  } else {
    // Android's photo picker: no storage permission needed.
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
    path = file?.path;
  }
  if (path == null || !context.mounted) return null;
  return _uploading(context, () => UploadService.uploadPhoto(path!, purpose: photoPurpose), name: 'photo', type: 'image');
}

/// Old name kept so existing screens still work.
Future<Map<String, String>?> pickTicketPhoto(BuildContext context) => pickAttachment(context);

/// Lets the person choose a PDF from their phone and uploads it.
Future<Map<String, String>?> pickPdf(BuildContext context, {String purpose = 'document'}) async {
  // Returns an empty list (or null on some versions) when the person cancels.
  final List<PlatformFile> files = (await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'])) ?? const [];
  if (files.isEmpty || !context.mounted) return null;
  final f = files.first;
  final bytes = await f.readAsBytes();
  if (!context.mounted) return null;
  return _uploading(context, () => UploadService.uploadBytes(bytes, filename: f.name, purpose: purpose), name: f.name, type: 'pdf');
}

Future<Map<String, String>?> _uploading(BuildContext context, Future<String> Function() upload, {required String name, required String type}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(content: Text(type == 'pdf' ? 'Uploading PDF…' : 'Uploading photo…'), duration: const Duration(seconds: 60)));
  try {
    final url = await upload();
    messenger.hideCurrentSnackBar();
    return {'url': url, 'name': name, 'type': type};
  } catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showError(context, e);
    return null;
  }
}

/// Opens a link (or a PDF) in the phone's browser / PDF viewer.
/// (Android 11+ also needs the link type listed under <queries> in AndroidManifest.xml.)
Future<void> openExternal(BuildContext context, String url) async {
  bool ok;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    showMessage(context, url.startsWith('tel:') ? 'Could not open the dialer' : 'Could not open the link');
  }
}

bool isPdf(Map<String, dynamic> a) => a['type'] == 'pdf' || (a['url'] as String? ?? '').toLowerCase().endsWith('.pdf');

/// Row of attachments: photo thumbnails and PDF tiles. Tap a photo to view it
/// full screen, a PDF to open it. Optional remove button.
class AttachmentStrip extends StatelessWidget {
  const AttachmentStrip({super.key, required this.attachments, this.onRemove, this.size = 72});
  final List<Map<String, dynamic>> attachments;
  final void Function(int index)? onRemove;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final a = attachments[i];
          final url = a['url'] as String;
          final Widget tile = isPdf(a)
              ? GestureDetector(
                  onTap: () => openExternal(context, url),
                  child: Container(
                    width: size * 1.6,
                    height: size,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: theme.colorScheme.errorContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(10)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.picture_as_pdf, color: theme.colorScheme.error, size: size * 0.35),
                      Text(a['name'] as String? ?? 'PDF', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                )
              : GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FullPhoto(url: url))),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(url, width: size, height: size, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: size, height: size, color: Colors.black12, child: const Icon(Icons.broken_image_outlined))),
                  ),
                );
          return Stack(children: [
            tile,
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

class FullPhoto extends StatelessWidget {
  const FullPhoto({super.key, required this.url, this.actions = const [], this.title});
  final String url;
  final List<Widget> actions;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, actions: actions, title: title == null ? null : Text(title!)),
      body: Center(
        child: InteractiveViewer(
          maxScale: 6,
          child: Image.network(
            url,
            loadingBuilder: (_, child, p) => p == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (_, __, ___) => const Text('Photo could not load', style: TextStyle(color: Colors.white)),
          ),
        ),
      ),
    );
  }
}
