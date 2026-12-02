import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:material_ui/material_ui.dart';

import 'user_profile.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.profileStore,
    this.onSignOut,
    this.onProfileChanged,
  });

  final UserProfileStore profileStore;
  final Future<void> Function()? onSignOut;
  final Future<void> Function({
    required String name,
    required String nickname,
    String? password,
  })?
  onProfileChanged;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _nicknameController;
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  String? _previewPicturePath;
  bool _removePicture = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.profileStore.profile;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _emailController = TextEditingController(text: profile?.email ?? '');
    _nicknameController = TextEditingController(text: profile?.nickname ?? '');
    _previewPicturePath = profile?.picturePath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _nicknameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _pickPicture() async {
    if (kIsWeb) {
      _showMessage('Profile picture selection is not supported on web.');
      return;
    }

    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (picked.isEmpty || picked.first.path == null) return;

    var selectedPath = picked.first.path!;
    if (Platform.isAndroid || Platform.isIOS) {
      final cropped = await ImageCropper().cropImage(
        sourcePath: selectedPath,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 90,
        maxWidth: 800,
        maxHeight: 800,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Resize profile picture',
            toolbarColor: const Color(0xFF121212),
            toolbarWidgetColor: Colors.white,
            backgroundColor: const Color(0xFF121212),
            activeControlsWidgetColor: const Color(0xFF1ED760),
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
            freeStyleCropEnabled: true,
            hideBottomControls: false,
          ),
        ],
      );
      if (cropped == null) return;
      selectedPath = cropped.path;
    }

    if (!mounted) return;
    setState(() {
      _previewPicturePath = selectedPath;
      _removePicture = false;
    });
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    final nickname = _nicknameController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (name.isEmpty || nickname.isEmpty) {
      _showMessage('Please enter your name and nickname');
      return;
    }
    if (password.isNotEmpty && password != confirmPassword) {
      _showMessage('The new passwords do not match.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onProfileChanged?.call(
        name: name,
        nickname: nickname,
        password: password.isEmpty ? null : password,
      );
      await widget.profileStore.saveProfile(
        name: name,
        nickname: nickname,
        sourcePicturePath: _removePicture ? null : _previewPicturePath,
        removePicture: _removePicture,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        _showMessage('Could not save profile: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF282828),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPreview =
        !_removePicture &&
        _previewPicturePath != null &&
        File(_previewPicturePath!).existsSync();

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0B0B),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Edit Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _isSaving ? null : _pickPicture,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF181818),
                            border: Border.all(
                              color: const Color(0xFF333333),
                              width: 2,
                            ),
                            image: hasPreview
                                ? DecorationImage(
                                    image: FileImage(
                                      File(_previewPicturePath!),
                                    ),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: hasPreview
                              ? null
                              : const Icon(
                                  Icons.person,
                                  color: Color(0xFF1ED760),
                                  size: 54,
                                ),
                        ),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF1ED760),
                          ),
                          child: const Icon(
                            Icons.camera_alt_outlined,
                            color: Colors.black,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: _isSaving ? null : _pickPicture,
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          color: Color(0xFF1ED760),
                        ),
                        label: Text(
                          hasPreview ? 'Change photo' : 'Add photo (optional)',
                          style: const TextStyle(color: Color(0xFF1ED760)),
                        ),
                      ),
                      if (hasPreview)
                        TextButton.icon(
                          onPressed: _isSaving
                              ? null
                              : () => setState(() {
                                  _previewPicturePath = null;
                                  _removePicture = true;
                                }),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Color(0xFFFF6B6B),
                          ),
                          label: const Text(
                            'Remove',
                            style: TextStyle(color: Color(0xFFFF6B6B)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration('Name'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    readOnly: true,
                    controller: _emailController,
                    style: const TextStyle(color: Color(0xFF888888)),
                    decoration: _inputDecoration('Email'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nicknameController,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration('Nickname'),
                  ),
                  if (widget.onProfileChanged != null) ...[
                    const SizedBox(height: 24),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Change password',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration('New password (optional)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmPasswordController,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration('Confirm new password'),
                    ),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _saveProfile,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1ED760),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Text(
                              'Save Profile',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  if (widget.onSignOut != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _isSaving ? null : widget.onSignOut,
                      icon: const Icon(Icons.logout, color: Color(0xFFFF6B6B)),
                      label: const Text(
                        'Sign out',
                        style: TextStyle(color: Color(0xFFFF6B6B)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFFB3B3B3)),
      filled: true,
      fillColor: const Color(0xFF181818),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF333333)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF1ED760), width: 2),
      ),
    );
  }
}
