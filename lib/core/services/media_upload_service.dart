import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';

/// Result envelope for media upload operations.
class MediaUploadResult {
  final bool isSuccess;
  final String? url;
  final String? publicId;
  final int sizeBytes;
  final String? errorMessage;

  const MediaUploadResult.success({
    required this.url,
    required this.publicId,
    required this.sizeBytes,
  })  : isSuccess = true,
        errorMessage = null;

  const MediaUploadResult.failure(this.errorMessage)
      : isSuccess = false,
        url = null,
        publicId = null,
        sizeBytes = 0;
}

/// Service handling evidence media uploads (photos/documents) for municipal tasks.
/// Communicates directly with Cloudinary using an unsigned preset (zero Blaze plan required).
class MediaUploadService {
  final http.Client _client;

  MediaUploadService({http.Client? client}) : _client = client ?? http.Client();

  /// Uploads an image file to Cloudinary.
  ///
  /// [imageFile] - The local image file captured via camera or gallery.
  /// [folder] - Subfolder tag (e.g. 'worker_evidence', 'before_photos', 'after_photos').
  Future<MediaUploadResult> uploadImage(
    File imageFile, {
    String folder = 'worker_evidence',
  }) async {
    if (!await imageFile.exists()) {
      return const MediaUploadResult.failure('Selected media file does not exist on disk.');
    }

    final fileSize = await imageFile.length();
    if (fileSize > AppConstants.maxPhotoSizeBytes) {
      return MediaUploadResult.failure(
        'Image exceeds maximum size limit of ${AppConstants.maxPhotoSizeBytes ~/ (1024 * 1024)} MB.',
      );
    }

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(AppConstants.cloudinaryUploadUrl),
      );

      request.fields['upload_preset'] = AppConstants.cloudinaryUploadPreset;
      request.fields['folder'] = folder;

      final multipartFile = await http.MultipartFile.fromPath(
        'file',
        imageFile.path,
      );
      request.files.add(multipartFile);

      final streamedResponse = await _client.send(request).timeout(
        const Duration(seconds: 45),
        onTimeout: () {
          throw Exception('Media upload timed out after 45 seconds.');
        },
      );

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Map<String, dynamic> data = json.decode(response.body);
        final String secureUrl = data['secure_url'] as String;
        final String publicId = data['public_id'] as String;

        debugPrint('[MediaUploadService] Upload successful: $secureUrl ($fileSize bytes)');
        return MediaUploadResult.success(
          url: secureUrl,
          publicId: publicId,
          sizeBytes: fileSize,
        );
      } else {
        debugPrint('[MediaUploadService] Upload failed: ${response.statusCode} - ${response.body}');
        return MediaUploadResult.failure(
          'Media server responded with status ${response.statusCode}: ${response.reasonPhrase}',
        );
      }
    } catch (e) {
      debugPrint('[MediaUploadService] Upload exception: $e');
      return MediaUploadResult.failure('Failed to upload evidence photo: $e');
    }
  }
}
