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

    // Save task visibility inside the bio using the hide_tasks marker.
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

  Future<void> _showChangePasswordDialog(UserModel currentUser) async {
    final profileProvider = context.read<ProfileProvider>();

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return ChangePasswordDialog(
          currentUser: currentUser,
          profileProvider: profileProvider,
        );
      },
    );

    if (!mounted) return;

    if (result == true) {
      AppSnackBar.showSuccess(
        context,
        'Password changed successfully!',
      );
    }
  }

  Widget _buildAvatarPreview(UserModel user) {
    final theme = Theme.of(context);

    return Stack(
      alignment: Alignment.bottomRight,
      children: [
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
          backgroundColor: theme.colorScheme.primary,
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
          child: Text(
            'Please log in to view and edit your profile.',
          ),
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
                      Center(
                        child: _buildAvatarPreview(currentUser),
                      ),
                      const SizedBox(height: AppSpacing.xs),

                      Center(
                        child: Text(
                          currentUser.email,
                          style: theme.textTheme.bodySmall,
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
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          _showLoggedTasks
                              ? 'Other users can see your daily tasks on your profile'
                              : 'Your daily tasks are hidden from other users',
                        ),
                        value: _showLoggedTasks,
                        onChanged: profileProvider.isSaving
                            ? null
                            : (val) {
                                setState(() {
                                  _showLoggedTasks = val;
                                });
                              },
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
                                      padding: EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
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
                                      style: theme.textTheme.bodySmall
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
                                          bottom: 6,
                                        ),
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
                                                  : theme
                                                        .colorScheme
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
                                                    color: theme
                                                        .colorScheme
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

                      const SizedBox(height: AppSpacing.md),
                      FilledButton.tonalIcon(
                        onPressed:
                            profileProvider.isSaving ||
                                profileProvider.isChangingPassword
                            ? null
                            : () => _showChangePasswordDialog(currentUser),
                        label: const Text('Change Password'),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          minimumSize: const Size(
                            double.infinity,
                            50,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),

                      const SizedBox(height: AppSpacing.md),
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

class ChangePasswordDialog extends StatefulWidget {
  final UserModel currentUser;
  final ProfileProvider profileProvider;

  const ChangePasswordDialog({
    super.key,
    required this.currentUser,
    required this.profileProvider,
  });

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();

  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    if (_isSubmitting) return;

    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final result = await widget.profileProvider.changePassword(
      currentUser: widget.currentUser,
      currentPassword: _currentPasswordController.text,
      newPassword: _newPasswordController.text,
    );

    if (!mounted) return;

    if (result.success) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _isSubmitting = false;
      });

      AppSnackBar.showError(context, result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      title: Row(
        children: [
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Change password'),
                SizedBox(height: 3),
                Text(
                  'Update the password you use to sign in.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 18),
              TextFormField(
                controller: _currentPasswordController,
                obscureText: _obscureCurrent,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: 'Current password',
                  prefixIcon: const Icon(
                    Icons.lock_outline_rounded,
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureCurrent
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscureCurrent = !_obscureCurrent;
                      });
                    },
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your current password.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 14),
              TextFormField(
                controller: _newPasswordController,
                obscureText: _obscureNew,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: 'New password',
                  prefixIcon: const Icon(
                    Icons.lock_reset_rounded,
                  ),
                  helperText: 'At least 6 characters',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureNew
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscureNew = !_obscureNew;
                      });
                    },
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a new password.';
                  }

                  if (value.length < 6) {
                    return 'Password must be at least 6 characters.';
                  }

                  if (value == _currentPasswordController.text) {
                    return 'New password must be different.';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscureConfirm,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: 'Confirm new password',
                  prefixIcon: const Icon(
                    Icons.verified_user_outlined,
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscureConfirm = !_obscureConfirm;
                      });
                    },
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please confirm your new password.';
                  }

                  if (value != _newPasswordController.text) {
                    return 'Passwords do not match.';
                  }

                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),

        FilledButton(
          onPressed: _isSubmitting ? null : _submitPassword,
          style: FilledButton.styleFrom(
            minimumSize: const Size(142, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _isSubmitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text('Update password'),
        ),
      ],
    );
  }
}
