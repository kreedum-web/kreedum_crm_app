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

/// Asks "Camera, Gallery, PDF or Quick links?", uploads the files, and returns the
/// attachments ({url, name, type}) to send with a ticket, status change or comment.
/// Gallery, PDFs and Quick links let you choose MANY at once (up to [max]).
/// Empty list if cancelled. Set [allowPdf] to false where only pictures make sense.
Future<List<Map<String, String>>> pickAttachments(
  BuildContext context, {
  int max = 10,
  bool allowPdf = true,
  bool allowLibrary = true,
  bool allowLinks = true,
  String photoPurpose = 'ticket',
  String pdfPurpose = 'document',
}) async {
  if (max <= 0) {
    showMessage(context, 'Up to 10 files at a time. Remove one to add more.');
    return const [];
  }
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(ctx, 'camera')),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Photos from gallery'),
          subtitle: max > 1 ? Text('Choose one or many (up to $max)') : null,
          onTap: () => Navigator.pop(ctx, 'gallery'),
        ),
        if (allowPdf)
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('PDF documents'),
            subtitle: max > 1 ? const Text('Choose one or many') : null,
            onTap: () => Navigator.pop(ctx, 'pdf'),
          ),
        if (allowLibrary)
          ListTile(
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: const Text('From Quick links & files'),
            subtitle: const Text('QR codes, catalogues, price lists, links: tick many'),
            onTap: () => Navigator.pop(ctx, 'library'),
          ),
      ]),
    ),
  );
  if (source == null || !context.mounted) return const [];
  if (source == 'pdf') return pickPdfs(context, purpose: pdfPurpose, max: max);
  if (source == 'library') return pickFromLibrary(context, allowPdf: allowPdf, allowLinks: allowLinks, max: max);

  List<String> paths;
  if (source == 'camera') {
    final path = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const PhotoCaptureScreen()));
    paths = [if (path != null) path];
  } else {
    // Android's photo picker: no storage permission needed. Many at once.
    final List<XFile> files;
    if (max == 1) {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
      files = [if (f != null) f];
    } else {
      files = await ImagePicker().pickMultiImage(maxWidth: 2000, imageQuality: 85);
    }
    paths = files.map((f) => f.path).toList();
  }
  if (paths.isEmpty || !context.mounted) return const [];
  if (paths.length > max) {
    showMessage(context, 'Only the first $max photos were added');
    paths = paths.take(max).toList();
  }
  return _uploadAll(context, [
    for (final path in paths) (name: 'photo', type: 'image', upload: () => UploadService.uploadPhoto(path, purpose: photoPurpose)),
  ]);
}

/// One file at a time (older screens). Null if cancelled.
Future<Map<String, String>?> pickAttachment(BuildContext context, {bool allowPdf = true, String photoPurpose = 'ticket', String pdfPurpose = 'document'}) async {
  final list = await pickAttachments(context, max: 1, allowPdf: allowPdf, photoPurpose: photoPurpose, pdfPurpose: pdfPurpose);
  return list.isEmpty ? null : list.first;
}

/// Old name kept so existing screens still work.
Future<Map<String, String>?> pickTicketPhoto(BuildContext context) => pickAttachment(context);

/// Lets the person choose PDFs from their phone (one or many) and uploads them.
Future<List<Map<String, String>>> pickPdfs(BuildContext context, {String purpose = 'document', int max = 10}) async {
  // Returns an empty list (or null on some versions) when the person cancels.
  List<PlatformFile> files =
      (await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], allowMultiple: max > 1)) ?? const [];
  if (files.isEmpty || !context.mounted) return const [];
  if (files.length > max) {
    showMessage(context, 'Only the first $max PDFs were added');
    files = files.take(max).toList();
  }
  return _uploadAll(context, [
    for (final f in files)
      (
        name: f.name,
        type: 'pdf',
        upload: () async => UploadService.uploadBytes(await f.readAsBytes(), filename: f.name, purpose: purpose),
      ),
  ]);
}

/// One PDF (older screens). Null if cancelled.
Future<Map<String, String>?> pickPdf(BuildContext context, {String purpose = 'document'}) async {
  final list = await pickPdfs(context, purpose: purpose, max: 1);
  return list.isEmpty ? null : list.first;
}

typedef _Upload = ({String name, String type, Future<String> Function() upload});

/// Uploads one after another, showing "Uploading 2 of 5…". Returns the ones that worked.
Future<List<Map<String, String>>> _uploadAll(BuildContext context, List<_Upload> jobs) async {
  final messenger = ScaffoldMessenger.of(context);
  final done = <Map<String, String>>[];
  var failed = 0;
  Object? lastError;
  for (var i = 0; i < jobs.length; i++) {
    final job = jobs[i];
    final what = job.type == 'pdf' ? 'PDF' : 'photo';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(jobs.length == 1 ? 'Uploading $what…' : 'Uploading ${i + 1} of ${jobs.length}…'),
        duration: const Duration(seconds: 60),
      ));
    try {
      done.add({'url': await job.upload(), 'name': job.name, 'type': job.type});
    } catch (e) {
      failed++;
      lastError = e;
    }
  }
  messenger.hideCurrentSnackBar();
  if (failed > 0 && context.mounted) {
    if (jobs.length == 1) {
      showError(context, lastError!);
    } else {
      showMessage(context, '$failed of ${jobs.length} files could not be uploaded. Check the internet and try again.');
    }
  }
  return done;
}

/// Picks images, PDFs and links already saved in Quick links & files (no new upload).
/// Tick as many as you like (up to [max]).
Future<List<Map<String, String>>> pickFromLibrary(BuildContext context, {bool allowPdf = true, bool allowLinks = true, int max = 10}) async {
  List<Map<String, dynamic>> items;
  try {
    await Categories.load(Categories.library).catchError((_) => <Category>[]);
    final res = await ApiClient.instance.get('/resources');
    items = [
      for (final r in res['resources'] as List)
        if ((r as Map)['kind'] == 'image' || (allowPdf && r['kind'] == 'pdf') || (allowLinks && r['kind'] == 'link'))
          Map<String, dynamic>.from(r),
    ];
  } catch (e) {
    if (context.mounted) showError(context, e);
    return const [];
  }
  if (!context.mounted) return const [];
  final picked = await showModalBottomSheet<List<Map<String, dynamic>>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LibraryPickSheet(items: items, max: max),
  );
  return [
    for (final r in picked ?? const <Map<String, dynamic>>[])
      {
        'url': r['url'] as String,
        'name': r['title'] as String? ?? 'file',
        'type': switch (r['kind']) { 'pdf' => 'pdf', 'link' => 'link', _ => 'image' },
      },
  ];
}

class _LibraryPickSheet extends StatefulWidget {
  const _LibraryPickSheet({required this.items, required this.max});
  final List<Map<String, dynamic>> items;
  final int max;

  @override
  State<_LibraryPickSheet> createState() => _LibraryPickSheetState();
}

class _LibraryPickSheetState extends State<_LibraryPickSheet> {
  String _q = '';
  final List<Map<String, dynamic>> _chosen = []; // in the order they were ticked

  bool _isChosen(Map r) => _chosen.any((c) => c['id'] == r['id']);

  void _toggle(Map<String, dynamic> r) {
    if (widget.max == 1) {
      Navigator.pop(context, [r]); // only one allowed: pick it straight away
      return;
    }
    setState(() {
      if (_isChosen(r)) {
        _chosen.removeWhere((c) => c['id'] == r['id']);
      } else if (_chosen.length < widget.max) {
        _chosen.add(r);
      } else {
        showMessage(context, 'Up to ${widget.max} at a time');
      }
    });
  }

  Widget _leading(Map r) => switch (r['kind']) {
        'pdf' => const Icon(Icons.picture_as_pdf, color: Colors.red),
        'link' => const Icon(Icons.link, color: Color(0xFF2C62E0)),
        _ => ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.network(r['url'] as String, width: 44, height: 44, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined)),
          ),
      };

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
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              const Expanded(child: Text('Quick links & files', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
              if (widget.max > 1) Text('Tick one or many', style: Theme.of(context).textTheme.bodySmall),
            ]),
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
                        leading: _leading(r),
                        title: Text(r['title'] as String? ?? ''),
                        subtitle: Text(Categories.nameOf(Categories.library, r['category'] as String? ?? 'other')),
                        trailing: widget.max > 1 ? Checkbox(value: _isChosen(r), onChanged: (_) => _toggle(r)) : null,
                        selected: _isChosen(r),
                        onTap: () => _toggle(r),
                      ),
                  ]),
          ),
          if (widget.max > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _chosen.isEmpty ? null : () => Navigator.pop(context, _chosen),
                  icon: const Icon(Icons.check),
                  label: Text(_chosen.isEmpty ? 'Tick the ones to add' : 'Add ${_chosen.length}'),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Downloads a photo or PDF from a ticket and opens the share sheet (WhatsApp etc.).
/// A link is shared as text.
Future<void> shareAttachment(BuildContext context, Map<String, dynamic> a) async {
  final url = a['url'] as String?;
  if (url == null) return;
  if (a['type'] == 'link') {
    final name = a['name'] as String?;
    await SharePlus.instance.share(ShareParams(text: name == null || name.isEmpty ? url : '$name\n$url'));
    return;
  }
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

bool isPdf(Map<String, dynamic> a) => a['type'] == 'pdf' || (a['type'] != 'link' && (a['url'] as String? ?? '').toLowerCase().endsWith('.pdf'));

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
          final Widget tile = a['type'] == 'link'
              ? GestureDetector(
                  onTap: () => openExternal(context, url),
                  onLongPress: () => shareAttachment(context, a), // share the link on WhatsApp etc.
                  child: Container(
                    width: size * 1.6,
                    height: size,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(10)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.link, color: theme.colorScheme.primary, size: size * 0.35),
                      Text(a['name'] as String? ?? 'Link', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                )
              : isPdf(a)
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
