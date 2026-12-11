import 'package:buddy_system/models/friend_model.dart';
import 'package:buddy_system/models/search_user_model.dart';
import 'package:flutter/foundation.dart';

import '../services/api_friends_service.dart';

class FriendsProvider extends ChangeNotifier {
  final ApiFriendsService _friendsService;

  FriendsProvider({required ApiFriendsService friendsService})
    : _friendsService = friendsService;

  List<FriendModel> _friends = [];
  List<SearchUserModel> _searchResults = [];
  String? _loadedForUserUuid;
  bool _isLoadingFriends = false;
  bool _isSearching = false;
  bool _isAddingFriend = false;
  bool _isUpdatingFriend = false;
  bool _hasSearched = false;
  String? _errorMessage;

  List<FriendModel> get friends => _friends;
  String? get loadedForUserUuid => _loadedForUserUuid;

  List<FriendModel> get acceptedFriends => _friends
      .where((f) => f.status.trim().toLowerCase() == 'accepted')
      .toList();

  List<FriendModel> get incomingRequests => _friends
      .where((f) => f.status.trim().toLowerCase() == 'pending_received')
      .toList();

  List<FriendModel> get outgoingRequests => _friends
      .where((f) => f.status.trim().toLowerCase() == 'pending_sent')
      .toList();

  List<SearchUserModel> get searchResults => _searchResults;

  bool get isLoadingFriends => _isLoadingFriends;
  bool get isSearching => _isSearching;
  bool get isAddingFriend => _isAddingFriend;
  bool get isUpdatingFriend => _isUpdatingFriend;
  bool get hasSearched => _hasSearched;
  String? get errorMessage => _errorMessage;

  bool isAlreadyFriend(String targetUuid) {
    return _friends.any((friend) => friend.friendUuid == targetUuid);
  }

  void clearSearch() {
    _searchResults = [];
    _hasSearched = false;
    notifyListeners();
  }

  void clearOnLogout() {
    _friends = [];
    _searchResults = [];
    _loadedForUserUuid = null;
    _isLoadingFriends = false;
    _isSearching = false;
    _isAddingFriend = false;
    _isUpdatingFriend = false;
    _hasSearched = false;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> loadFriends(String userUuid, {String? status}) async {
    if (_loadedForUserUuid != userUuid) {
      _friends = [];
      _searchResults = [];
      _hasSearched = false;
      _loadedForUserUuid = userUuid;
    }

    _isLoadingFriends = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _friends = await _friendsService.getFriends(
        userUuid: userUuid,
        status: status,
      );
      _loadedForUserUuid = userUuid;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoadingFriends = false;
      notifyListeners();
    }
  }

  Future<void> searchByUsername({
    required String username,
    required String currentUserUuid,
  }) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) {
      _searchResults = [];
      _hasSearched = false;
      notifyListeners();
      return;
    }

    _isSearching = true;
    _hasSearched = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await _friendsService.searchUsers(
        username: trimmed,
        currentUserUuid: currentUserUuid,
      );
      _searchResults = results
          .where(
            (user) =>
                user.uuid != currentUserUuid && !isAlreadyFriend(user.uuid),
          )
          .toList();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _searchResults = [];
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  Future<FriendActionResult> addFriend({
    required String currentUserUuid,
    required String currentUsername,
    required SearchUserModel targetUser,
  }) async {
    if (_isAddingFriend) {
      return FriendActionResult.failure('Request already in progress.');
    }

    if (targetUser.uuid == currentUserUuid) {
      return FriendActionResult.failure('You cannot add yourself as a friend.');
    }

    if (isAlreadyFriend(targetUser.uuid)) {
      return FriendActionResult.failure(
        '${targetUser.username} is already in your friends list.',
      );
    }

    _isAddingFriend = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _friendsService.saveFriend(
      userUuid: currentUserUuid,
      friendUuid: targetUser.uuid,
      friendUsername: targetUser.username,
      currentUsername: currentUsername,
      action: 'request',
      status: 'pending_sent',
      streakCount: 0,
      bidirectional: true,
    );

    _isAddingFriend = false;

    if (result.success) {
      _searchResults.removeWhere((user) => user.uuid == targetUser.uuid);
      await loadFriends(currentUserUuid);
    } else {
      _errorMessage = result.message;
      notifyListeners();
    }

    return result;
  }

  Future<FriendActionResult> acceptFriendRequest({
    required String currentUserUuid,
    required String currentUsername,
    required FriendModel request,
  }) async {
    if (_isUpdatingFriend) {
      return FriendActionResult.failure('Please wait for the current action.');
    }

    _isUpdatingFriend = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _friendsService.acceptFriend(
      userUuid: currentUserUuid,
      friendUuid: request.friendUuid,
      friendUsername: request.friendUsername,
      currentUsername: currentUsername,
    );

    _isUpdatingFriend = false;

    if (result.success) {
      await loadFriends(currentUserUuid);
    } else {
      _errorMessage = result.message;
      notifyListeners();
    }

    return result;
  }

  Future<FriendActionResult> removeFriend({
    required String currentUserUuid,
    required String friendUuid,
  }) async {
    if (_isUpdatingFriend) {
      return FriendActionResult.failure('Please wait for the current action.');
    }

    _isUpdatingFriend = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _friendsService.deleteFriend(
      userUuid: currentUserUuid,
      friendUuid: friendUuid,
    );

    _isUpdatingFriend = false;

    if (result.success) {
      _friends.removeWhere((f) => f.friendUuid == friendUuid);
      notifyListeners();
    } else {
      _errorMessage = result.message;
      notifyListeners();
    }

    return result;
  }
}