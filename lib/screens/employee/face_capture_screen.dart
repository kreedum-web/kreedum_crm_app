import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../services/face_service.dart';

/// One photo taken during capture, with what the face check found.
class CapturedPhoto {
  CapturedPhoto({required this.path, required this.bytes, required this.check});
  final String path;
  final Uint8List bytes;
  final FaceCheck check;
}

/// One instruction ("Look straight at the camera") and the rule its photo must pass.
/// [validate] returns an error message to show, or null if the photo is good.
class CaptureStep {
  const CaptureStep({required this.instruction, required this.validate});
  final String instruction;
  final String? Function(FaceCheck check, List<CapturedPhoto> previous) validate;
}

// ---- Ready-made rules ------------------------------------------------------

/// Problems every photo must avoid.
String? basicFaceProblem(FaceCheck c) {
  if (c.faceCount == 0) return 'No face found. Hold the phone at eye level in good light.';
  if (c.faceCount > 1) return 'Only you should be in the photo.';
  if ((c.widthFraction ?? 1) < 0.2) return 'Come a little closer to the camera.';
  return null;
}

/// Looking straight with eyes open (used for registration and check-in).
String? lookStraight(FaceCheck c, List<CapturedPhoto> _) {
  final basic = basicFaceProblem(c);
  if (basic != null) return basic;
  if (c.absYaw > 15) return 'Look straight at the camera.';
  if (!c.eyesOpen) return 'Keep your eyes open.';
  return null;
}

/// Liveness: the head must turn compared with the previous (straight) photo.
/// A printed photo or a photo on another phone can't do this.
String? headTurned(FaceCheck c, List<CapturedPhoto> previous) {
  final basic = basicFaceProblem(c);
  if (basic != null) return basic;
  if (c.yaw == null) return null; // angle not available on this phone: don't block the person
  final before = previous.isEmpty ? 0.0 : previous.last.check.absYaw;
  if (c.absYaw < 15 || c.absYaw - before < 10) return 'Turn your head a bit more to the side.';
  return null;
}

// ---- The screen ------------------------------------------------------------

/// Opens the front camera and walks through [steps]. Pops the photos when all
/// steps pass, or null if the person goes back.
class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key, required this.title, required this.steps});
  final String title;
  final List<CaptureStep> steps;

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen> {
  CameraController? _camera;
  String? _cameraError;
  final List<CapturedPhoto> _photos = [];
  bool _busy = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _openCamera();
    FaceService.instance.warmUp(); // load the face models while the camera starts
  }

  Future<void> _openCamera() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        front,
        ResolutionPreset.high, // 720p: sharp enough for the face, small enough to upload fast
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize(); // Android asks for camera permission here the first time
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } on CameraException catch (e) {
      setState(() => _cameraError = e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt'
          ? 'Camera permission is needed. Open App info → Permissions → Camera → Allow.'
          : 'Could not open the camera (${e.description ?? e.code}).');
    } catch (e) {
      setState(() => _cameraError = 'Could not open the camera.');
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null || _busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final file = await camera.takePicture();
      final bytes = await file.readAsBytes();
      final check = await FaceService.instance.analyze(bytes);
      final step = widget.steps[_photos.length];
      final problem = step.validate(check, _photos);
      if (problem != null) {
        setState(() => _problem = problem);
        return;
      }
      _photos.add(CapturedPhoto(path: file.path, bytes: bytes, check: check));
      if (_photos.length == widget.steps.length) {
        if (mounted) Navigator.pop(context, _photos);
        return;
      }
      setState(() {}); // next step
    } catch (e) {
      setState(() => _problem = 'Something went wrong reading the photo. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stepIndex = _photos.length.clamp(0, widget.steps.length - 1);
    final step = widget.steps[stepIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
      ),
      body: SafeArea(
        child: Column(children: [
          // Step dots: ● ● ○
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.steps.length; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _photos.length ? Colors.greenAccent : (i == _photos.length ? Colors.white : Colors.white24),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(step.instruction,
                textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: Colors.white)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Center(
              child: _cameraError != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_cameraError!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                    )
                  : _camera == null
                      ? const CircularProgressIndicator(color: Colors.white)
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: CameraPreview(_camera!),
                        ),
            ),
          ),
          SizedBox(
            height: 56,
            child: Center(
              child: _problem == null
                  ? const Text('Good light on your face · no cap or sunglasses',
                      style: TextStyle(color: Colors.white70))
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(_problem!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.amberAccent, fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: SizedBox(
              width: 76,
              height: 76,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero, backgroundColor: Colors.white),
                onPressed: _camera == null || _busy ? null : _capture,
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
