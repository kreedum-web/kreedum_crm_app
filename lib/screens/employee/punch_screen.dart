import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../services/face_service.dart';
import '../../services/location_service.dart';
import '../../services/upload_service.dart';
import 'face_capture_screen.dart';

/// Check-in or check-out:
/// 1. GPS position  2. two selfies (look straight, then turn head = liveness)
/// 3. face fingerprint  4. upload selfie  5. send to the server, which checks
/// fake GPS, distance from the shop and the face, and records SERVER time.
class PunchScreen extends StatefulWidget {
  const PunchScreen({super.key, required this.checkIn});
  final bool checkIn;

  @override
  State<PunchScreen> createState() => _PunchScreenState();
}

class _PunchScreenState extends State<PunchScreen> {
  String _status = 'Getting your location…';
  String? _error;
  String? _success;
  bool _working = true;

  String get _label => widget.checkIn ? 'Check in' : 'Check out';

  static final _steps = [
    CaptureStep(instruction: 'Look straight at the camera', validate: lookStraight),
    CaptureStep(instruction: 'Now turn your head slightly to one side', validate: headTurned),
  ];

  @override
  void initState() {
    super.initState();
    // Start after the first frame so Navigator is ready.
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    setState(() {
      _working = true;
      _error = null;
      _status = 'Getting your location…';
    });
    try {
      final position = await LocationService.current();
      if (position.isMocked) {
        throw ApiException('Fake location detected. Turn off any location-changing app and try again.');
      }
      if (!mounted) return;

      final photos = await Navigator.push<List<CapturedPhoto>>(
        context,
        MaterialPageRoute(builder: (_) => FaceCaptureScreen(title: _label, steps: _steps)),
      );
      if (photos == null) {
        if (mounted) Navigator.pop(context, false); // went back from the camera
        return;
      }
      final straight = photos.first;

      setState(() => _status = 'Checking your face…');
      final embedding = await FaceService.instance.embedding(straight.check.face!, straight.bytes);

      setState(() => _status = 'Uploading selfie…');
      final photoUrl = await UploadService.uploadPhoto(straight.path, purpose: 'attendance');

      setState(() => _status = 'Saving…');
      final res = await ApiClient.instance.post(widget.checkIn ? '/attendance/check-in' : '/attendance/check-out', {
        'embedding': embedding,
        'photoUrl': photoUrl,
        'lat': position.latitude,
        'lng': position.longitude,
        'accuracy': position.accuracy,
        'isMocked': position.isMocked,
      });
      setState(() {
        _working = false;
        _success = res['message'] as String? ?? 'Done';
      });
    } catch (e) {
      setState(() {
        _working = false;
        _error = e is ApiException ? e.message : 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget body;
    if (_working) {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(_status, style: theme.textTheme.titleMedium),
      ]);
    } else if (_success != null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.check_circle, size: 80, color: Colors.green),
        const SizedBox(height: 16),
        Text(_success!, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 24),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
      ]);
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.error_outline, size: 80, color: theme.colorScheme.error),
        const SizedBox(height: 16),
        Text(_error ?? '', textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        const SizedBox(height: 24),
        FilledButton(onPressed: _run, child: const Text('Try again')),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: Text(_label)),
      body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: body)),
    );
  }
}
