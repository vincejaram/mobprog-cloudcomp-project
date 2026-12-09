import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CameraPermissionService {
  static const String _prefKey = 'camera_access_enabled';

  //checking kung naka-on sa settings and if may available camera sa device/browser
  static Future<bool> isCameraUsable() async {
    var prefs = await SharedPreferences.getInstance();
    var userEnabled = prefs.getBool(_prefKey) ?? true;
    if (userEnabled == false) {
      return false;
    }

    try {
      var cameras = await availableCameras();
      return cameras.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  //saving camera toggle sa settings and nagre-request ng camera permission pag naka-on
  static Future<bool> setCameraEnabled(bool enable) async {
    var prefs = await SharedPreferences.getInstance();
    if (enable == false) {
      await prefs.setBool(_prefKey, false);
      return false;
    }

    try {
      var cameras = await availableCameras();
      var granted = cameras.isNotEmpty;
      await prefs.setBool(_prefKey, granted);
      return granted;
    } catch (e) {
      debugPrint('Camera permission request failed/blocked: $e');
      await prefs.setBool(_prefKey, false);
      return false;
    }
  }
}