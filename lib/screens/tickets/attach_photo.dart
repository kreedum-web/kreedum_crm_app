import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../services/categories.dart';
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
        ListTile(
          leading: const Icon(Icons.collections_bookmark_outlined),
          title: const Text('From Quick links & files'),
          subtitle: const Text('QR codes, catalogues, price lists saved in the app'),
          onTap: () => Navigator.pop(ctx, 'library'),
        ),
      ]),
    ),
  );
  if (source == null || !context.mounted) return null;
  if (source == 'pdf') return pickPdf(context, purpose: pdfPurpose);
  if (source == 'library') return pickFromLibrary(context, allowPdf: allowPdf);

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

/// Picks an image or PDF already saved in Quick links & files (no new upload).
Future<Map<String, String>?> pickFromLibrary(BuildContext context, {bool allowPdf = true}) async {
  List<Map<String, dynamic>> items;
  try {
    await Categories.load(Categories.library).catchError((_) => <Category>[]);
    final res = await ApiClient.instance.get('/resources');
    items = [
      for (final r in res['resources'] as List)
        if ((r as Map)['kind'] == 'image' || (allowPdf && r['kind'] == 'pdf')) Map<String, dynamic>.from(r),
    ];
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
  if (!context.mounted) return null;
  final picked = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LibraryPickSheet(items: items),
  );
  if (picked == null) return null;
  return {
    'url': picked['url'] as String,
    'name': picked['title'] as String? ?? 'file',
    'type': picked['kind'] == 'pdf' ? 'pdf' : 'image',
  };
}

class _LibraryPickSheet extends StatefulWidget {
  const _LibraryPickSheet({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  State<_LibraryPickSheet> createState() => _LibraryPickSheetState();
}

class _LibraryPickSheetState extends State<_LibraryPickSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.items.where((r) {
      if (q.isEmpty) return true;
      final cat = Categories.nameOf(Categories.library, r['category'] as String? ?? 'other');
      return [r['title'], r['note'], cat].whereType<String>().any((t) => t.toLowerCase().contains(q));
    }).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(alignment: Alignment.centerLeft, child: Text('Quick links & files', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name or category', isDense: true),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Nothing here. Admin adds files in Settings → Quick links & files.'))
                : ListView(children: [
                    for (final r in list)
                      ListTile(
                        leading: r['kind'] == 'pdf'
                            ? const Icon(Icons.picture_as_pdf, color: Colors.red)
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.network(r['url'] as String, width: 44, height: 44, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined)),
                              ),
                        title: Text(r['title'] as String? ?? ''),
                        subtitle: Text(Categories.nameOf(Categories.library, r['category'] as String? ?? 'other')),
                        onTap: () => Navigator.pop(context, r),
                      ),
                  ]),
          ),
        ]),
      ),
    );
  }
}

/// Downloads a photo or PDF from a ticket and opens the share sheet (WhatsApp etc.).
Future<void> shareAttachment(BuildContext context, Map<String, dynamic> a) async {
  final url = a['url'] as String?;
  if (url == null) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Preparing to share…'), duration: Duration(seconds: 30)));
  try {
    final res = await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    messenger.hideCurrentSnackBar();
    final pdf = isPdf(a);
    final base = (a['name'] as String? ?? (pdf ? 'document' : 'photo')).replaceAll(RegExp(r'[^A-Za-z0-9._ -]+'), '_');
    final name = pdf ? (base.toLowerCase().endsWith('.pdf') ? base : '$base.pdf') : (base.contains('.') ? base : '$base.jpg');
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(Uint8List.fromList(res.data!), mimeType: pdf ? 'application/pdf' : 'image/jpeg', name: name)],
    ));
  } catch (_) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Could not download the file. Check the internet and try again.')));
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
    // Voice notes are shown with their own player, not in this strip.
    final list = attachments.where((a) => a['type'] != 'audio' && a['url'] != null).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final a = list[i];
          final url = a['url'] as String;
          final Widget tile = isPdf(a)
              ? GestureDetector(
                  onTap: () => openExternal(context, url),
                  onLongPress: () => shareAttachment(context, a), // share on WhatsApp etc.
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
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FullPhoto(url: url, actions: [
                        IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined), onPressed: () => shareAttachment(context, a)),
                      ]),
                    ),
                  ),
                  onLongPress: () => shareAttachment(context, a),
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
                  onTap: () => onRemove!(attachments.indexOf(a)),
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
