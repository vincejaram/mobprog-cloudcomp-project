import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() {
    return message;
  }
}

class ApiClient {
  //12 seconds max before mag-timeout para di mag-hang loading spinner
  static const Duration requestTimeout = Duration(seconds: 12);

  //helper for GET requests, object balik
  static Future<dynamic> getJson(
    Uri url, {
    Map<String, String>? headers,
  }) async {
    try {
      var res = await http.get(url, headers: headers).timeout(requestTimeout);

      //check muna if down o may error sa server (500+)
      if (res.statusCode >= 500) {
        throw ApiException(
          'Server error (${res.statusCode}). Try again later.',
          statusCode: res.statusCode,
        );
      }

      Map<String, dynamic> data = {};
      if (res.body.isNotEmpty) {
        var decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      }

      if (res.statusCode >= 400) {
        var msg = 'Request failed (${res.statusCode})';
        if (data['message'] != null) {
          msg = data['message'].toString();
        }
        throw ApiException(msg, statusCode: res.statusCode);
      }

      return data;
    } on TimeoutException {
      throw ApiException('Connection timed out. Check your internet.');
    } on SocketException {
      throw ApiException('No internet connection.');
    } on http.ClientException {
      throw ApiException('Cannot connect to server. Check your internet.');
    } on FormatException {
      throw ApiException('Invalid response from server.');
    }
  }

  //helper for GET requests, list balik (public holidays ganons)
  static Future<List<dynamic>> getJsonList(
    Uri url, {
    Map<String, String>? headers,
  }) async {
    try {
      var res = await http.get(url, headers: headers).timeout(requestTimeout);

      if (res.statusCode >= 500) {
        throw ApiException(
          'Server error (${res.statusCode}). Try again later.',
          statusCode: res.statusCode,
        );
      }

      if (res.statusCode >= 400) {
        throw ApiException(
          'Request failed (${res.statusCode})',
          statusCode: res.statusCode,
        );
      }

      var decoded = jsonDecode(res.body);
      if (decoded is List<dynamic>) {
        return decoded;
      }
      return [];
    } on TimeoutException {
      throw ApiException('Connection timed out. Check your internet.');
    } on SocketException {
      throw ApiException('No internet connection.');
    } on http.ClientException {
      throw ApiException('Cannot connect to server. Check your internet.');
    } on FormatException {
      throw ApiException('Invalid response from server.');
    }
  }
}