import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../models/user_model.dart';
import '../services/api_profile_service.dart';

class ProfileProvider extends ChangeNotifier {
  final ApiProfileService _profileService;

  ProfileProvider({required ApiProfileService profileService})
    : _profileService = profileService;

  bool _isSaving = false;
  bool _isChangingPassword = false;
  String? _errorMessage;

  bool get isSaving => _isSaving;
  bool get isChangingPassword => _isChangingPassword;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<ProfileActionResult> saveProfile({
    required UserModel currentUser,
    required String username,
    required String firstName,
    required String lastName,
    String? bio,
    Uint8List? newAvatarImage,
    String avatarContentType = 'image/jpeg',
    bool removeAvatar = false,
  }) async {
    if (_isSaving) {
      return ProfileActionResult.failure(
        'Save already in progress.',
      );
    }

    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      String picUrl = currentUser.profilePicUrl;

      if (newAvatarImage != null) {
        picUrl = await _profileService.uploadAvatar(
          uuid: currentUser.uuid,
          selectedImage: newAvatarImage,
          contentType: avatarContentType,
        );
      } else if (removeAvatar) {
        picUrl = '';
      }

      final result = await _profileService.updateProfile(
        uuid: currentUser.uuid,
        username: username,
        firstName: firstName,
        lastName: lastName,
        bio: bio ?? currentUser.bio,
        profilePicUrl: picUrl,
      );

      _isSaving = false;

      if (!result.success) {
        _errorMessage = result.message;
      }

      notifyListeners();
      return result;
    } catch (e) {
      _isSaving = false;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');

      notifyListeners();

      return ProfileActionResult.failure(_errorMessage!);
    }
  }

  // CHANGE PASSWORD
  Future<ProfileActionResult> changePassword({
    required UserModel currentUser,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_isChangingPassword) {
      return ProfileActionResult.failure(
        'Password change already in progress.',
      );
    }

    _isChangingPassword = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _profileService.changePassword(
        uuid: currentUser.uuid,
        username: currentUser.username,
        email: currentUser.email,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

      _isChangingPassword = false;

      if (!result.success) {
        _errorMessage = result.message;
      }

      notifyListeners();
      return result;
    } catch (e) {
      _isChangingPassword = false;

      _errorMessage = e.toString().replaceFirst('Exception: ', '');

      notifyListeners();

      return ProfileActionResult.failure(_errorMessage!);
    }
  }
}
