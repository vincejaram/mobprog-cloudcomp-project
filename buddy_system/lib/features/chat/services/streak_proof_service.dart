import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../config/app_config.dart';
import '../../../models/chat.dart';

class StreakData {
  final String uuid;
  final int currentStreak;
  final int longestStreak;
  final String? lastCompletedDate;
  final int freezeBalance;
  final int restoreBalance;
  final String streakStatus;
  final int qualificationStreak;
  final int brokenStreak;
  final String? brokenDate;
  final String? brokenLastCompletedDate;

  const StreakData({
    required this.uuid,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastCompletedDate,
    this.freezeBalance = 0,
    this.restoreBalance = 0,
    this.streakStatus = 'inactive',
    this.qualificationStreak = 0,
    this.brokenStreak = 0,
    this.brokenDate,
    this.brokenLastCompletedDate,
  });

  /// Backend activates the streak (currentStreak >= 1, streakStatus == 'active')
  /// once the 3-day qualification phase is completed.
  bool get isStreakUnlocked =>
      streakStatus == 'active' || currentStreak > 0;

  bool get canUseFreeze {
    if (freezeBalance <= 0 || currentStreak <= 0 || lastCompletedDate == null) {
      return false;
    }
    final last = DateTime.tryParse(lastCompletedDate!);
    if (last == null) return false;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final diff =
        todayDate.difference(DateTime(last.year, last.month, last.day)).inDays;
    return diff == 2;
  }

  bool get canUseRestore {
    if (restoreBalance <= 0) return false;
    // Case 1: User already completed today's task after missing yesterday
    if (brokenStreak > 0) return true;
    // Case 2: Active streak where yesterday was missed and today isn't done yet
    if (lastCompletedDate == null || currentStreak <= 0) return false;
    final last = DateTime.tryParse(lastCompletedDate!);
    if (last == null) return false;
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final diff =
        todayDate.difference(DateTime(last.year, last.month, last.day)).inDays;
    return diff == 2;
  }

  factory StreakData.fromJson(Map<String, dynamic> json) {
    return StreakData(
      uuid: json['uuid']?.toString() ?? '',
      currentStreak:
          int.tryParse(json['currentStreak']?.toString() ?? '0') ?? 0,
      longestStreak:
          int.tryParse(json['longestStreak']?.toString() ?? '0') ?? 0,
      lastCompletedDate: json['lastCompletedDate']?.toString(),
      freezeBalance:
          int.tryParse(json['freezeBalance']?.toString() ?? '0') ?? 0,
      restoreBalance:
          int.tryParse(json['restoreBalance']?.toString() ?? '0') ?? 0,
      streakStatus: json['streakStatus']?.toString() ?? 'inactive',
      qualificationStreak:
          int.tryParse(json['qualificationStreak']?.toString() ?? '0') ?? 0,
      brokenStreak:
          int.tryParse(json['brokenStreak']?.toString() ?? '0') ?? 0,
      brokenDate: json['brokenDate']?.toString(),
      brokenLastCompletedDate: json['brokenLastCompletedDate']?.toString(),
    );
  }
}

class StreakProofService {
  static const String _proofSubmissionPath = '/proof_submission';
  static const String _proofApprovalPath = '/proof_approval';
  static const String _streakCounterPath = '/streak';
  static const String _streakFreezePath = '/streak/freeze';
  static const String _streakRestorePath = '/streak/restore';
  static const String _getStreakMessagePath = '/streak-messages';
  static const String _sendStreakMessagePath = '/streak-messages';

  /// Matches Python's build_pair_chat_id(user_a, user_b)
  static String buildPairChatId(String userA, String userB) {
    final ordered = [userA, userB]..sort();
    return '${ordered[0]}_${ordered[1]}';
  }

  /// Only used on POST requests so GET requests remain CORS simple requests
  /// and skip browser OPTIONS preflight checks.
  Map<String, String> _jsonHeaders({String? userUuid}) => const {
        'Content-Type': 'application/json',
      };

  /// 1. GET /streak-messages?userUuid=...&buddyUuid=...&limit=50
  Future<List<ChatMessage>> fetchStreakMessages({
    required String userUuid,
    required String buddyUuid,
    int limit = 50,
  }) async {
    final chatId = buildPairChatId(userUuid, buddyUuid);
    final uri = Uri.parse('${AppConfig.baseUrl}$_getStreakMessagePath').replace(
      queryParameters: {
        'chatId': chatId,
        'userUuid': userUuid,
        'buddyUuid': buddyUuid,
        'limit': limit.toString(),
      },
    );

    final res = await http.get(uri);
    final data = _decodeBody(res.body);

    if (res.statusCode == 200 && data['messages'] is List) {
      final rawList = data['messages'] as List;
      return rawList.map((raw) {
        final item = Map<String, dynamic>.from(raw as Map);
        final msgType = item['messageType']?.toString() ?? 'text';

        ProofStatus status = ProofStatus.none;
        if (msgType == 'proof_pending') {
          status = ProofStatus.pending;
        } else if (msgType == 'proof_approved') {
          status = ProofStatus.approved;
        } else if (msgType == 'proof_rejected') {
          status = ProofStatus.rejected;
        }

        return ChatMessage(
          id: item['messageId']?.toString() ?? DateTime.now().toString(),
          senderId: item['senderUuid']?.toString() ?? '',
          text: item['messageText']?.toString() ?? '',
          timestamp: DateTime.tryParse(item['createdAt']?.toString() ?? '') ??
              DateTime.now(),
          proofStatus: status,
        );
      }).toList();
    }

    throw Exception(data['message'] ?? 'Failed to load chat messages.');
  }

  /// 2. POST /streak-messages
  Future<ChatMessage> sendStreakMessage({
    required String senderUuid,
    required String buddyUuid,
    required String messageText,
    String messageType = 'text',
    int streakSnapshot = 0,
    String? imagePath,
    String? proofImageKey,
    String? taskId,
    String? taskCategory,
    String? taskTitle,
    ProofStatus proofStatus = ProofStatus.none,
  }) async {
    final chatId = buildPairChatId(senderUuid, buddyUuid);
    final uri = Uri.parse('${AppConfig.baseUrl}$_sendStreakMessagePath');

    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: senderUuid),
      body: jsonEncode({
        'chatId': chatId,
        'senderUuid': senderUuid,
        'buddyUuid': buddyUuid,
        'messageText': messageText,
        'messageType': messageType,
        'streakSnapshot': streakSnapshot,
      }),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode == 200) {
      final saved = data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : <String, dynamic>{};

      return ChatMessage(
        id: saved['messageId']?.toString() ?? DateTime.now().toString(),
        senderId: senderUuid,
        text: messageText,
        timestamp: DateTime.tryParse(saved['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        imagePath: imagePath,
        proofImageKey: proofImageKey,
        taskId: taskId,
        taskCategory: taskCategory,
        taskTitle: taskTitle,
        proofStatus: proofStatus,
      );
    }

    throw Exception(data['message'] ?? 'Failed to send message.');
  }

  /// 3. GET /streak/status?uuid=<uuid> (with fallback to GET /streak?uuid=<uuid>)
  Future<StreakData> fetchStreak(String uuid) async {
    try {
      final statusUri =
          Uri.parse('${AppConfig.baseUrl}$_streakCounterPath/status')
              .replace(queryParameters: {'uuid': uuid});
      final statusRes = await http.get(statusUri);

      if (statusRes.statusCode == 200) {
        final statusData = _decodeBody(statusRes.body);
        if (statusData['status'] != null) {
          return StreakData.fromJson(
            Map<String, dynamic>.from(statusData['status']),
          );
        }
      }
    } catch (_) {
      // Fall back to base /streak route if /streak/status isn't deployed yet
    }

    final uri = Uri.parse('${AppConfig.baseUrl}$_streakCounterPath')
        .replace(queryParameters: {'uuid': uuid});
    final res = await http.get(uri);
    final data = _decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return StreakData.fromJson(Map<String, dynamic>.from(data['streak']));
    }
    throw Exception(
      data['error'] ?? data['message'] ?? 'Failed to load streak.',
    );
  }

  /// 4. POST /streak
  Future<StreakData> recordCompletion({
    required String uuid,
    String? completedDate,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}$_streakCounterPath');
    final payload = <String, dynamic>{'uuid': uuid};
    if (completedDate != null) payload['completedDate'] = completedDate;

    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: uuid),
      body: jsonEncode(payload),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return StreakData.fromJson(Map<String, dynamic>.from(data['streak']));
    }
    throw Exception(
      data['error'] ?? data['message'] ?? 'Failed to update streak.',
    );
  }

  /// 5. POST /streak/freeze
  Future<({String message, StreakData streak})> applyFreeze(String uuid) async {
    final uri = Uri.parse('${AppConfig.baseUrl}$_streakFreezePath');
    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: uuid),
      body: jsonEncode({'uuid': uuid}),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return (
        message: data['message']?.toString() ?? 'Streak freeze applied!',
        streak: StreakData.fromJson(Map<String, dynamic>.from(data['streak'])),
      );
    }
    throw Exception(
      data['message'] ?? data['error'] ?? 'Could not apply freeze.',
    );
  }

  /// 6. POST /streak/restore
  Future<({String message, StreakData streak})> applyRestore(String uuid) async {
    final uri = Uri.parse('${AppConfig.baseUrl}$_streakRestorePath');
    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: uuid),
      body: jsonEncode({'uuid': uuid}),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return (
        message: data['message']?.toString() ?? 'Streak restored!',
        streak: StreakData.fromJson(Map<String, dynamic>.from(data['streak'])),
      );
    }
    throw Exception(
      data['message'] ?? data['error'] ?? 'Could not restore streak.',
    );
  }

  /// 7. POST /proof_submission
  Future<String> submitProof({
    required String uuid,
    required String taskId,
    required String imagePath,
  }) async {
    late final List<int> bytes;
    if (kIsWeb) {
      final blobResponse = await http.get(Uri.parse(imagePath));
      if (blobResponse.statusCode != 200) {
        throw Exception('Could not read captured web image.');
      }
      bytes = blobResponse.bodyBytes;
    } else {
      bytes = await File(imagePath).readAsBytes();
    }

    final base64Image = base64Encode(bytes);

    final uri = Uri.parse('${AppConfig.baseUrl}$_proofSubmissionPath');
    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: uuid),
      body: jsonEncode({
        'uuid': uuid,
        'taskid': taskId,
        'image': base64Image,
      }),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode == 200) {
      final innerData = data['data'] as Map<String, dynamic>?;
      return innerData?['proofImageKey']?.toString() ?? '';
    }
    throw Exception(data['message'] ?? 'Failed to submit proof.');
  }

  /// 8. POST /proof_approval
  Future<void> approveProof({
    required String taskOwnerUuid,
    required String taskId,
    required String approverFriendUuid,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}$_proofApprovalPath');
    final res = await http.post(
      uri,
      headers: _jsonHeaders(userUuid: approverFriendUuid),
      body: jsonEncode({
        'uuid': taskOwnerUuid,
        'taskid': taskId,
        'friendid': approverFriendUuid,
      }),
    );
    final data = _decodeBody(res.body);

    if (res.statusCode != 200) {
      throw Exception(data['message'] ?? 'Failed to approve proof.');
    }
  }

  Map<String, dynamic> _decodeBody(String raw) {
    if (raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      if (decoded['body'] is String) {
        return jsonDecode(decoded['body']) as Map<String, dynamic>;
      }
      return decoded;
    }
    return {};
  }
}