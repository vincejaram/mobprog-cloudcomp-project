import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../config/app_config.dart';

class WorldTimeService {
  static bool _isTzInitialized = false;
  static late tz.Location _manilaLocation;

  // Offset between authoritative AWS server time and local device clock
  static Duration _clockOffset = Duration.zero;
  static DateTime? _lastSyncDeviceTime;

  static void init() {
    if (_isTzInitialized) return;
    tzdata.initializeTimeZones();
    _manilaLocation = tz.getLocation('Asia/Manila');
    tz.setLocalLocation(_manilaLocation);
    _isTzInitialized = true;
  }

  // Authoritative Manila TZDateTime (uses timezone package + anti-cheat server offset)
  static tz.TZDateTime get currentManilaTime {
    init();
    final realUtc = DateTime.now().toUtc().add(_clockOffset);
    return tz.TZDateTime.from(realUtc, _manilaLocation);
  }

  // Converts any stored UTC/local DateTime into Manila TZDateTime
  static tz.TZDateTime toManila(DateTime dt) {
    init();
    return tz.TZDateTime.from(dt.toUtc(), _manilaLocation);
  }

  // YYYY-MM-DD key in Philippine time (Asia/Manila)
  static String get manilaTodayDateKey {
    final nowPht = currentManilaTime;
    final month = nowPht.month.toString().padLeft(2, '0');
    final day = nowPht.day.toString().padLeft(2, '0');
    return '${nowPht.year}-$month-$day';
  }

  // Syncs _clockOffset against AWS API Gateway's Date header (replaces dead worldtimeapi.org)
  static Future<tz.TZDateTime> fetchAuthoritativeManilaTime({
    bool forceRefresh = false,
  }) async {
    init();
    if (!forceRefresh &&
        _lastSyncDeviceTime != null &&
        DateTime.now().difference(_lastSyncDeviceTime!).inMinutes < 5) {
      return currentManilaTime;
    }

    try {
      final response = await http
          .head(Uri.parse(AppConfig.baseUrl))
          .timeout(const Duration(seconds: 4));

      final dateHeader = response.headers['date'];
      if (dateHeader != null && dateHeader.isNotEmpty) {
        final serverUtc = HttpDate.parse(dateHeader).toUtc();
        final deviceUtcSnapshot = DateTime.now().toUtc();

        _clockOffset = serverUtc.difference(deviceUtcSnapshot);
        _lastSyncDeviceTime = DateTime.now();
        return currentManilaTime;
      }
    } catch (e) {
      debugPrint('AWS server time sync fallback to device clock: $e');
    }

    return currentManilaTime;
  }
}