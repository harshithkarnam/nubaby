import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class CloudinaryService {
  // CONFIGURATION: Replace these with your Cloudinary credentials.
  // Ensure you create an Unsigned Upload Preset in your Cloudinary Settings > Upload tab.
  static const String cloudName = 'djjj936uw';
  static const String uploadPreset = 'nubaby';

  /// Uploads a file to Cloudinary and returns the secure URL.
  /// Falls back to local path if configuration is default or upload fails.
  static Future<String?> uploadImage(File file) async {
    if (cloudName == 'CHANGE_ME' || uploadPreset == 'CHANGE_ME') {
      debugPrint('Cloudinary config not set. Using local file path.');
      return file.path;
    }

    try {
      final url = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final response = await request.send();
      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final Map<String, dynamic> jsonMap = jsonDecode(responseData);
        final String? secureUrl = jsonMap['secure_url'];
        debugPrint('Cloudinary upload success: $secureUrl');
        return secureUrl;
      } else {
        final responseData = await response.stream.bytesToString();
        debugPrint('Cloudinary upload failed: ${response.statusCode} - $responseData');
        return file.path; // Fallback to local path on API failure
      }
    } catch (e) {
      debugPrint('Error uploading to Cloudinary: $e');
      return file.path; // Fallback to local path on exception
    }
  }
}
