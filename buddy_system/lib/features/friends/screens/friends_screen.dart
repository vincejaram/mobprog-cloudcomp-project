// need ng username uniqueness check sa backend to avoid username duplication
// since username yung magiging basehan ng search bar sa friend list

import 'dart:async';

import 'package:buddy_system/features/models/search_user_model.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/providers/auth_provider.dart';
import '../../../core/widgets/app_feedback.dart';
import '../providers/friends_provider.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  bool _didInitialLoad = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialLoad) {
      _didInitialLoad = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            context.read<FriendsProvider>().loadFriends(user.uuid);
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
      AppSnackBar.showSuccess(context, result.message);
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().currentUser;
    final friendsProvider = context.watch<FriendsProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
      ),
      body: currentUser == null
          ? const Center(child: Text('Please log in to manage friends.'))
          : RefreshIndicator(
              onRefresh: () => friendsProvider.loadFriends(currentUser.uuid),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search by username...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _debounce?.cancel();
                                _searchController.clear();
                                context.read<FriendsProvider>().clearSearch();
                                setState(() {});
                              },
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
                  const SizedBox(height: 16),
                  if (friendsProvider.isSearching)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (friendsProvider.hasSearched) ...[
                    Text(
                      'Search Results',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (friendsProvider.searchResults.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No users found with that username.'),
                      )
                    else
                      ...friendsProvider.searchResults.map((candidate) {
                        final alreadyAdded = friendsProvider.isAlreadyFriend(
                          candidate.uuid,
                        );
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundImage:
                                  candidate.profilePicUrl.isNotEmpty
                                  ? NetworkImage(candidate.profilePicUrl)
                                  : null,
                              child: candidate.profilePicUrl.isEmpty
                                  ? const Icon(Icons.person_rounded)
                                  : null,
                            ),
                            title: Text(candidate.username),
                            subtitle: Text(candidate.fullName),
                            trailing: alreadyAdded
                                ? const Chip(label: Text('Friends'))
                                : FilledButton(
                                    onPressed: friendsProvider.isAddingFriend
                                        ? null
                                        : () => _onAddFriend(candidate),
                                    child: const Text('Add'),
                                  ),
                          ),
                        );
                      }),
                    const Divider(height: 28),
                  ],
                  Text(
                    'My Friends (${friendsProvider.friends.length})',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (friendsProvider.isLoadingFriends)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (friendsProvider.friends.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No friends yet. Search by username above to add a buddy.',
                      ),
                    )
                  else
                    ...friendsProvider.friends.map((friend) {
                      return Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person_rounded),
                          ),
                          title: Text(
                            friend.friendUsername.isNotEmpty
                                ? friend.friendUsername
                                : friend.friendUuid,
                          ),
                          subtitle: Text('Status: ${friend.status}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_fire_department_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 4),
                              Text('${friend.streakCount}'),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
