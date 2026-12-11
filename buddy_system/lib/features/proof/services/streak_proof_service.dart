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

  //3 days to activate streak

  // bool get isStreakUnlocked {
  //   if (currentStreak >= 3) {
  //     return true;
  //   }
  //   return false;
  // }

  bool get isStreakUnlocked => currentStreak > 0 || streakStatus == 'active';

  //chine-check yung lastCompletedDate vs today, eligible lang mag-freeze pag 1 day missed (diff == 2)
  bool get canUseFreeze {
    if (freezeBalance <= 0 || currentStreak <= 0 || lastCompletedDate == null) {
      return false;
    }
    var last = DateTime.tryParse(lastCompletedDate!);
    if (last == null) return false;
    var today = DateTime.now();
    var todayDate = DateTime(today.year, today.month, today.day);
    var lastDate = DateTime(last.year, last.month, last.day);
    var diff = todayDate.difference(lastDate).inDays;
    if (diff == 2) {
      return true;
    }
    return false;
  }

  //disabled yung restore pag active pa, ma-unlock lang pag nag-end na yung streak tas may restore balance pa
  bool get canUseRestore {
    if (restoreBalance <= 0) {
      return false;
    }
    // Case 1: User already completed today's task after missing yesterday
    if (brokenStreak > 0) {
      return true;
    }
    // Case 2: Active streak where yesterday was missed and today isn't done yet
    if (lastCompletedDate == null || currentStreak <= 0) return false;
    var last = DateTime.tryParse(lastCompletedDate!);
    if (last == null) return false;
    var today = DateTime.now();
    var todayDate = DateTime(today.year, today.month, today.day);
    var lastDate = DateTime(last.year, last.month, last.day);
    var diff = todayDate.difference(lastDate).inDays;
    if (diff >= 2) {
      return true;
    }
    return false;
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
      brokenStreak: int.tryParse(json['brokenStreak']?.toString() ?? '0') ?? 0,
      brokenDate: json['brokenDate']?.toString(),
      brokenLastCompletedDate: json['brokenLastCompletedDate']?.toString(),
    );
  }
}

class StreakProofService {
  //endpoints
  static const String proofSubmissionPath = '/proof_submission';
  static const String proofApprovalPath = '/proof_approval';
  static const String autoApprovalPath = '/auto_approval';
  static const String streakCounterPath = '/streak_counter';
  static const String streakFreezePath = '/streak_freeze';
  static const String streakRestorePath = '/streak_restore';
  static const String getStreakMessagePath = '/streak-chats/messages';
  static const String sendStreakMessagePath = '/streak-chats/messages';

  //pinagsasama yung dalwang uuid alphabetically para pareho chatId nila
  static String buildPairChatId(String userA, String userB) {
    var ordered = [userA, userB];
    ordered.sort();
    return '${ordered[0]}_${ordered[1]}';
  }

  Map<String, String> getHeaders({String? userUuid}) {
    return {
      'Content-Type': 'application/json',
    };
  }

  //get chat messages ng buddies from db (no Content-Type header on GET to avoid CORS OPTIONS preflight failure on Web)
  Future<List<ChatMessage>> fetchStreakMessages({
    required String userUuid,
    required String buddyUuid,
    int limit = 50,
  }) async {
    var chatId = buildPairChatId(userUuid, buddyUuid);
    var uri = Uri.parse('${AppConfig.baseUrl}$getStreakMessagePath').replace(
      queryParameters: {
        'chatId': chatId,
        'userUuid': userUuid,
        'buddyUuid': buddyUuid,
        'limit': limit.toString(),
      },
    );

    var res = await http.get(uri);
    debugPrint(
      'FETCH CHAT -> chatId: $chatId | user: $userUuid \vert{} buddy:$buddyUuid | status: ${res.statusCode} \vert{} body:${res.body}',
    );
    var data = decodeBody(res.body);

    if (res.statusCode == 200 && data['messages'] is List) {
      var rawList = data['messages'] as List;
      List<ChatMessage> parsedMessages = [];

      for (var raw in rawList) {
        var item = Map<String, dynamic>.from(raw as Map);
        var msgType = item['messageType']?.toString() ?? 'text';
        var itemTaskId = item['taskId']?.toString();

        //pag may follow-up approval or rejection message sa chat, i-update din yung latest pending bubble ng task na yun
        if (msgType == 'proof_approved' || msgType == 'proof_rejected') {
          ProofStatus newStatus = ProofStatus.approved;
          if (msgType == 'proof_rejected') {
            newStatus = ProofStatus.rejected;
          }
          if (itemTaskId != null && itemTaskId.isNotEmpty) {
            for (int i = parsedMessages.length - 1; i >= 0; i--) {
              if (parsedMessages[i].proofStatus == ProofStatus.pending &&
                  parsedMessages[i].taskId == itemTaskId) {
                parsedMessages[i].proofStatus = newStatus;
              }
            }
          } else {
            for (int i = parsedMessages.length - 1; i >= 0; i--) {
              if (parsedMessages[i].proofStatus == ProofStatus.pending) {
                parsedMessages[i].proofStatus = newStatus;
                break;
              }
            }
          }
        }

        //mapping yung messageType string sa ProofStatus
        ProofStatus status = ProofStatus.none;
        if (msgType == 'proof_pending') {
          status = ProofStatus.pending;
        } else if (msgType == 'proof_approved') {
          status = ProofStatus.approved;
        } else if (msgType == 'proof_rejected') {
          status = ProofStatus.rejected;
        }

        var parsedTime = DateTime.tryParse(item['createdAt']?.toString() ?? '');
        if (parsedTime == null) {
          parsedTime = DateTime.now();
        }

        ChatMessage msg = ChatMessage(
          id: item['messageId']?.toString() ?? DateTime.now().toString(),
          senderId: item['senderUuid']?.toString() ?? '',
          text: item['messageText']?.toString() ?? '',
          timestamp: parsedTime,
          proofImageKey: item['proofImageKey']?.toString(),
          taskId: itemTaskId,
          taskCategory: item['taskCategory']?.toString(),
          taskTitle: item['taskTitle']?.toString(),
          proofStatus: status,
        );
        parsedMessages.add(msg);
      }

      return parsedMessages;
    }

    throw Exception(data['message'] ?? 'Failed to load chat messages.');
  }

  //save new message to db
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
    var chatId = buildPairChatId(senderUuid, buddyUuid);
    var uri = Uri.parse('${AppConfig.baseUrl}$sendStreakMessagePath');

    Map<String, dynamic> bodyMap = {
      'chatId': chatId,
      'senderUuid': senderUuid,
      'buddyUuid': buddyUuid,
      'messageText': messageText,
      'messageType': messageType,
      'streakSnapshot': streakSnapshot,
    };

    if (proofImageKey != null && proofImageKey.isNotEmpty) {
      bodyMap['proofImageKey'] = proofImageKey;
    }
    if (taskId != null && taskId.isNotEmpty) {
      bodyMap['taskId'] = taskId;
    }
    if (taskCategory != null && taskCategory.isNotEmpty) {
      bodyMap['taskCategory'] = taskCategory;
    }
    if (taskTitle != null && taskTitle.isNotEmpty) {
      bodyMap['taskTitle'] = taskTitle;
    }

    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: senderUuid),
      body: jsonEncode(bodyMap),
    );
    debugPrint(
      'SEND CHAT -> chatId: $chatId | sender: $senderUuid \vert{} buddy:$buddyUuid | status: ${res.statusCode} \vert{} body:${res.body}',
    );
    var data = decodeBody(res.body);

    if (res.statusCode == 200) {
      Map<String, dynamic> saved = {};
      if (data['data'] is Map) {
        saved = Map<String, dynamic>.from(data['data'] as Map);
      }

      var savedTime = DateTime.tryParse(saved['createdAt']?.toString() ?? '');
      if (savedTime == null) {
        savedTime = DateTime.now();
      }

      return ChatMessage(
        id: saved['messageId']?.toString() ?? DateTime.now().toString(),
        senderId: senderUuid,
        text: messageText,
        timestamp: savedTime,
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

  //getting current streak info ng user per buddy pair (no Content-Type on GET to avoid CORS preflight)
  Future<StreakData> fetchStreak(String uuid, {String? buddyUuid}) async {
    Map<String, String> query = {'uuid': uuid};
    if (buddyUuid != null && buddyUuid.isNotEmpty) {
      query['buddyUuid'] = buddyUuid;
    }
    var uri = Uri.parse('${AppConfig.baseUrl}$streakCounterPath')
        .replace(queryParameters: query);
    var res = await http.get(uri);
    var data = decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return StreakData.fromJson(Map<String, dynamic>.from(data['streak']));
    }
    throw Exception(
      data['error'] ?? data['message'] ?? 'Failed to load streak.',
    );
  }

  //increment streak count pag approved na task
  Future<StreakData> recordCompletion({
    required String uuid,
    String? buddyUuid,
    String? completedDate,
  }) async {
    var uri = Uri.parse('${AppConfig.baseUrl}$streakCounterPath');
    Map<String, dynamic> payload = {'uuid': uuid};
    if (buddyUuid != null && buddyUuid.isNotEmpty) {
      payload['buddyUuid'] = buddyUuid;
    }
    if (completedDate != null) {
      payload['completedDate'] = completedDate;
    }

    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: uuid),
      body: jsonEncode(payload),
    );
    var data = decodeBody(res.body);

    if (res.statusCode == 200 && data['streak'] != null) {
      return StreakData.fromJson(Map<String, dynamic>.from(data['streak']));
    }
    throw Exception(
      data['error'] ?? data['message'] ?? 'Failed to update streak.',
    );
  }

  //calling /streak/freeze endpoint
  Future<({String message, StreakData streak})> applyFreeze(
    String uuid, {
    String? buddyUuid,
  }) async {
    var uri = Uri.parse('${AppConfig.baseUrl}$streakFreezePath');
    Map<String, dynamic> payload = {'uuid': uuid};
    if (buddyUuid != null && buddyUuid.isNotEmpty) {
      payload['buddyUuid'] = buddyUuid;
    }
    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: uuid),
      body: jsonEncode(payload),
    );
    var data = decodeBody(res.body);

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

  //calling /streak/restore endpoint
  Future<({String message, StreakData streak})> applyRestore(
    String uuid, {
    String? buddyUuid,
  }) async {
    var uri = Uri.parse('${AppConfig.baseUrl}$streakRestorePath');
    Map<String, dynamic> payload = {'uuid': uuid};
    if (buddyUuid != null && buddyUuid.isNotEmpty) {
      payload['buddyUuid'] = buddyUuid;
    }
    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: uuid),
      body: jsonEncode(payload),
    );
    var data = decodeBody(res.body);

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

  //convert image to base64 then send to aws s3 and db
  Future<String> submitProof({
    required String uuid,
    required String taskId,
    required String imagePath,
  }) async {
    List<int> bytes = [];
    //pag web blob url yung path so http.get gamit, pag mobile File readAsBytes
    if (kIsWeb == true) {
      var blobResponse = await http.get(Uri.parse(imagePath));
      if (blobResponse.statusCode != 200) {
        throw Exception('Could not read captured web image.');
      }
      bytes = blobResponse.bodyBytes;
    } else {
      bytes = await File(imagePath).readAsBytes();
    }

    //check na under 4.5mb limit ng api gateway (lalo na pag web)
    if (bytes.length > 4 * 1024 * 1024) {
      throw Exception('Image is over 4MB. Please pick a smaller photo.');
    }

    var base64Image = base64Encode(bytes);

    var uri = Uri.parse('${AppConfig.baseUrl}$proofSubmissionPath');
    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: uuid),
      body: jsonEncode({
        'uuid': uuid,
        'taskid': taskId,
        'image': base64Image,
      }),
    );
    var data = decodeBody(res.body);

    if (res.statusCode == 200) {
      var innerData = data['data'] as Map<String, dynamic>?;
      return innerData?['proofImageKey']?.toString() ?? '';
    }
    throw Exception(data['message'] ?? 'Failed to submit proof.');
  }

  //mark proof as approved sa backend
  Future<void> approveProof({
    required String taskOwnerUuid,
    required String taskId,
    required String approverFriendUuid,
  }) async {
    var uri = Uri.parse('${AppConfig.baseUrl}$proofApprovalPath');
    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: approverFriendUuid),
      body: jsonEncode({
        'uuid': taskOwnerUuid,
        'taskid': taskId,
        'friendid': approverFriendUuid,
        'chatId': buildPairChatId(taskOwnerUuid, approverFriendUuid),
      }),
    );
    var data = decodeBody(res.body);

    if (res.statusCode == 200) {
      return;
    }

    // pag 409 occurred bcs BuddySystem_StreakTaskApprovals already recorded the approval, treat as success pa rin
    if (res.statusCode == 409 && data['reasons'] is List) {
      final reasons = data['reasons'] as List;
      final taskUpdateFailed = reasons.isNotEmpty &&
          reasons[0] is Map &&
          reasons[0]['Code'] == 'ConditionalCheckFailed';
      final alreadyApprovedInChat = reasons.length > 1 &&
          reasons[1] is Map &&
          reasons[1]['Code'] == 'ConditionalCheckFailed';

      if (!taskUpdateFailed && alreadyApprovedInChat) {
        return;
      }
    }

    throw Exception(data['message'] ?? 'Failed to approve proof.');
  }

  //auto approve task pag natapos na yung step counter or focus timer
  Future<void> autoApproveTask({
    required String uuid,
    required String taskId,
  }) async {
    var uri = Uri.parse('${AppConfig.baseUrl}$autoApprovalPath');
    var res = await http.post(
      uri,
      headers: getHeaders(userUuid: uuid),
      body: jsonEncode({
        'uuid': uuid,
        'taskid': taskId,
      }),
    );
    var data = decodeBody(res.body);

    if (res.statusCode != 200) {
      throw Exception(data['message'] ?? 'Failed to auto-approve task.');
    }
  }

  //parse json response galing lambda (minsan naka-string body)
  Map<String, dynamic> decodeBody(String raw) {
    if (raw.isEmpty) {
      return {};
    }
    var decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      if (decoded['body'] is String) {
        return jsonDecode(decoded['body']) as Map<String, dynamic>;
      }
      return decoded;
    }
    return {};
  }
}
