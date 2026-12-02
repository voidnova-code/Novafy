import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'song.dart';

class CloudMusicStore {
  CloudMusicStore(this.client);

  static const bucketName = 'novafy-music';

  final SupabaseClient client;

  String? get currentUserId => client.auth.currentUser?.id;

  Future<List<Song>> loadSongs() async {
    final rows = await client
        .from('songs')
        .select('user_id, title, artist, storage_path, cover_art_path')
        .order('created_at');

    return Future.wait(
      rows.map((row) async {
        final coverArtStoragePath = row['cover_art_path'] as String?;
        return Song(
          title: row['title'] as String,
          artist: row['artist'] as String,
          path: row['storage_path'] as String,
          coverArtPath: coverArtStoragePath == null
              ? null
              : await createCoverArtUrl(coverArtStoragePath),
          coverArtStoragePath: coverArtStoragePath,
          ownerId: row['user_id'] as String,
          isCloud: true,
        );
      }),
    );
  }

  Future<List<CloudPlaylist>> loadPlaylists() async {
    final rows = await client
        .from('shared_playlists')
        .select('id, owner_id, name, song_paths')
        .order('created_at');

    return [
      for (final row in rows)
        CloudPlaylist(
          id: row['id'] as String,
          ownerId: row['owner_id'] as String,
          name: row['name'] as String,
          songPaths: (row['song_paths'] as List).whereType<String>().toList(),
        ),
    ];
  }

  Future<String> savePlaylist({
    String? id,
    required String name,
    required List<String> songPaths,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in before saving a playlist.');
    }

    final row = await client
        .from('shared_playlists')
        .upsert({
          ...?(id == null ? null : {'id': id}),
          'owner_id': userId,
          'name': name,
          'song_paths': songPaths,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: id == null ? 'owner_id,name' : 'id')
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<Map<String, dynamic>?> loadLibraryState() async {
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in before loading your cloud library.');
    }

    final row = await client
        .from('user_library_state')
        .select('state')
        .eq('user_id', userId)
        .maybeSingle();
    final state = row?['state'];
    if (state == null) return null;
    if (state is! Map) {
      throw StateError('The cloud library state is invalid.');
    }
    return Map<String, dynamic>.from(state);
  }

  Future<void> saveLibraryState(Map<String, dynamic> state) async {
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in before saving your cloud library.');
    }
    await client.from('user_library_state').upsert({
      'user_id': userId,
      'state': state,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id');
  }

  Future<Song> uploadSong(
    File file, {
    required String title,
    required String artist,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in before uploading music.');
    }

    final extension = _extension(file.path);
    final suffix = Random.secure().nextInt(0x7fffffff).toRadixString(16);
    final storagePath =
        '$userId/${DateTime.now().microsecondsSinceEpoch}_$suffix$extension';

    await client.storage
        .from(bucketName)
        .upload(
          storagePath,
          file,
          fileOptions: FileOptions(contentType: _contentType(extension)),
        );

    try {
      await client.from('songs').insert({
        'user_id': userId,
        'title': title,
        'artist': artist,
        'storage_path': storagePath,
      });
    } catch (error) {
      await client.storage.from(bucketName).remove([storagePath]);
      rethrow;
    }

    return Song(
      title: title,
      artist: artist,
      path: storagePath,
      ownerId: userId,
      isCloud: true,
    );
  }

  Future<String> createPlaybackUrl(String storagePath) {
    return client.storage
        .from(bucketName)
        .createSignedUrl(storagePath, const Duration(hours: 1).inSeconds);
  }

  Future<String> createCoverArtUrl(String storagePath) {
    return client.storage
        .from(bucketName)
        .createSignedUrl(storagePath, const Duration(hours: 1).inSeconds);
  }

  Future<Song> updateSong(
    Song song, {
    String? newCoverArtFilePath,
    bool clearCoverArt = false,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw StateError('Sign in before updating cloud music.');
    }

    String? newCoverStoragePath = song.coverArtStoragePath;
    String? newCoverUrl = song.coverArtPath;
    String? uploadedCoverStoragePath;
    if (newCoverArtFilePath != null) {
      final file = File(newCoverArtFilePath);
      if (!await file.exists()) {
        throw FileSystemException(
          'Cover art file no longer exists.',
          file.path,
        );
      }
      final extension = _extension(file.path);
      final contentType = _coverContentType(extension);
      final suffix = Random.secure().nextInt(0x7fffffff).toRadixString(16);
      final storagePath =
          '$userId/covers/${DateTime.now().microsecondsSinceEpoch}_$suffix$extension';
      await client.storage
          .from(bucketName)
          .upload(
            storagePath,
            file,
            fileOptions: FileOptions(contentType: contentType),
          );
      newCoverStoragePath = storagePath;
      uploadedCoverStoragePath = storagePath;
    } else if (clearCoverArt) {
      newCoverStoragePath = null;
      newCoverUrl = null;
    }

    final update = <String, Object?>{
      'title': song.title,
      'artist': song.artist,
    };
    if (newCoverArtFilePath != null || clearCoverArt) {
      update['cover_art_path'] = newCoverStoragePath;
    }

    try {
      await client.from('songs').update(update).eq('storage_path', song.path);
    } catch (error) {
      if (uploadedCoverStoragePath != null) {
        await client.storage.from(bucketName).remove([
          uploadedCoverStoragePath,
        ]);
      }
      rethrow;
    }

    final previousCoverStoragePath = song.coverArtStoragePath;
    if (previousCoverStoragePath != null &&
        previousCoverStoragePath != newCoverStoragePath) {
      await client.storage.from(bucketName).remove([previousCoverStoragePath]);
    }
    if (newCoverArtFilePath != null && newCoverStoragePath != null) {
      newCoverUrl = await createCoverArtUrl(newCoverStoragePath);
    }

    return Song(
      title: song.title,
      artist: song.artist,
      path: song.path,
      coverArtPath: newCoverUrl,
      coverArtStoragePath: newCoverStoragePath,
      ownerId: song.ownerId,
      isCloud: true,
    );
  }

  Future<void> deleteSong(Song song) async {
    final metadata = await client
        .from('songs')
        .select('cover_art_path')
        .eq('storage_path', song.path)
        .maybeSingle();
    await client.storage.from(bucketName).remove([song.path]);
    final coverArtStoragePath = metadata?['cover_art_path'] as String?;
    if (coverArtStoragePath != null) {
      await client.storage.from(bucketName).remove([coverArtStoragePath]);
    }
    await client.from('songs').delete().eq('storage_path', song.path);
  }

  String _extension(String path) {
    final dot = path.lastIndexOf('.');
    return dot < 0 ? '' : path.substring(dot).toLowerCase();
  }

  String _contentType(String extension) {
    return switch (extension) {
      '.mp3' => 'audio/mpeg',
      '.m4a' => 'audio/mp4',
      '.wav' => 'audio/wav',
      '.flac' => 'audio/flac',
      '.aac' => 'audio/aac',
      '.ogg' => 'audio/ogg',
      _ => 'application/octet-stream',
    };
  }

  String _coverContentType(String extension) {
    return switch (extension) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => throw UnsupportedError('Unsupported cover art format: $extension'),
    };
  }
}

class CloudPlaylist {
  const CloudPlaylist({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.songPaths,
  });

  final String id;
  final String ownerId;
  final String name;
  final List<String> songPaths;
}
