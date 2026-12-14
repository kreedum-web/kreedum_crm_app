import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../services/categories.dart';
import '../../widgets/ui.dart';
import '../tickets/attach_photo.dart' show FullPhoto;

/// Only the library images in the "QR code" category, big, ready to show a
/// customer or share. Admin adds them in Quick links & files → Images.
class QrCodesScreen extends StatefulWidget {
  const QrCodesScreen({super.key});

  @override
  State<QrCodesScreen> createState() => _QrCodesScreenState();
}

class _QrCodesScreenState extends State<QrCodesScreen> {
  List<Map<String, dynamic>>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/resources', query: {'kind': 'image', 'category': Categories.qrCode});
      setState(() {
        _items = [for (final r in res['resources'] as List) Map<String, dynamic>.from(r as Map)];
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _share(Map<String, dynamic> r) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Preparing QR…')));
    try {
      final res = await Dio().get<List<int>>(r['url'] as String, options: Options(responseType: ResponseType.bytes));
      messenger.hideCurrentSnackBar();
      await SharePlus.instance.share(ShareParams(
        text: r['title'] as String,
        files: [XFile.fromData(Uint8List.fromList(res.data!), mimeType: 'image/jpeg', name: 'qr_${(r['title'] as String).replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.jpg')],
      ));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not download the QR. Check the internet and try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('QR codes')),
      body: items == null
          ? (_error != null ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()))
          : items.isEmpty
              ? PullToRefresh(
                  onRefresh: _load,
                  child: const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No QR codes yet.\n\nAdmin: add an image in Quick links & files → Images, with category "QR code".',
                        textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    for (final r in items)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FullPhoto(url: r['url'] as String, title: r['title'] as String, actions: [
                                  IconButton(icon: const Icon(Icons.share_outlined), onPressed: () => _share(r)),
                                ]),
                              ),
                            ),
                            child: Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(12),
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: Image.network(r['url'] as String, fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, size: 48))),
                              ),
                            ),
                          ),
                          ListTile(
                            title: Text(r['title'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: r['note'] != null ? Text(r['note'] as String) : null,
                            trailing: FilledButton.tonalIcon(onPressed: () => _share(r), icon: const Icon(Icons.share_outlined), label: const Text('Share')),
                          ),
                        ]),
                      ),
                  ]),
                ),
    );
  }
}
