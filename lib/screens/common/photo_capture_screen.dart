import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// A plain camera (back camera by default) for ticket photos: a bill, a
/// delivered product, damage… Pops the photo's file path, or null.
class PhotoCaptureScreen extends StatefulWidget {
  const PhotoCaptureScreen({super.key});

  @override
  State<PhotoCaptureScreen> createState() => _PhotoCaptureScreenState();
}

class _PhotoCaptureScreenState extends State<PhotoCaptureScreen> {
  List<CameraDescription> _cameras = [];
  int _index = 0;
  CameraController? _camera;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      _cameras = await availableCameras();
      final back = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      _index = back >= 0 ? back : 0;
      await _open();
    } catch (e) {
      setState(() => _error = 'Could not open the camera.');
    }
  }

  Future<void> _open() async {
    final old = _camera;
    setState(() => _camera = null);
    await old?.dispose();
    try {
      final c = CameraController(_cameras[_index], ResolutionPreset.veryHigh, enableAudio: false);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _camera = c);
    } on CameraException catch (e) {
      setState(() => _error = e.code.startsWith('CameraAccessDenied')
          ? 'Camera permission is needed. Open App info → Permissions → Camera → Allow.'
          : 'Could not open the camera.');
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    if (_camera == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await _camera!.takePicture();
      if (mounted) Navigator.pop(context, file.path);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Take photo'),
        actions: [
          if (_cameras.length > 1)
            IconButton(
              tooltip: 'Switch camera',
              icon: const Icon(Icons.cameraswitch_outlined),
              onPressed: () {
                _index = (_index + 1) % _cameras.length;
                _open();
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Center(
              child: _error != null
                  ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center))
                  : _camera == null
                      ? const CircularProgressIndicator(color: Colors.white)
                      : CameraPreview(_camera!),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: SizedBox(
              width: 76,
              height: 76,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero, backgroundColor: Colors.white),
                onPressed: _camera == null || _busy ? null : _shoot,
                child: _busy
                    ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3))
                    : const Icon(Icons.camera_alt, color: Colors.black, size: 32),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
