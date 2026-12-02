import 'dart:convert';

import 'package:buddy_system/features/models/friend_model.dart';
import 'package:buddy_system/features/models/search_user_model.dart';
import 'package:http/http.dart' as http;

import '../../../config/app_config.dart';

class FriendActionResult {
  final bool success;
  final String message;
  final FriendModel? friend;

  const FriendActionResult({
    required this.success,
    required this.message,
    this.friend,
  });

  factory FriendActionResult.success({
    required String message,
    FriendModel? friend,
  }) {
    return FriendActionResult(success: true, message: message, friend: friend);
  }

  factory FriendActionResult.failure(String message) {
    return FriendActionResult(success: false, message: message);
  }
}

class ApiFriendsService {
  Future<List<FriendModel>> getFriends({
    required String userUuid,
    String? status,
  }) async {
    final queryParams = <String, String>{'userUuid': userUuid};
    if (status != null && status.trim().isNotEmpty) {
      queryParams['status'] = status.trim();
    }

    final uri = Uri.https(
      AppConfig.apiUrl,
      '${AppConfig.stage}/friends',
      queryParams,
    );

    final response = await http.get(
      uri,
      headers: {'Content-Type': 'application/json'},
    );

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 && decoded['friends'] is List) {
      return (decoded['friends'] as List)
          .map((item) => FriendModel.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    throw Exception(
      decoded['message']?.toString() ?? 'Failed to load friends.',
    );
  }

  Future<List<SearchUserModel>> searchUsers({
    required String username,
    String? currentUserUuid,
  }) async {
    final queryParams = <String, String>{'username': username.trim()};
    if (currentUserUuid != null && currentUserUuid.trim().isNotEmpty) {
      queryParams['userUuid'] = currentUserUuid.trim();
    }

    final uri = Uri.https(
      AppConfig.apiUrl,
      '${AppConfig.stage}/users/search',
      queryParams,
    );

    final response = await http.get(
      uri,
      headers: {'Content-Type': 'application/json'},
    );

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode == 200 && decoded['users'] is List) {
      return (decoded['users'] as List)
          .map((item) => SearchUserModel.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    throw Exception(
      decoded['message']?.toString() ?? 'Failed to search users.',
    );
  }

  Future<FriendActionResult> saveFriend({
    required String userUuid,
    required String friendUuid,
    required String friendUsername,
    required String currentUsername,
    String action = 'request',
    String status = 'pending_sent',
    int streakCount = 0,
    bool bidirectional = true,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/friends',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userUuid': userUuid,
          'friendUuid': friendUuid,
          'friendUsername': friendUsername,
          'currentUsername': currentUsername,
          'action': action,
          'status': status,
          'streakCount': streakCount,
          'bidirectional': bidirectional,
        }),
      );

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        final savedFriend = decoded['data'] is Map<String, dynamic>
            ? FriendModel.fromJson(decoded['data'] as Map<String, dynamic>)
            : null;
        return FriendActionResult.success(
          message: decoded['message']?.toString() ?? 'Friend request sent!',
          friend: savedFriend,
        );
      }

      return FriendActionResult.failure(
        decoded['message']?.toString() ?? 'Failed to update friend status.',
      );
    } catch (_) {
      return FriendActionResult.failure(
        'Network error: unable to reach server.',
      );
    }
  }

  Future<FriendActionResult> acceptFriend({
    required String userUuid,
    required String friendUuid,
    required String friendUsername,
    required String currentUsername,
  }) {
    return saveFriend(
      userUuid: userUuid,
      friendUuid: friendUuid,
      friendUsername: friendUsername,
      currentUsername: currentUsername,
      action: 'accept',
      status: 'accepted',
      bidirectional: true,
    );
  }

  Future<FriendActionResult> deleteFriend({
    required String userUuid,
    required String friendUuid,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/friends',
        {
          'userUuid': userUuid,
          'friendUuid': friendUuid,
        },
      );

      final response = await http.delete(
        uri,
        headers: {'Content-Type': 'application/json'},
      );

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200) {
        return FriendActionResult.success(
          message:
              decoded['message']?.toString() ?? 'Friend removed.',
        );
      }

      return FriendActionResult.failure(
        decoded['message']?.toString() ?? 'Failed to remove friend.',
      );
    } catch (_) {
      return FriendActionResult.failure(
        'Network error: unable to reach server.',
      );
    }
  }
}
