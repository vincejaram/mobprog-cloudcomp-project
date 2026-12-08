import 'dart:async';

import 'package:buddy_system/models/friend_model.dart';
import 'package:buddy_system/models/search_user_model.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/friends_provider.dart';

enum _FriendsFilter { friends, requests, sent }

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  bool _didInitialLoad = false;
  _FriendsFilter _selectedFilter = _FriendsFilter.friends;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialLoad) {
      _didInitialLoad = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            final friendsProvider = context.read<FriendsProvider>();
            friendsProvider.clearSearch();
            friendsProvider.loadFriends(user.uuid);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();

    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      context.read<FriendsProvider>().clearSearch();
      setState(() {});
      return;
    }

    setState(() {});

    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final user = context.read<AuthProvider>().currentUser;
      if (user == null) return;

      context.read<FriendsProvider>().searchByUsername(
        username: trimmed,
        currentUserUuid: user.uuid,
      );
    });
  }

  Future<void> _onSearchSubmitted() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;

    await context.read<FriendsProvider>().searchByUsername(
      username: _searchController.text,
      currentUserUuid: user.uuid,
    );
  }

  void _clearSearchBar() {
    _debounce?.cancel();
    _searchController.clear();
    context.read<FriendsProvider>().clearSearch();
    setState(() {});
  }

  Future<void> _onAddFriend(SearchUserModel targetUser) async {
    final currentUser = context.read<AuthProvider>().currentUser;
    if (currentUser == null) return;

    final friendsProvider = context.read<FriendsProvider>();
    final result = await friendsProvider.addFriend(
      currentUserUuid: currentUser.uuid,
      currentUsername: currentUser.username,
      targetUser: targetUser,
    );

    if (!mounted) return;

    if (result.success) {
      AppSnackBar.showSuccess(
        context,
        'Friend request sent to ${targetUser.username}.',
      );
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  Future<void> _onAcceptRequest(FriendModel request) async {
    final currentUser = context.read<AuthProvider>().currentUser;
    if (currentUser == null) return;

    final result = await context.read<FriendsProvider>().acceptFriendRequest(
      currentUserUuid: currentUser.uuid,
      currentUsername: currentUser.username,
      request: request,
    );

    if (!mounted) return;

    if (result.success) {
      final displayName = request.friendUsername.isNotEmpty
          ? request.friendUsername
          : 'User';
      AppSnackBar.showSuccess(
        context,
        'You are now friends with $displayName!',
      );
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  Future<void> _onRemoveOrDecline(
    FriendModel item, {
    required String title,
    required String message,
    required String confirmLabel,
    required String successMessage,
  }) async {
    final currentUser = context.read<AuthProvider>().currentUser;
    if (currentUser == null) return;

    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      isDestructive: true,
    );

    if (!confirmed || !mounted) return;

    final result = await context.read<FriendsProvider>().removeFriend(
      currentUserUuid: currentUser.uuid,
      friendUuid: item.friendUuid,
    );

    if (!mounted) return;

    if (result.success) {
      AppSnackBar.showSuccess(context, successMessage);
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  Widget _buildEmptyState({
    required ThemeData theme,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        children: [
          Icon(
            icon,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSearchSection({
    required FriendsProvider friendsProvider,
    required ThemeData theme,
    required ButtonStyle compactFilledStyle,
  }) {
    if (friendsProvider.isSearching) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (friendsProvider.searchResults.isEmpty) {
      return [
        _buildEmptyState(
          theme: theme,
          icon: Icons.search_off_rounded,
          title: 'No matching users',
          subtitle:
              'No new users matched "${_searchController.text.trim()}". Try another username.',
        ),
      ];
    }

    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          'Search Results (${friendsProvider.searchResults.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      ...friendsProvider.searchResults.map((candidate) {
        final hasAvatar = candidate.profilePicUrl.isNotEmpty;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: UserAvatar(
                imageUrl: candidate.profilePicUrl,
                seed: candidate.uuid,
              ),
              title: Text(candidate.username),
              subtitle: Text(candidate.fullName),
              trailing: FilledButton(
                style: compactFilledStyle,
                onPressed: friendsProvider.isAddingFriend
                    ? null
                    : () => _onAddFriend(candidate),
                child: const Text('Add'),
              ),
            ),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildFilteredListSection({
    required FriendsProvider friendsProvider,
    required ThemeData theme,
    required ButtonStyle compactFilledStyle,
    required ButtonStyle compactOutlinedStyle,
  }) {
    if (friendsProvider.isLoadingFriends) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    switch (_selectedFilter) {
      case _FriendsFilter.friends:
        final accepted = friendsProvider.acceptedFriends;
        if (accepted.isEmpty) {
          return [
            _buildEmptyState(
              theme: theme,
              icon: Icons.group_outlined,
              title: 'No friends yet',
              subtitle: 'Search by username above to send a friend request and start building your streak.',
            ),
          ];
        }
        return accepted.map((friend) {
          final name = friend.friendUsername.isNotEmpty
              ? friend.friendUsername
              : friend.friendUuid;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: UserAvatar(
                  imageUrl: friend.profilePicUrl,
                  seed: friend.friendUuid,
                ),
                title: Text(name),
                subtitle: Row(
                  children: [
                    const Icon(
                      Icons.local_fire_department_outlined,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text('Streak: ${friend.streakCount}'),
                  ],
                ),
                trailing: IconButton(
                  tooltip: 'Unfriend',
                  icon: Icon(
                    Icons.person_remove_outlined,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: friendsProvider.isUpdatingFriend
                      ? null
                      : () => _onRemoveOrDecline(
                          friend,
                          title: 'Unfriend $name?',
                          message:
                              'Are you sure you want to remove $name from your friends list?',
                          confirmLabel: 'Unfriend',
                          successMessage: 'Removed $name from your friends.',
                        ),
                ),
              ),
            ),
          );
        }).toList();

      case _FriendsFilter.requests:
        final incoming = friendsProvider.incomingRequests;
        if (incoming.isEmpty) {
          return [
            _buildEmptyState(
              theme: theme,
              icon: Icons.mark_email_unread_outlined,
              title: 'No friend requests',
              subtitle: 'Incoming friend requests will show up here.',
            ),
          ];
        }
        return incoming.map((request) {
          final name = request.friendUsername.isNotEmpty
              ? request.friendUsername
              : request.friendUuid;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        UserAvatar(
                          imageUrl: request.profilePicUrl,
                          seed: request.friendUuid,
                          fallbackIcon: Icons.person_add_alt_1_rounded,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Wants to be your buddy',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            style: compactFilledStyle,
                            onPressed: friendsProvider.isUpdatingFriend
                                ? null
                                : () => _onAcceptRequest(request),
                            child: const Text('Accept'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            style: compactOutlinedStyle,
                            onPressed: friendsProvider.isUpdatingFriend
                                ? null
                                : () => _onRemoveOrDecline(
                                    request,
                                    title: 'Decline Request',
                                    message:
                                        'Decline friend request from $name?',
                                    confirmLabel: 'Decline',
                                    successMessage:
                                        'Declined request from $name.',
                                  ),
                            child: const Text('Decline'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList();

      case _FriendsFilter.sent:
        final outgoing = friendsProvider.outgoingRequests;
        if (outgoing.isEmpty) {
          return [
            _buildEmptyState(
              theme: theme,
              icon: Icons.outbox_outlined,
              title: 'No sent requests',
              subtitle:
                  'Friend requests you send will appear here until accepted.',
            ),
          ];
        }
        return outgoing.map((sent) {
          final name = sent.friendUsername.isNotEmpty
              ? sent.friendUsername
              : sent.friendUuid;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: UserAvatar(
                  imageUrl: sent.profilePicUrl,
                  seed: sent.friendUuid,
                  fallbackIcon: Icons.hourglass_top_rounded,
                ),
                title: Text(name),
                subtitle: const Text('Pending approval'),
                trailing: TextButton(
                  onPressed: friendsProvider.isUpdatingFriend
                      ? null
                      : () => _onRemoveOrDecline(
                          sent,
                          title: 'Cancel Request',
                          message: 'Cancel your friend request to $name?',
                          confirmLabel: 'Cancel Request',
                          successMessage: 'Canceled request to $name.',
                        ),
                  child: const Text('Cancel'),
                ),
              ),
            ),
          );
        }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().currentUser;
    final friendsProvider = context.watch<FriendsProvider>();
    final theme = Theme.of(context);

    final acceptedCount = friendsProvider.acceptedFriends.length;
    final incomingCount = friendsProvider.incomingRequests.length;
    final outgoingCount = friendsProvider.outgoingRequests.length;
    final isSearchActive =
        _searchController.text.trim().isNotEmpty || friendsProvider.hasSearched;

    final compactFilledStyle = FilledButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
    );
    final compactOutlinedStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
      ),
      body: currentUser == null
          ? const Center(child: Text('Please log in to manage friends.'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search by username...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: _clearSearchBar,
                            )
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) {
                      _debounce?.cancel();
                      _onSearchSubmitted();
                    },
                  ),
                ),
                if (!isSearchActive)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<_FriendsFilter>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: theme.colorScheme.primary,
                          selectedForegroundColor: theme.colorScheme.onPrimary,
                          backgroundColor: theme.colorScheme.surface,
                          foregroundColor: theme.colorScheme.onSurface,
                          side: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        segments: [
                          ButtonSegment<_FriendsFilter>(
                            value: _FriendsFilter.friends,
                            label: Text('Friends ($acceptedCount)'),
                          ),
                          ButtonSegment<_FriendsFilter>(
                            value: _FriendsFilter.requests,
                            label: Text(
                              incomingCount > 0
                                  ? 'Requests ($incomingCount)'
                                  : 'Requests',
                            ),
                          ),
                          ButtonSegment<_FriendsFilter>(
                            value: _FriendsFilter.sent,
                            label: Text(
                              outgoingCount > 0
                                  ? 'Sent ($outgoingCount)'
                                  : 'Sent',
                            ),
                          ),
                        ],
                        selected: {_selectedFilter},
                        onSelectionChanged: (selection) {
                          setState(() {
                            _selectedFilter = selection.first;
                          });
                        },
                      ),
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () =>
                        friendsProvider.loadFriends(currentUser.uuid),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: isSearchActive
                          ? _buildSearchSection(
                              friendsProvider: friendsProvider,
                              theme: theme,
                              compactFilledStyle: compactFilledStyle,
                            )
                          : _buildFilteredListSection(
                              friendsProvider: friendsProvider,
                              theme: theme,
                              compactFilledStyle: compactFilledStyle,
                              compactOutlinedStyle: compactOutlinedStyle,
                            ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
