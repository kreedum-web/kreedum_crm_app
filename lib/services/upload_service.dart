import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api_client.dart';

/// Uploads a photo straight from the phone to Cloudinary.
///
/// 1. Ask OUR backend for a one-time "signature" (proves the upload is allowed).
/// 2. Send the photo + signature to Cloudinary.
/// 3. Cloudinary returns the photo's link, which we then send to our backend.
/// Our server never handles the image itself, which keeps it fast.
class UploadService {
  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 60),
    receiveTimeout: const Duration(seconds: 60),
  ));

  /// [purpose]: 'face' (registration), 'attendance' (check-in/out selfie), 'profile', 'ticket',
  /// 'library' (admin's image library), 'govid' (government ID card, stored protected).
  /// [forUserId]: only for 'govid' when an admin uploads for an employee.
  static Future<String> uploadPhoto(String filePath, {required String purpose, String? forUserId}) async {
    return _upload(await MultipartFile.fromFile(filePath, filename: 'photo.jpg'), purpose, forUserId: forUserId);
  }

  /// Any file from its path, e.g. a voice note: purpose 'voice' (uploaded as Cloudinary "video").
  static Future<String> uploadFile(String filePath, {required String purpose, required String filename}) async {
    return _upload(await MultipartFile.fromFile(filePath, filename: filename), purpose);
  }

  /// PDFs (and other files) from their bytes. [purpose]: 'document' (ticket PDFs) or 'library_doc'.
  /// Cloudinary's free plan allows up to 10 MB per file.
  static Future<String> uploadBytes(Uint8List bytes, {required String filename, required String purpose}) async {
    if (bytes.length > 10 * 1024 * 1024) throw ApiException('File is too big (max 10 MB).');
    return _upload(MultipartFile.fromBytes(bytes, filename: filename), purpose);
  }

  static Future<String> _upload(MultipartFile file, String purpose, {String? forUserId}) async {
    final res = await ApiClient.instance.get('/uploads/signature', query: {'purpose': purpose, if (forUserId != null) 'for': forUserId});
    final u = Map<String, dynamic>.from(res['upload'] as Map);

    final form = FormData.fromMap({
      'file': file,
      'api_key': u['apiKey'],
      'timestamp': u['timestamp'].toString(),
      'signature': u['signature'],
      'folder': u['folder'],
      // Cloudinary shrinks the photo on arrival; must match what the server signed.
      if (u['transformation'] != null) 'transformation': u['transformation'],
      // 'authenticated' = stored protected (government ID photos). Also part of the signature.
      if (u['type'] != null) 'type': u['type'],
    });

    try {
      final up = await _dio.post(u['uploadUrl'] as String, data: form);
      final url = (up.data as Map)['secure_url'] as String?;
      if (url == null) throw ApiException('Photo upload failed. Please try again.');
      return url;
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = (data is Map && data['error'] is Map) ? (data['error'] as Map)['message'] : null;
      throw ApiException(msg is String ? 'Photo upload failed: $msg' : 'Photo upload failed. Check your internet and try again.');
    }
  }
}
