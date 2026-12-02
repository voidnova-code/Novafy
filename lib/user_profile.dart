import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

@immutable
class UserProfile {
  const UserProfile({
    required this.name,
    this.email = '',
    required this.nickname,
    this.picturePath,
  });

  final String name;
  final String email;
  final String nickname;
  final String? picturePath;

  bool get isConfigured =>
      name.trim().isNotEmpty &&
      email.trim().isNotEmpty &&
      nickname.trim().isNotEmpty;

  String get displayLabel {
    final trimmedNickname = nickname.trim();
    if (trimmedNickname.isNotEmpty) return trimmedNickname;
    return name.trim();
  }

  String? get secondaryLabel {
    final trimmedName = name.trim();
    final trimmedNickname = nickname.trim();
    if (trimmedNickname.isNotEmpty &&
        trimmedName.isNotEmpty &&
        trimmedName.toLowerCase() != trimmedNickname.toLowerCase()) {
      return trimmedName;
    }
    return null;
  }

  String get initial {
    final label = displayLabel;
    if (label.isEmpty) return '';
    return label.substring(0, 1).toUpperCase();
  }
}

class UserProfileStore extends ChangeNotifier {
  UserProfileStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;

  UserProfile? _profile;

  UserProfile? get profile => _profile;
  bool get hasProfile => _profile?.isConfigured ?? false;

  Future<Directory> _getProfileDirectory() async {
    final base = await _directoryProvider();
    final directory = Directory(
      '${base.path}${Platform.pathSeparator}Novafy${Platform.pathSeparator}Profile',
    );
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<File> _getProfileFile() async {
    final directory = await _getProfileDirectory();
    return File('${directory.path}${Platform.pathSeparator}profile.bin');
  }

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      final file = await _getProfileFile();
      if (!await file.exists()) {
        _profile = null;
        return;
      }

      final bytes = await file.readAsBytes();
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        _profile = null;
        return;
      }

      final name = decoded['name'] is String ? decoded['name'] as String : '';
      final email = decoded['email'] is String
          ? decoded['email'] as String
          : '';
      final nickname = decoded['nickname'] is String
          ? decoded['nickname'] as String
          : '';
      final rawPicturePath = decoded['picturePath'] is String
          ? decoded['picturePath'] as String
          : null;

      String? validPicturePath;
      if (rawPicturePath != null &&
          rawPicturePath.isNotEmpty &&
          await File(rawPicturePath).exists()) {
        validPicturePath = rawPicturePath;
      }

      final loaded = UserProfile(
        name: name.trim(),
        email: email.trim(),
        nickname: nickname.trim(),
        picturePath: validPicturePath,
      );
      _profile = loaded.isConfigured ? loaded : null;
    } catch (_) {
      _profile = null;
    } finally {
      notifyListeners();
    }
  }

  Future<void> saveProfile({
    required String name,
    required String nickname,
    String? email,
    String? sourcePicturePath,
    bool removePicture = false,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = (email ?? _profile?.email ?? '').trim();
    final trimmedNickname = nickname.trim();

    if (kIsWeb) {
      _profile = UserProfile(
        name: trimmedName,
        email: trimmedEmail,
        nickname: trimmedNickname,
      );
      notifyListeners();
      return;
    }

    final directory = await _getProfileDirectory();
    final previousPicturePath = _profile?.picturePath;
    String? finalPicturePath = removePicture ? null : previousPicturePath;

    if (removePicture && previousPicturePath != null) {
      final oldFile = File(previousPicturePath);
      if (await oldFile.exists()) {
        await oldFile.delete();
      }
    } else if (sourcePicturePath != null &&
        sourcePicturePath != previousPicturePath) {
      final sourceFile = File(sourcePicturePath);
      if (await sourceFile.exists()) {
        final timestamp = DateTime.now().microsecondsSinceEpoch;
        final destination = File(
          '${directory.path}${Platform.pathSeparator}avatar_$timestamp.jpg',
        );
        await sourceFile.copy(destination.path);
        finalPicturePath = destination.path;

        if (previousPicturePath != null &&
            previousPicturePath != destination.path) {
          final oldFile = File(previousPicturePath);
          if (await oldFile.exists()) {
            await oldFile.delete();
          }
        }
      }
    }

    final updated = UserProfile(
      name: trimmedName,
      email: trimmedEmail,
      nickname: trimmedNickname,
      picturePath: finalPicturePath,
    );

    final profileFile = File(
      '${directory.path}${Platform.pathSeparator}profile.bin',
    );
    final payload = utf8.encode(
      jsonEncode({
        'name': updated.name,
        'email': updated.email,
        'nickname': updated.nickname,
        'picturePath': updated.picturePath,
      }),
    );
    await profileFile.writeAsBytes(payload, flush: true);

    _profile = updated;
    notifyListeners();
  }
}
