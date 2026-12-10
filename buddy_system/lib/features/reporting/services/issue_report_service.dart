import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../config/app_config.dart';

class IssueReportService {
static final Uri _endpoint = Uri.parse(
  'https://n2ifyru5ti.execute-api.ap-southeast-2.amazonaws.com/dev/issues',
);



  static final Uri _fallbackEndpoint = Uri.https(
    AppConfig.apiUrl,
    '${AppConfig.stage}/issues',
  );

  Future<String> submitReport({
    required String userId,
    required String category,
    required String severity,
    required String submissionId,
    required String title,
    required String description,
  }) async {
    String appVersion = 'unknown';
    try {
      appVersion = (await PackageInfo.fromPlatform()).version;
      if (appVersion.isEmpty) appVersion = 'unknown';
    } catch (_) {
      
    }

    final String platform;
    if (kIsWeb) {
      platform = 'Web';
    } else {
      platform = switch (defaultTargetPlatform) {
        TargetPlatform.android => 'Android',
        TargetPlatform.iOS => 'iOS',
        TargetPlatform.windows => 'Windows',
        _ => 'Other',
      };
    }

    final payload = jsonEncode({
      'userId': userId.trim(),
      'category': category,
      'severity': severity,
      'platform': platform,
      'appVersion': appVersion,
      'submissionId': submissionId,
      'title': title.trim(),
      'description': description.trim(),
    });

    http.Response response;
    try {
      response = await http
          .post(
            _endpoint,
            headers: const {'Content-Type': 'application/json'},
            body: payload,
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const IssueReportException(
        'The request timed out. Check your internet connection and retry.',
      );
    } on http.ClientException catch (firstErr) {
      try {
        response = await http
            .post(
              _fallbackEndpoint,
              headers: const {'Content-Type': 'application/json'},
              body: payload,
            )
            .timeout(const Duration(seconds: 15));
      } on http.ClientException {
        debugPrint('IssueReport ClientException: $firstErr');
        throw const IssueReportException(
          'Unable to connect to the report server (network or CORS blocked).',
        );
      }
    }

    Map<String, dynamic> result;
    try {
      final decoded = jsonDecode(response.body);
      result = decoded is Map<String, dynamic> ? decoded : {};
    } on FormatException {
      throw IssueReportException(
        'Unexpected server response (HTTP ${response.statusCode}).',
      );
    }

    if (response.statusCode != 201 && response.statusCode != 200) {
      final message = result['message'];
      throw IssueReportException(
        message is String && message.isNotEmpty
            ? message
            : 'Unable to submit report (HTTP ${response.statusCode}).',
      );
    }

    final issue = result['issue'];
    if (issue is Map<String, dynamic> && issue['reportId'] is String) {
      return issue['reportId'] as String;
    }
    throw const IssueReportException('The server did not return a report ID.');
  }
}

class IssueReportException implements Exception {
  const IssueReportException(this.message);
  final String message;

  @override
  String toString() => message;
}
