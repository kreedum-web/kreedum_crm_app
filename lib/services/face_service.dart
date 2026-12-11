import 'dart:typed_data';

// Imported with a prefix ("fd.") because the package has its own classes called
// FaceDetector, Face, Point and Size, which would clash with Flutter's names.
import 'package:face_detection_tflite/face_detection_tflite.dart' as fd;

/// What we found in one photo.
class FaceCheck {
  FaceCheck({required this.faceCount, this.face, this.leftEyeOpen, this.rightEyeOpen, this.yaw, this.widthFraction});

  final int faceCount;
  final fd.Face? face; // the face, when exactly one was found
  final double? leftEyeOpen; // 0..1
  final double? rightEyeOpen; // 0..1
  final double? yaw; // head turned left/right, in degrees (0 = looking straight)
  final double? widthFraction; // how much of the photo's width the face fills (0..1)

  bool get eyesOpen => (leftEyeOpen ?? 1) > 0.4 && (rightEyeOpen ?? 1) > 0.4;
  double get absYaw => (yaw ?? 0).abs();
}

/// Face detection and face "fingerprints" (embeddings), all on the phone.
///
/// Uses the face_detection_tflite package: Google MediaPipe models find the face,
/// and a face-recognition model turns it into 256 numbers. Two photos of the same
/// person give numbers that point the same way; the SERVER compares them with the
/// registered face, so a modified app can't just claim "it matched".
class FaceService {
  FaceService._();
  static final FaceService instance = FaceService._();

  fd.FaceDetector? _detector;
  Future<fd.FaceDetector>? _loading;

  /// Loads the models once (takes a second the first time), then reuses them.
  Future<fd.FaceDetector> _get() async {
    if (_detector != null) return _detector!;
    _loading ??= fd.FaceDetector.create(model: fd.FaceDetectionModel.frontCamera);
    try {
      _detector = await _loading!;
      return _detector!;
    } catch (e) {
      _loading = null; // allow a retry next time instead of failing forever
      rethrow;
    }
  }

  /// Call early (e.g. when the Home tab opens) so the first check-in is faster.
  Future<void> warmUp() async {
    try {
      await _get();
    } catch (_) {/* the real call will show the error */}
  }

  /// Finds faces in a JPEG photo and reads eyes / head angle.
  Future<FaceCheck> analyze(Uint8List jpegBytes) async {
    final detector = await _get();
    // "full" mode is needed for eye-open and head-turn readings.
    final faces = await detector.detectFacesFromBytes(jpegBytes, mode: fd.FaceDetectionMode.full);
    if (faces.length != 1) return FaceCheck(faceCount: faces.length);
    final f = faces.first;
    return FaceCheck(
      faceCount: 1,
      face: f,
      leftEyeOpen: f.leftEyeOpenProbability,
      rightEyeOpen: f.rightEyeOpenProbability,
      yaw: f.headEulerAngleY,
      widthFraction: f.widthFraction,
    );
  }

  /// The 256-number fingerprint of [face] in [jpegBytes].
  Future<List<double>> embedding(fd.Face face, Uint8List jpegBytes) async {
    final detector = await _get();
    final Float32List vector = await detector.getFaceEmbedding(face, jpegBytes);
    return vector.map((v) => v.toDouble()).toList();
  }
}
