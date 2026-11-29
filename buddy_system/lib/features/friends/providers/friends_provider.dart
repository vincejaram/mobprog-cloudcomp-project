import 'package:buddy_system/features/models/friend_model.dart';
import 'package:buddy_system/features/models/search_user_model.dart';
import 'package:flutter/foundation.dart';

import '../services/api_friends_service.dart';

class FriendsProvider extends ChangeNotifier {
  final ApiFriendsService _friendsService;

  FriendsProvider({required ApiFriendsService friendsService})
    : _friendsService = friendsService;

  List<FriendModel> _friends = [];
  List<SearchUserModel> _searchResults = [];
  bool _isLoadingFriends = false;
  bool _isSearching = false;
  bool _isAddingFriend = false;
  bool _hasSearched = false;
  String? _errorMessage;

  List<FriendModel> get friends => _friends;
  List<SearchUserModel> get searchResults => _searchResults;
  bool get isLoadingFriends => _isLoadingFriends;
  bool get isSearching => _isSearching;
  bool get isAddingFriend => _isAddingFriend;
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

  Future<void> loadFriends(String userUuid, {String? status}) async {
    _isLoadingFriends = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _friends = await _friendsService.getFriends(
        userUuid: userUuid,
        status: status,
      );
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
      // ---------- 
      // temporary mock users list to test the 'search by username' function in friends screen
      // will delete after 
      const mockUsers = [
        SearchUserModel(
          uuid: 'test-user-uuid-1',
          username: 'alex_buddy',
          firstName: 'Alex',
          lastName: 'Santos',
          bio: 'Daily streak tester',
          profilePicUrl: '',
        ),
        SearchUserModel(
          uuid: 'test-user-uuid-2',
          username: 'bea_dev',
          firstName: 'Bea',
          lastName: 'Reyes',
          bio: 'Testing friends flow',
          profilePicUrl: '',
        ),
        SearchUserModel(
          uuid: 'test-user-uuid-3',
          username: 'amiel.lim',
          firstName: 'Amiel',
          lastName: 'Lim',
          bio: 'Just do it',
          profilePicUrl: '',
        ),
      ];

      _searchResults = mockUsers
          .where(
            (u) =>
                u.uuid != currentUserUuid &&
                u.username.toLowerCase().contains(trimmed.toLowerCase()),
          )
          .toList();
      // ---------- end of mock users ----------

      // UNCOMMENT BLOCK BELOW ONCE SEARCH USERS FUNCTION IS DEPLOYED IN BACKEND:
      // final results = await _friendsService.searchUsers(
      //   username: trimmed,
      //   currentUserUuid: currentUserUuid,
      // );
      // _searchResults =
      //     results.where((user) => user.uuid != currentUserUuid).toList();
    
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
      return FriendActionResult.failure('Adding friend already in progress.');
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
      status: 'accepted',
      streakCount: 0,
      bidirectional: true,
    );

    _isAddingFriend = false;

    if (result.success) {
      await loadFriends(currentUserUuid);
    } else {
      _errorMessage = result.message;
      notifyListeners();
    }

    return result;
  }
}
