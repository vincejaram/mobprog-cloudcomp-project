import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../config/app_config.dart';
import '../../../models/user_model.dart';

class ProfileActionResult {
  final bool success;
  final String message;
  final UserModel? user;

  const ProfileActionResult({
    required this.success,
    required this.message,
    this.user,
  });

  factory ProfileActionResult.success({
    required String message,
    UserModel? user,
  }) {
    return ProfileActionResult(
      success: true,
      message: message,
      user: user,
    );
  }

  factory ProfileActionResult.failure(String message) {
    return ProfileActionResult(
      success: false,
      message: message,
    );
  }
}

class ApiProfileService {
  Future<UserModel?> getProfile(String uuid) async {
    final uri = Uri.https(
      AppConfig.apiUrl,
      '${AppConfig.stage}/profile',
      {'uuid': uuid},
    );

    final response = await http.get(
      uri,
      headers: {'Content-Type': 'application/json'},
    );

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 && decoded['data'] != null) {
      return UserModel.fromJson(
        decoded['data'] as Map<String, dynamic>,
      );
    }

    return null;
  }

  Future<String> uploadAvatar({
    required String uuid,
    required Uint8List selectedImage,
    String contentType = 'image/jpeg',
  }) async {
    final uri = Uri.https(
      AppConfig.apiUrl,
      '${AppConfig.stage}/profile/avatar',
    );

    final urlResponse = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'uuid': uuid,
        'contentType': contentType,
      }),
    );

    final urlDecoded = jsonDecode(urlResponse.body) as Map<String, dynamic>;

    if (urlResponse.statusCode != 200) {
      throw Exception(
        urlDecoded['message']?.toString() ?? 'Failed to generate upload URL.',
      );
    }

    final uploadUrl = urlDecoded['uploadUrl']?.toString();
    final profilePicUrl = urlDecoded['profilePicUrl']?.toString();

    if (uploadUrl == null ||
        uploadUrl.isEmpty ||
        profilePicUrl == null ||
        profilePicUrl.isEmpty) {
      throw Exception(
        'Invalid avatar upload response from server.',
      );
    }

    final s3Response = await http.put(
      Uri.parse(uploadUrl),
      headers: {'Content-Type': contentType},
      body: selectedImage,
    );

    if (s3Response.statusCode != 200 && s3Response.statusCode != 204) {
      throw Exception('Failed to upload image to storage.');
    }

    final separator = profilePicUrl.contains('?') ? '&' : '?';

    return '$profilePicUrl$separator'
        'v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<ProfileActionResult> updateProfile({
    required String uuid,
    required String username,
    required String firstName,
    required String lastName,
    String? bio,
    String? profilePicUrl,
    bool? showLoggedTasks,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/profile/update',
      );

      final Map<String, dynamic> payload = {
        'uuid': uuid,
        'username': username.trim(),
        'firstName': firstName.trim(),
        'lastName': lastName.trim(),
      };

      if (bio != null) {
        payload['bio'] = bio.trim();
      }

      if (profilePicUrl != null) {
        payload['profilePicUrl'] = profilePicUrl;
      }

      if (showLoggedTasks != null) {
        payload['showLoggedTasks'] = showLoggedTasks;
      }

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && decoded['data'] != null) {
        final updatedUser = UserModel.fromJson(
          decoded['data'] as Map<String, dynamic>,
        );

        return ProfileActionResult.success(
          message:
              decoded['message']?.toString() ?? 'Profile updated successfully',
          user: updatedUser,
        );
      }

      return ProfileActionResult.failure(
        decoded['message']?.toString() ?? 'Failed to update profile.',
      );
    } catch (e) {
      return ProfileActionResult.failure(
        'Network error: unable to reach server.',
      );
    }
  }

  // CHANGE PASSWORD
  Future<ProfileActionResult> changePassword({
    required String uuid,
    required String username,
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/profile/update',
      );

      final payload = {
        'uuid': uuid,
        'username': username.trim(),
        'email': email.trim(),
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      };

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        return ProfileActionResult.success(
          message:
              decoded['message']?.toString() ??
              'Password changed successfully.',
        );
      }

      return ProfileActionResult.failure(
        decoded['message']?.toString() ?? 'Failed to change password.',
      );
    } catch (e) {
      return ProfileActionResult.failure(
        'Network error: unable to reach server.',
      );
    }
  }
}
