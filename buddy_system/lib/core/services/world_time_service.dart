import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class WorldTimeService {
  static const String _manilaUrl =
      'https://worldtimeapi.org/api/timezone/Asia/Manila';

  //sine-save offset between authoritative Manila time and local device clock
  static Duration _clockOffset = Duration.zero;
  static DateTime? _lastSyncDeviceTime;

  //Nsynchronous getter for TaskModel n date checks gamit yung offset
  static DateTime get currentManilaTime {
    return DateTime.now().add(_clockOffset);
  }

  //YYYY-MM-DD key sa Philippine time (UTC+8) para hindi madaya ng local clock
  static String get manilaTodayDateKey {
    var nowPht = currentManilaTime;
    var month = nowPht.month.toString().padLeft(2, '0');
    var day = nowPht.day.toString().padLeft(2, '0');
    return '${nowPht.year}-$month-$day';
  }

  //fetching authoritative time from WorldTimeAPI (Asia/Manila) with 4s timeout + fallback
  static Future<DateTime> fetchAuthoritativeManilaTime({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _lastSyncDeviceTime != null &&
        DateTime.now().difference(_lastSyncDeviceTime!).inMinutes < 5) {
      return currentManilaTime;
    }

    try {
      var response = await http
          .get(Uri.parse(_manilaUrl))
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        var decoded = jsonDecode(response.body) as Map<String, dynamic>;
        var unixSeconds = decoded['unixtime'];

        if (unixSeconds is int) {
          //parang getting UTC+8 (Manila) regardless of phone timezone setting
          var utcNow = DateTime.fromMillisecondsSinceEpoch(
            unixSeconds * 1000,
            isUtc: true,
          );
          var manilaNow = utcNow.add(const Duration(hours: 8));
          var localSnapshot = DateTime.now();

          _clockOffset = manilaNow.difference(localSnapshot);
          _lastSyncDeviceTime = localSnapshot;
          return manilaNow;
        }
      }
    } catch (e) {
      debugPrint('WorldTimeAPI fallback to device clock: $e');
    }

    //fallback for device clock pag offline o timeout
    return DateTime.now();
  }
}