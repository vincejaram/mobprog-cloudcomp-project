import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/app_config.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/task_model.dart';
import '../../../models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../tasks/services/tasks_service.dart';
import '../providers/profile_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _bioController = TextEditingController();
  final _picker = ImagePicker();

  Uint8List? _selectedImage;
  String _selectedContentType = 'image/jpeg';
  bool _initializedFromUser = false;
  bool _removeAvatar = false;
  bool _showLoggedTasks = true;
  Future<List<TaskModel>>? _myTasksFuture;

  void _populateFields(UserModel user) {
    if (_initializedFromUser) return;
    _firstNameController.text = user.firstName;
    _lastNameController.text = user.lastName;
    _usernameController.text = user.username;
    _bioController.text = user.cleanBio;
    _showLoggedTasks = user.effectiveShowLoggedTasks;
    _myTasksFuture = TasksService().getTasks(userUuid: user.uuid);
    _initializedFromUser = true;
    _loadLocalTaskVisibilityPref(user.uuid);
  }

  Future<void> _loadLocalTaskVisibilityPref(String uuid) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool('show_logged_tasks_$uuid');
    if (saved != null && mounted) {
      setState(() => _showLoggedTasks = saved);
    }
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar(ImageSource source) async {
    final profileProvider = context.read<ProfileProvider>();
    if (profileProvider.isSaving) return;

    final pickedFile = await _picker.pickImage(
      source: source,
      maxWidth: 800,
      imageQuality: 85,
    );

    if (pickedFile == null || !mounted) return;

    final bytes = await pickedFile.readAsBytes();
    if (!mounted) return;

    final lowerName = pickedFile.name.toLowerCase();
    final detectedType = lowerName.endsWith('.png')
        ? 'image/png'
        : lowerName.endsWith('.webp')
        ? 'image/webp'
        : 'image/jpeg';

    setState(() {
      _selectedImage = bytes;
      _selectedContentType = detectedType;
      _removeAvatar = false;
    });
  }

  void _showAvatarSourceSheet(UserModel user) {
    final profileProvider = context.read<ProfileProvider>();
    if (profileProvider.isSaving) return;

    final hasExistingAvatar =
        _selectedImage != null ||
        (!_removeAvatar && user.profilePicUrl.trim().isNotEmpty);

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAvatar(ImageSource.gallery);
              },
            ),
            if (hasExistingAvatar)
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remove Photo',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _selectedImage = null;
                    _removeAvatar = true;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSave(UserModel currentUser) async {
    FocusScope.of(context).unfocus();
    final profileProvider = context.read<ProfileProvider>();
    final authProvider = context.read<AuthProvider>();
    profileProvider.clearError();

    if (!_formKey.currentState!.validate()) return;

    // ikabit ang [hide_tasks] sa bio kapag naka-off para ma-save sa DynamoDB kahit walang backend change
    final cleanInputBio = _bioController.text
        .replaceAll(UserModel.hideTasksMarker, '')
        .trim();
    final encodedBio = _showLoggedTasks
        ? cleanInputBio
        : (cleanInputBio.isEmpty
            ? UserModel.hideTasksMarker
            : '$cleanInputBio ${UserModel.hideTasksMarker}');

    final result = await profileProvider.saveProfile(
      currentUser: currentUser,
      username: _usernameController.text,
      firstName: _firstNameController.text,
      lastName: _lastNameController.text,
      bio: encodedBio,
      newAvatarImage: _removeAvatar ? null : _selectedImage,
      avatarContentType: _selectedContentType,
      removeAvatar: _removeAvatar,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      'show_logged_tasks_${currentUser.uuid}',
      _showLoggedTasks,
    );

    if (!mounted) return;

    if (result.success) {
      final baseUser =
          result.user ??
          currentUser.copyWith(
            username: _usernameController.text.trim(),
            firstName: _firstNameController.text.trim(),
            lastName: _lastNameController.text.trim(),
            bio: encodedBio,
            profilePicUrl: _removeAvatar ? '' : currentUser.profilePicUrl,
          );
      final updatedUser = baseUser.copyWith(
        bio: encodedBio,
        showLoggedTasks: _showLoggedTasks,
      );

      if (currentUser.profilePicUrl.trim().isNotEmpty) {
        await NetworkImage(currentUser.profilePicUrl.trim()).evict();
      }
      authProvider.updateUser(updatedUser);

      setState(() {
        _selectedImage = null;
        _removeAvatar = false;
      });

      AppSnackBar.showSuccess(context, result.message);
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  Widget _buildAvatarPreview(UserModel user) {
    final theme = Theme.of(context);

    return Stack(
      alignment: Alignment.bottomRight,
      children: [
        // showing picked memory photo or avatar (fallback lang dicebear api)
        if (_selectedImage != null && !_removeAvatar)
          CircleAvatar(
            radius: 48,
            backgroundColor: theme.colorScheme.primaryContainer,
            backgroundImage: MemoryImage(_selectedImage!),
          )
        else
          UserAvatar(
            imageUrl: _removeAvatar ? '' : user.profilePicUrl,
            seed: user.uuid,
            radius: 48,
          ),
        CircleAvatar(
          radius: 17,
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 18,
            color: theme.colorScheme.onPrimary,
            onPressed: () => _showAvatarSourceSheet(user),
            icon: const Icon(Icons.camera_alt_outlined),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authProvider = context.watch<AuthProvider>();
    final profileProvider = context.watch<ProfileProvider>();
    final currentUser = authProvider.currentUser;

    if (currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(
          child: Text('Please log in to view and edit your profile.'),
        ),
      );
    }

    _populateFields(currentUser);

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ThemeAwareCard(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: _buildAvatarPreview(currentUser)),
                      const SizedBox(height: AppSpacing.xs),
                      Center(
                        child: Text(
                          currentUser.email,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (profileProvider.errorMessage != null) ...[
                        StatusBanner(
                          message: profileProvider.errorMessage!,
                          isError: true,
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      CustomTextField(
                        controller: _firstNameController,
                        label: 'First Name',
                        prefixIcon: Icons.person_outline_rounded,
                        keyboardType: TextInputType.name,
                        validator: Validators.validatefirstName,
                        enabled: !profileProvider.isSaving,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      CustomTextField(
                        controller: _lastNameController,
                        label: 'Last Name',
                        prefixIcon: Icons.person_outline_rounded,
                        keyboardType: TextInputType.name,
                        validator: Validators.validatelastName,
                        enabled: !profileProvider.isSaving,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      CustomTextField(
                        controller: _usernameController,
                        label: 'Username',
                        prefixIcon: Icons.alternate_email_rounded,
                        validator: Validators.validateUsername,
                        enabled: !profileProvider.isSaving,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      CustomTextField(
                        controller: _bioController,
                        label: 'Bio',
                        prefixIcon: Icons.edit_note_rounded,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.done,
                        enabled: !profileProvider.isSaving,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Show Logged Tasks on Profile',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          _showLoggedTasks
                              ? 'Other users can see your daily tasks on your profile'
                              : 'Your daily tasks are hidden from other users',
                        ),
                        value: _showLoggedTasks,
                        onChanged: profileProvider.isSaving
                            ? null
                            : (val) => setState(() => _showLoggedTasks = val),
                      ),
                      if (_showLoggedTasks) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Profile Preview • Logged Daily Tasks',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              FutureBuilder<List<TaskModel>>(
                                future: _myTasksFuture,
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 8),
                                      child: Center(
                                        child: SizedBox(
                                          height: 18,
                                          width: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  final tasks = snapshot.data ?? [];
                                  if (tasks.isEmpty) {
                                    return Text(
                                      'No logged tasks yet.',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        fontStyle: FontStyle.italic,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    );
                                  }
                                  return Column(
                                    children: tasks.map((task) {
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 6),
                                        child: Row(
                                          children: [
                                            Icon(
                                              task.isCompleted
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked_rounded,
                                              size: 16,
                                              color: task.isCompleted
                                                  ? Colors.green
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                task.title,
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ),
                                            Text(
                                              task.category,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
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
                      const SizedBox(height: AppSpacing.lg),
                      PrimaryButton(
                        label: 'Save Changes',
                        isLoading: profileProvider.isSaving,
                        onPressed: () => _handleSave(currentUser),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}