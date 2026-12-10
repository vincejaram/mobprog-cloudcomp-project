import 'dart:async';

import 'package:buddy_system/models/friend_model.dart';
import 'package:buddy_system/models/search_user_model.dart';
import 'package:buddy_system/models/task_model.dart';
import 'package:buddy_system/models/user_model.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/providers/auth_provider.dart';
import '../../profile/services/api_profile_service.dart';
import '../../tasks/services/tasks_service.dart';
import '../providers/friends_provider.dart';

enum _FriendsFilter { friends, requests, sent }

enum _FriendMenuAction { unfriend }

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

  //bottom sheet para makita live profile, bio, highest streak, at logged tasks ng ibang user
  void _showUserProfileSheet({
    required String uuid,
    required String username,
    String fullName = '',
    required String profilePicUrl,
    required String bio,
    bool showLoggedTasks = true,
    int? streakCount,
  }) {
    final theme = Theme.of(context);
    final profileFuture = uuid.trim().isNotEmpty
        ? ApiProfileService().getProfile(uuid.trim()).catchError((_) => null)
        : Future<UserModel?>.value(null);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.80,
              ),
              child: FutureBuilder<UserModel?>(
                future: profileFuture,
                builder: (context, profileSnap) {
                  final liveProfile = profileSnap.data;
                  final effectiveFullName =
                      liveProfile != null &&
                          liveProfile.fullName.trim().isNotEmpty
                      ? liveProfile.fullName.trim()
                      : fullName.trim();
                  final displayTitle = effectiveFullName.isNotEmpty
                      ? effectiveFullName
                      : username;
                  final effectiveAvatar =
                      (liveProfile?.profilePicUrl.trim().isNotEmpty ?? false)
                      ? liveProfile!.profilePicUrl
                      : profilePicUrl;

                  // kunin ang live bio at effectiveShowLoggedTasks mula sa /profile endpoint
                  final rawBio = liveProfile?.bio ?? bio;
                  final cleanBio = rawBio
                      .replaceAll(UserModel.hideTasksMarker, '')
                      .trim();
                  final canShowTasks = liveProfile != null
                      ? liveProfile.effectiveShowLoggedTasks
                      : (showLoggedTasks &&
                            !rawBio.contains(UserModel.hideTasksMarker));

                  // gamitin ang highest streak mula sa profile kung mas mataas sa current buddy streak
                  final int? effectiveHighestStreak = () {
                    final fromProfile = liveProfile?.highestStreak ?? 0;
                    final fromCard = streakCount ?? 0;
                    final maxVal = fromProfile > fromCard
                        ? fromProfile
                        : fromCard;
                    return (streakCount != null || maxVal > 0) ? maxVal : null;
                  }();

                  return SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 20),
                        UserAvatar(
                          imageUrl: effectiveAvatar,
                          seed: uuid.isNotEmpty ? uuid : username,
                          radius: 38,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          displayTitle,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (username.trim().isNotEmpty &&
                            displayTitle != username) ...[
                          const SizedBox(height: 2),
                          Text(
                            '@$username',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (effectiveHighestStreak != null) ...[
                          const SizedBox(height: 10),
                          Chip(
                            avatar: const Icon(
                              Icons.local_fire_department_rounded,
                              size: 18,
                              color: Colors.deepOrange,
                            ),
                            label: Text(
                              'Highest Streak: $effectiveHighestStreak days',
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bio',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (profileSnap.connectionState ==
                                      ConnectionState.waiting &&
                                  cleanBio.isEmpty)
                                const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                Text(
                                  cleanBio.isNotEmpty
                                      ? cleanBio
                                      : 'No bio added yet.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontStyle: cleanBio.isEmpty
                                        ? FontStyle.italic
                                        : null,
                                    color: cleanBio.isEmpty
                                        ? theme.colorScheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Logged Daily Tasks',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (profileSnap.connectionState ==
                                  ConnectionState.waiting)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Center(
                                    child: SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                )
                              else if (!canShowTasks)
                                Text(
                                  'This user hid their logged tasks.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              else
                                FutureBuilder<List<TaskModel>>(
                                  future: TasksService().getTasks(
                                    userUuid: uuid.trim(),
                                  ),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState ==
                                        ConnectionState.waiting) {
                                      return const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Center(
                                          child: SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    if (snapshot.hasError) {
                                      return Text(
                                        'Unable to load tasks.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontStyle: FontStyle.italic,
                                            ),
                                      );
                                    }
                                    final tasks = snapshot.data ?? [];
                                    if (tasks.isEmpty) {
                                      return Text(
                                        'No logged tasks yet.',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontStyle: FontStyle.italic,
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      );
                                    }
                                    return Column(
                                      children: tasks.map((task) {
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                task.isCompleted
                                                    ? Icons.check_circle_rounded
                                                    : Icons
                                                          .radio_button_unchecked_rounded,
                                                size: 18,
                                                color: task.isCompleted
                                                    ? Colors.green
                                                    : theme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  task.title,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: theme
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  task.category,
                                                  style: theme
                                                      .textTheme
                                                      .labelSmall,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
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
        'Buddy request sent to ${targetUser.username}.',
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
        'You are now buddies with $displayName!',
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
        final cleanCandidateBio = candidate.bio
            .replaceAll(UserModel.hideTasksMarker, '')
            .trim();
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              //tap para makita bio at profile ng candidate user
              onTap: () => _showUserProfileSheet(
                uuid: candidate.uuid,
                username: candidate.username,
                fullName: candidate.fullName,
                profilePicUrl: candidate.profilePicUrl,
                bio: candidate.bio,
                showLoggedTasks: candidate.showLoggedTasks,
              ),
              leading: UserAvatar(
                imageUrl: candidate.profilePicUrl,
                seed: candidate.uuid.isNotEmpty
                    ? candidate.uuid
                    : candidate.username,
              ),
              title: Text(candidate.username),
              subtitle: Text(
                cleanCandidateBio.isNotEmpty
                    ? '${candidate.fullName} • $cleanCandidateBio'
                    : candidate.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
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
              title: 'No buddies yet',
              subtitle:
                  'Search by username above to send a buddy request and start building your streak.',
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
                //tap para makita bio profile ng friend
                onTap: () => _showUserProfileSheet(
                  uuid: friend.friendUuid,
                  username: name,
                  profilePicUrl: friend.profilePicUrl,
                  bio: friend.bio,
                  showLoggedTasks: friend.showLoggedTasks,
                  streakCount: friend.streakCount,
                ),
                leading: UserAvatar(
                  imageUrl: friend.profilePicUrl,
                  seed: friend.friendUuid.isNotEmpty ? friend.friendUuid : name,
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
                trailing: PopupMenuButton<_FriendMenuAction>(
                  tooltip: 'More options',
                  enabled: !friendsProvider.isUpdatingFriend,
                  icon: Icon(
                    Icons.more_vert,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onSelected: (action) {
                    if (action == _FriendMenuAction.unfriend) {
                      _onRemoveOrDecline(
                        friend,
                        title: 'Remove $name?',
                        message:
                            'Are you sure you want to remove $name from your buddies list?',
                        confirmLabel: 'Remove',
                        successMessage: 'Removed $name from your buddies.',
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<_FriendMenuAction>(
                      value: _FriendMenuAction.unfriend,
                      child: Row(
                        children: [
                          Icon(
                            Icons.person_remove_outlined,
                            color: theme.colorScheme.error,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Remove Buddy',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                      ),
                    ),
                  ],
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
              title: 'No buddy requests',
              subtitle: 'Incoming buddy requests will show up here.',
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
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                //tap para makita bio ng nag-send ng friend request
                onTap: () => _showUserProfileSheet(
                  uuid: request.friendUuid,
                  username: name,
                  profilePicUrl: request.profilePicUrl,
                  bio: request.bio,
                  showLoggedTasks: request.showLoggedTasks,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          UserAvatar(
                            imageUrl: request.profilePicUrl,
                            seed: request.friendUuid.isNotEmpty
                                ? request.friendUuid
                                : name,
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
                                          'Decline buddy request from $name?',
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
                  'Buddy requests you send will appear here until accepted.',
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
                // para makita ang profile ng sent request
                onTap: () => _showUserProfileSheet(
                  uuid: sent.friendUuid,
                  username: name,
                  profilePicUrl: sent.profilePicUrl,
                  bio: sent.bio,
                  showLoggedTasks: sent.showLoggedTasks,
                ),
                leading: UserAvatar(
                  imageUrl: sent.profilePicUrl,
                  seed: sent.friendUuid.isNotEmpty ? sent.friendUuid : name,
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
                          message: 'Cancel your buddy request to $name?',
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
        title: const Text('Buddies'),
      ),
      body: currentUser == null
          ? const Center(child: Text('Please log in to manage buddies.'))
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
                            label: Text('Buddies ($acceptedCount)'),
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