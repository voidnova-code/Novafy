import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'song.dart';
import 'novafy_audio_handler.dart';
import 'cloud_music_store.dart';

export 'song.dart';

enum PlaylistPlayMode { queue, random }

class Playlist {
  Playlist({
    required this.name,
    required this.songs,
    this.id,
    this.ownerId,
    this.isSaved = false,
  });

  String? id;
  String? ownerId;
  final String name;
  final List<Song> songs;
  bool isSaved;
}

class MusicLibrary extends ChangeNotifier {
  static const likedPlaylistName = 'Liked';

  final List<Song> songs = [];
  final List<Playlist> availablePlaylists = [];
  final List<Song> recentlyPlayed = [];
  final List<Playlist> recentlyPlayedPlaylists = [];
  final List<Playlist> playlists = [];
  MusicLibrary({
    this.audioHandler,
    this.onPlayAudio,
    this.cloudStore,
    this.isAdmin = false,
    math.Random? random,
  }) : player = audioHandler?.player ?? AudioPlayer(),
       _random = random ?? math.Random() {
    audioHandler?.onPlayRequested = togglePlayback;
    audioHandler?.onSkipNext = next;
    audioHandler?.onSkipPrevious = previous;
    audioHandler?.onToggleLiked = () async {
      final song = nowPlaying;
      if (song != null) toggleLiked(song);
    };
    audioHandler?.onPlaybackStopped = _clearPlaybackState;
    _stateSubscription = player.onPlayerStateChanged.listen((state) {
      _playerState = state;
      isPlaying = state == PlayerState.playing;
      notifyListeners();
    });
    _completeSubscription = player.onPlayerComplete.listen((_) {
      handleTrackCompleted();
    });
  }

  final NovafyAudioHandler? audioHandler;
  final AudioPlayer player;
  final Future<void> Function(Song song)? onPlayAudio;
  final CloudMusicStore? cloudStore;
  final bool isAdmin;
  final math.Random _random;
  StreamSubscription<PlayerState>? _stateSubscription;
  StreamSubscription<void>? _completeSubscription;
  bool isPlaying = false;
  void Function(Object error)? onPlaybackError;
  PlayerState _playerState = PlayerState.stopped;
  Song? nowPlaying;
  Playlist? activePlaylist;
  bool shuffleEnabled = false;
  bool repeatEnabled = false;
  void Function(Object error)? onPersistenceError;
  Future<void>? _legacySongDataCleanup;
  final List<Song> queue = [];
  final List<Song> _shuffledOrder = [];
  final Map<String, PlaylistPlayMode> _playlistModes = {};

  Future<void> load() async {
    try {
      await _clearLocalSongData();

      songs.clear();
      availablePlaylists.clear();
      playlists.clear();
      recentlyPlayed.clear();
      recentlyPlayedPlaylists.clear();
      _playlistModes.clear();
      final cloudSongs = await cloudStore?.loadSongs() ?? <Song>[];
      songs.addAll(cloudSongs);
      final cloudState = await cloudStore?.loadLibraryState();
      final sharedPlaylists =
          await cloudStore?.loadPlaylists() ?? <CloudPlaylist>[];
      _restoreCloudState(cloudState, sharedPlaylists);

      await save();
    } catch (error, stackTrace) {
      if (!playlists.any((playlist) => playlist.name == likedPlaylistName)) {
        playlists.insert(0, Playlist(name: likedPlaylistName, songs: []));
      }
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      if (!playlists.any((playlist) => playlist.name == likedPlaylistName)) {
        playlists.insert(0, Playlist(name: likedPlaylistName, songs: []));
      }
      notifyListeners();
    }
  }

  Future<void> _clearLocalSongData() {
    return _legacySongDataCleanup ??= _performLegacySongDataCleanup();
  }

  Future<void> _performLegacySongDataCleanup() async {
    final preferences = await SharedPreferences.getInstance();
    const preferenceKeys = [
      'novafy_song_paths',
      'novafy_song_titles',
      'novafy_song_artists',
      'novafy_song_cover_arts',
      'novafy_playlists',
      'novafy_playlist_songs',
      'novafy_recent_songs',
      'novafy_recent_playlists',
      'novafy_playlist_modes',
    ];
    for (final key in preferenceKeys) {
      await preferences.remove(key);
    }

    if (kIsWeb || cloudStore == null) return;
    final appDirectory = await getApplicationSupportDirectory();
    final legacyCovers = Directory(
      '${appDirectory.path}${Platform.pathSeparator}Novafy'
      '${Platform.pathSeparator}Covers',
    );
    final legacyMusic = Directory(
      '${appDirectory.path}${Platform.pathSeparator}Novafy'
      '${Platform.pathSeparator}Music',
    );
    for (final directory in [legacyCovers, legacyMusic]) {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
  }

  void _restoreCloudState(
    Map<String, dynamic>? state,
    List<CloudPlaylist> sharedPlaylists,
  ) {
    final userId = cloudStore?.currentUserId;
    final songsByPath = {for (final song in songs) song.path: song};
    final likedPaths = <String>{};
    final rawLikedPaths = state?['liked_song_paths'];
    if (rawLikedPaths is List) {
      likedPaths.addAll(rawLikedPaths.whereType<String>());
    }

    final rawPlaylists = state?['playlists'];
    if (rawPlaylists is List) {
      for (final rawPlaylist in rawPlaylists) {
        if (rawPlaylist is! Map || rawPlaylist['name'] is! String) continue;
        final name = (rawPlaylist['name'] as String).trim();
        final rawSongPaths = rawPlaylist['song_paths'];
        final songPaths = rawSongPaths is List
            ? rawSongPaths.whereType<String>()
            : const <String>[];
        if (name == likedPlaylistName) {
          likedPaths.addAll(songPaths);
          continue;
        }
        if (name.isEmpty ||
            playlists.any((playlist) => playlist.name == name)) {
          continue;
        }

        playlists.add(
          Playlist(
            name: name,
            ownerId: userId,
            songs: songPaths
                .map((path) => songsByPath[path])
                .whereType<Song>()
                .toList(),
          ),
        );
      }
    }

    final savedPlaylistIds =
        (state?['saved_playlist_ids'] as List?)?.whereType<String>().toSet() ??
        <String>{};
    for (final shared in sharedPlaylists) {
      final playlist = Playlist(
        id: shared.id,
        ownerId: shared.ownerId,
        name: shared.name,
        isSaved:
            shared.ownerId != userId && savedPlaylistIds.contains(shared.id),
        songs: shared.songPaths
            .map((path) => songsByPath[path])
            .whereType<Song>()
            .toList(),
      );
      availablePlaylists.add(playlist);
      if (shared.ownerId == userId) {
        playlists.removeWhere(
          (item) => item.ownerId == userId && item.name == shared.name,
        );
        playlists.add(playlist);
      } else if (playlist.isSaved) {
        playlists.add(playlist);
      }
    }

    final liked = Playlist(
      name: likedPlaylistName,
      songs: likedPaths
          .map((path) => songsByPath[path])
          .whereType<Song>()
          .toList(),
    );
    playlists.insert(0, liked);

    final recentSongPaths = state?['recent_song_paths'];
    if (recentSongPaths is List) {
      for (final path in recentSongPaths.whereType<String>()) {
        final song = songs.cast<Song?>().firstWhere(
          (item) => item?.path == path,
          orElse: () => null,
        );
        if (song != null) recentlyPlayed.add(song);
      }
    }

    final recentPlaylistIds = state?['recent_playlist_ids'];
    if (recentPlaylistIds is List) {
      for (final id in recentPlaylistIds.whereType<String>()) {
        final playlist = playlists.cast<Playlist?>().firstWhere(
          (item) => item?.id == id,
          orElse: () => null,
        );
        if (playlist != null) recentlyPlayedPlaylists.add(playlist);
      }
    }
    final recentPlaylistNames = state?['recent_playlist_names'];
    if (recentPlaylistNames is List) {
      for (final name in recentPlaylistNames.whereType<String>()) {
        final playlist = playlists.cast<Playlist?>().firstWhere(
          (item) => item?.name == name,
          orElse: () => null,
        );
        if (playlist != null) recentlyPlayedPlaylists.add(playlist);
      }
    }

    final modes = state?['playlist_modes'];
    if (modes is Map) {
      for (final entry in modes.entries) {
        if (entry.key is! String) continue;
        final playlist = playlists.cast<Playlist?>().firstWhere(
          (item) =>
              item != null &&
              (_modeKey(item) == entry.key || item.name == entry.key),
          orElse: () => null,
        );
        if (playlist == null) continue;
        if (entry.key is String && entry.value == 'random') {
          _playlistModes[_modeKey(playlist)] = PlaylistPlayMode.random;
        } else if (entry.key is String && entry.value == 'queue') {
          _playlistModes[_modeKey(playlist)] = PlaylistPlayMode.queue;
        }
      }
    }
  }

  Future<void> save() async {
    await _clearLocalSongData();
    final store = cloudStore;
    if (store == null) return;

    try {
      for (final playlist in playlists.where(canEditPlaylist)) {
        if (playlist.name == likedPlaylistName) continue;
        final previousModeKey = _modeKey(playlist);
        playlist.id = await store.savePlaylist(
          id: playlist.id,
          name: playlist.name,
          songPaths: [
            for (final song in playlist.songs)
              if (song.isCloud) song.path,
          ],
        );
        playlist.ownerId = store.currentUserId;
        final mode = _playlistModes.remove(previousModeKey);
        if (mode != null) _playlistModes[_modeKey(playlist)] = mode;
        _replaceAvailablePlaylist(playlist);
      }

      final state = <String, dynamic>{
        'liked_song_paths': [
          for (final song in likedPlaylist.songs)
            if (song.isCloud) song.path,
        ],
        'saved_playlist_ids': [
          for (final playlist in playlists)
            if (playlist.isSaved && playlist.id != null) playlist.id!,
        ],
        'recent_song_paths': [
          for (final song in recentlyPlayed)
            if (song.isCloud) song.path,
        ],
        'recent_playlist_ids': [
          for (final playlist in recentlyPlayedPlaylists)
            if (playlist.id != null) playlist.id!,
        ],
        'recent_playlist_names': [
          for (final playlist in recentlyPlayedPlaylists)
            if (playlist.id == null) playlist.name,
        ],
        'playlist_modes': {
          for (final entry in _playlistModes.entries)
            entry.key: entry.value.name,
        },
      };
      await store.saveLibraryState(state);
    } catch (error, stackTrace) {
      final onError = onPersistenceError;
      if (onError == null) {
        Error.throwWithStackTrace(error, stackTrace);
      }
      onError(error);
    }
  }

  void addSongs(List<Song> newSongs) {
    for (final song in newSongs) {
      if (!songs.any((item) => item.path == song.path)) {
        songs.add(song);
        queue.add(song);
      }
    }
    save();
    notifyListeners();
  }

  Future<void> uploadSong(
    File file, {
    required String title,
    required String artist,
  }) async {
    final store = cloudStore;
    if (store == null) {
      throw StateError('Sign in with Supabase before uploading music.');
    }

    final song = await store.uploadSong(file, title: title, artist: artist);
    addSongs([song]);
  }

  Future<void> play(Song song) async {
    try {
      String? cloudUrl;
      if (onPlayAudio == null && song.isCloud) {
        final store = cloudStore;
        if (store == null) {
          throw StateError(
            'Cloud music is unavailable. Sign in and try again.',
          );
        }
        cloudUrl = await store.createPlaybackUrl(song.path);
      }

      nowPlaying = song;
      if (activePlaylist != null &&
          !activePlaylist!.songs.any((item) => item.path == song.path)) {
        activePlaylist = null;
      }
      if (!queue.any((item) => item.path == song.path)) {
        queue.insert(0, song);
      }
      recentlyPlayed.removeWhere((item) => item.path == song.path);
      recentlyPlayed.insert(0, song);
      if (recentlyPlayed.length > 10) {
        recentlyPlayed.removeLast();
      }

      if (onPlayAudio != null) {
        await onPlayAudio!(song);
      } else if (song.isCloud) {
        await audioHandler?.setSong(
          path: song.path,
          title: song.title,
          artist: song.artist,
          coverArtPath: song.coverArtPath,
          isLiked: isLiked(song),
        );
        await player.play(UrlSource(cloudUrl!));
      } else if (!kIsWeb) {
        await audioHandler?.setSong(
          path: song.path,
          title: song.title,
          artist: song.artist,
          coverArtPath: song.coverArtPath,
          isLiked: isLiked(song),
        );
        await player.play(DeviceFileSource(song.path));
      }
      await save();
      notifyListeners();
    } catch (error, stackTrace) {
      final onError = onPlaybackError;
      if (onError == null) {
        Error.throwWithStackTrace(error, stackTrace);
      }
      onError(error);
      notifyListeners();
    }
  }

  Playlist resolvePlaylist(Playlist playlist) {
    return playlists.firstWhere(
      (item) => samePlaylist(item, playlist),
      orElse: () => playlist,
    );
  }

  bool samePlaylist(Playlist first, Playlist second) {
    if (first.id != null || second.id != null) {
      return first.id != null && first.id == second.id;
    }
    return first.ownerId == second.ownerId && first.name == second.name;
  }

  String _modeKey(Playlist playlist) {
    return playlist.id ?? '${playlist.ownerId ?? ''}:${playlist.name}';
  }

  PlaylistPlayMode modeForPlaylist(Playlist playlist) {
    return _playlistModes[_modeKey(playlist)] ?? PlaylistPlayMode.queue;
  }

  Future<void> selectPlaylistMode(
    Playlist playlist,
    PlaylistPlayMode mode,
  ) async {
    final livePlaylist = resolvePlaylist(playlist);
    _playlistModes[_modeKey(livePlaylist)] = mode;
    shuffleEnabled = mode == PlaylistPlayMode.random;

    final isPlayingThisPlaylist =
        activePlaylist != null &&
        samePlaylist(activePlaylist!, livePlaylist) &&
        nowPlaying != null &&
        livePlaylist.songs.any((item) => item.path == nowPlaying!.path);

    if (livePlaylist.songs.isEmpty) {
      await save();
      notifyListeners();
      return;
    }

    if (isPlayingThisPlaylist) {
      activePlaylist = livePlaylist;
      queue
        ..clear()
        ..addAll(livePlaylist.songs);
      if (shuffleEnabled) {
        _rebuildShuffledOrder(currentSong: nowPlaying);
      } else {
        _shuffledOrder.clear();
      }
      await save();
      notifyListeners();
      return;
    }

    await playPlaylist(livePlaylist, mode: mode);
  }

  Future<void> playPlaylist(Playlist playlist, {PlaylistPlayMode? mode}) async {
    final livePlaylist = resolvePlaylist(playlist);
    final selectedMode = mode ?? modeForPlaylist(livePlaylist);
    _playlistModes[_modeKey(livePlaylist)] = selectedMode;
    shuffleEnabled = selectedMode == PlaylistPlayMode.random;

    if (livePlaylist.songs.isEmpty) {
      await save();
      notifyListeners();
      return;
    }

    activePlaylist = livePlaylist;
    queue
      ..clear()
      ..addAll(livePlaylist.songs);

    final Song initialSong;
    if (shuffleEnabled) {
      _rebuildShuffledOrder();
      initialSong = _shuffledOrder.first;
    } else {
      _shuffledOrder.clear();
      initialSong = livePlaylist.songs.first;
    }

    markPlaylistRecentlyPlayed(livePlaylist);
    await play(initialSong);
  }

  Future<void> playSongFromPlaylist(Playlist playlist, Song song) async {
    final livePlaylist = resolvePlaylist(playlist);
    final selectedMode = modeForPlaylist(livePlaylist);
    shuffleEnabled = selectedMode == PlaylistPlayMode.random;
    activePlaylist = livePlaylist;
    queue
      ..clear()
      ..addAll(livePlaylist.songs);

    if (shuffleEnabled) {
      _rebuildShuffledOrder(currentSong: song);
    } else {
      _shuffledOrder.clear();
    }

    markPlaylistRecentlyPlayed(livePlaylist);
    await play(song);
  }

  void createPlaylist(String name) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        trimmedName.toLowerCase() == likedPlaylistName.toLowerCase()) {
      return;
    }
    if (playlists.any(
      (playlist) => playlist.name.toLowerCase() == trimmedName.toLowerCase(),
    )) {
      return;
    }
    playlists.add(
      Playlist(
        name: trimmedName,
        songs: [],
        ownerId: cloudStore?.currentUserId,
      ),
    );
    save();
    notifyListeners();
  }

  bool canEditPlaylist(Playlist playlist) {
    if (playlist.name == likedPlaylistName) return true;
    if (playlist.isSaved) return false;
    final userId = cloudStore?.currentUserId;
    return userId == null
        ? playlist.ownerId == null
        : playlist.ownerId == userId;
  }

  bool isUploadedByCurrentUser(Song song) {
    final userId = cloudStore?.currentUserId;
    return userId != null && song.ownerId == userId;
  }

  bool canEditSong(Song song) {
    return !song.isCloud || isAdmin || isUploadedByCurrentUser(song);
  }

  void addPlaylistToLibrary(Playlist playlist) {
    if (playlist.id == null ||
        playlists.any((item) => item.id == playlist.id)) {
      return;
    }
    final saved = Playlist(
      id: playlist.id,
      ownerId: playlist.ownerId,
      name: playlist.name,
      isSaved: true,
      songs: List<Song>.of(playlist.songs),
    );
    playlists.add(saved);
    save();
    notifyListeners();
  }

  void removePlaylistFromLibrary(Playlist playlist) {
    if (!playlist.isSaved) return;
    playlists.removeWhere((item) => item.id == playlist.id);
    recentlyPlayedPlaylists.removeWhere((item) => item.id == playlist.id);
    save();
    notifyListeners();
  }

  void _replaceAvailablePlaylist(Playlist playlist) {
    final index = availablePlaylists.indexWhere(
      (item) =>
          item.id == playlist.id ||
          (item.ownerId == playlist.ownerId && item.name == playlist.name),
    );
    if (index == -1) {
      availablePlaylists.add(playlist);
    } else {
      availablePlaylists[index] = playlist;
    }
  }

  void markPlaylistRecentlyPlayed(Playlist playlist) {
    recentlyPlayedPlaylists.removeWhere((item) => samePlaylist(item, playlist));
    recentlyPlayedPlaylists.insert(0, playlist);
    if (recentlyPlayedPlaylists.length > 10) {
      recentlyPlayedPlaylists.removeLast();
    }
    save();
    notifyListeners();
  }

  void addToPlaylist(Playlist playlist, Song song) {
    if (canEditPlaylist(playlist) &&
        !playlist.songs.any((item) => item.path == song.path)) {
      playlist.songs.add(song);
      if (activePlaylist != null && samePlaylist(activePlaylist!, playlist)) {
        if (!queue.any((item) => item.path == song.path)) {
          queue.add(song);
        }
        if (shuffleEnabled &&
            !_shuffledOrder.any((item) => item.path == song.path)) {
          _shuffledOrder.add(song);
        }
      }
      save();
      notifyListeners();
    }
  }

  void removeFromPlaylist(Playlist playlist, Song song) {
    if (!canEditPlaylist(playlist) ||
        playlist.name == likedPlaylistName ||
        !playlist.songs.any((item) => item.path == song.path)) {
      return;
    }
    playlist.songs.removeWhere((item) => item.path == song.path);
    if (activePlaylist != null && samePlaylist(activePlaylist!, playlist)) {
      queue.removeWhere((item) => item.path == song.path);
      _shuffledOrder.removeWhere((item) => item.path == song.path);
    }
    save();
    notifyListeners();
  }

  void reorderSong(Playlist playlist, int oldIndex, int newIndex) {
    if (!canEditPlaylist(playlist) ||
        oldIndex < 0 ||
        oldIndex >= playlist.songs.length ||
        newIndex < 0 ||
        newIndex >= playlist.songs.length ||
        oldIndex == newIndex) {
      return;
    }
    var syncQueue = !shuffleEnabled && queue.length == playlist.songs.length;
    for (var i = 0; syncQueue && i < queue.length; i++) {
      if (queue[i].path != playlist.songs[i].path) {
        syncQueue = false;
      }
    }
    final song = playlist.songs.removeAt(oldIndex);
    playlist.songs.insert(newIndex, song);
    if (syncQueue) {
      queue
        ..clear()
        ..addAll(playlist.songs);
    }
    save();
    notifyListeners();
  }

  Playlist get likedPlaylist {
    return playlists.firstWhere(
      (playlist) => playlist.name == likedPlaylistName,
      orElse: () {
        final playlist = Playlist(name: likedPlaylistName, songs: []);
        playlists.insert(0, playlist);
        return playlist;
      },
    );
  }

  bool isLiked(Song song) {
    return likedPlaylist.songs.any((item) => item.path == song.path);
  }

  void toggleLiked(Song song) {
    final playlist = likedPlaylist;
    if (playlist.songs.any((item) => item.path == song.path)) {
      playlist.songs.removeWhere((item) => item.path == song.path);
    } else {
      playlist.songs.add(song);
    }
    audioHandler?.updateLiked(isLiked(song));
    save();
    notifyListeners();
  }

  Future<void> updateSong(
    Song original,
    String title,
    String artist, {
    String? coverArtPath,
  }) async {
    var updated = Song(
      title: title.trim().isEmpty ? original.title : title.trim(),
      artist: artist.trim().isEmpty ? 'Unknown artist' : artist.trim(),
      path: original.path,
      coverArtPath: coverArtPath,
      coverArtStoragePath: original.coverArtStoragePath,
      ownerId: original.ownerId,
      isCloud: original.isCloud,
    );

    if (updated.isCloud) {
      final store = cloudStore;
      if (store == null) {
        throw StateError('Cloud music is unavailable. Sign in and try again.');
      }
      updated = await store.updateSong(
        updated,
        newCoverArtFilePath: coverArtPath != original.coverArtPath
            ? coverArtPath
            : null,
        clearCoverArt:
            coverArtPath == null && original.coverArtStoragePath != null,
      );
    }

    for (var i = 0; i < songs.length; i++) {
      if (songs[i].path == original.path) {
        songs[i] = updated;
      }
    }
    for (var i = 0; i < recentlyPlayed.length; i++) {
      if (recentlyPlayed[i].path == original.path) {
        recentlyPlayed[i] = updated;
      }
    }
    for (var i = 0; i < queue.length; i++) {
      if (queue[i].path == original.path) {
        queue[i] = updated;
      }
    }
    for (var i = 0; i < _shuffledOrder.length; i++) {
      if (_shuffledOrder[i].path == original.path) {
        _shuffledOrder[i] = updated;
      }
    }
    for (final playlist in playlists) {
      for (var i = 0; i < playlist.songs.length; i++) {
        if (playlist.songs[i].path == original.path) {
          playlist.songs[i] = updated;
        }
      }
    }
    if (nowPlaying?.path == original.path) {
      nowPlaying = updated;
      await audioHandler?.setSong(
        path: updated.path,
        title: updated.title,
        artist: updated.artist,
        coverArtPath: updated.coverArtPath,
        isLiked: isLiked(updated),
        resetPosition: false,
      );
    }

    await save();
    notifyListeners();
  }

  Future<void> deleteSong(Song song) async {
    if (song.isCloud && !isAdmin) {
      throw StateError('Only an admin can delete cloud songs.');
    }
    if (kIsWeb && !song.isCloud) {
      throw UnsupportedError(
        'Deleting imported files is not supported in the web build.',
      );
    }

    if (song.isCloud) {
      final store = cloudStore;
      if (store == null) {
        throw StateError('Cloud music is unavailable. Sign in and try again.');
      }
      await store.deleteSong(song);
    }

    if (nowPlaying?.path == song.path) {
      if (audioHandler == null) {
        await player.stop();
      } else {
        await audioHandler!.stop();
      }
      nowPlaying = null;
      isPlaying = false;
    }

    if (!song.isCloud) {
      final file = File(song.path);
      if (await file.exists()) {
        await file.delete();
      }
    }

    songs.removeWhere((item) => item.path == song.path);
    recentlyPlayed.removeWhere((item) => item.path == song.path);
    queue.removeWhere((item) => item.path == song.path);
    _shuffledOrder.removeWhere((item) => item.path == song.path);
    for (final playlist in playlists) {
      playlist.songs.removeWhere((item) => item.path == song.path);
    }

    await save();
    notifyListeners();
  }

  Future<void> togglePlayback() async {
    if (isPlaying) {
      await player.pause();
    } else {
      final song = nowPlaying;
      if (song == null) return;
      if (_playerState == PlayerState.completed ||
          _playerState == PlayerState.stopped) {
        await play(song);
      } else {
        await player.resume();
      }
    }
  }

  Future<void> seek(Duration position) async {
    if (kIsWeb || nowPlaying == null) return;
    await player.seek(position);
  }

  Future<Duration?> getDuration() async {
    if (kIsWeb) return null;
    return player.getDuration();
  }

  Future<Duration?> getPosition() async {
    if (kIsWeb) return null;
    return player.getCurrentPosition();
  }

  void toggleShuffle() {
    shuffleEnabled = !shuffleEnabled;
    final active = activePlaylist;
    if (active != null) {
      _playlistModes[_modeKey(active)] = shuffleEnabled
          ? PlaylistPlayMode.random
          : PlaylistPlayMode.queue;
      save();
    }
    if (shuffleEnabled) {
      _rebuildShuffledOrder(currentSong: nowPlaying);
    } else {
      _shuffledOrder.clear();
    }
    notifyListeners();
  }

  Future<void> toggleRepeat() async {
    repeatEnabled = !repeatEnabled;
    await player.setReleaseMode(
      repeatEnabled ? ReleaseMode.loop : ReleaseMode.release,
    );
    notifyListeners();
  }

  Future<void> handleTrackCompleted() async {
    if (repeatEnabled || nowPlaying == null || queue.isEmpty) return;
    await next();
  }

  void _rebuildShuffledOrder({Song? currentSong}) {
    _shuffledOrder
      ..clear()
      ..addAll(queue);
    if (_shuffledOrder.isEmpty) return;

    _shuffledOrder.shuffle(_random);
    if (currentSong != null) {
      final currentIndex = _shuffledOrder.indexWhere(
        (item) => item.path == currentSong.path,
      );
      if (currentIndex > 0) {
        final current = _shuffledOrder.removeAt(currentIndex);
        _shuffledOrder.insert(0, current);
      }
    }
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    if (shuffleEnabled) {
      final hasSameSongs =
          _shuffledOrder.length == queue.length &&
          queue.every(
            (song) => _shuffledOrder.any((item) => item.path == song.path),
          );
      if (!hasSameSongs) {
        _rebuildShuffledOrder(currentSong: nowPlaying);
      }
      final currentIndex = _shuffledOrder.indexWhere(
        (song) => song.path == nowPlaying?.path,
      );
      if (currentIndex >= 0 && currentIndex + 1 < _shuffledOrder.length) {
        await play(_shuffledOrder[currentIndex + 1]);
        return;
      }
      _shuffledOrder.shuffle(_random);
      if (_shuffledOrder.length > 1 &&
          _shuffledOrder.first.path == nowPlaying?.path) {
        final swapIndex = 1 + _random.nextInt(_shuffledOrder.length - 1);
        final first = _shuffledOrder.first;
        _shuffledOrder[0] = _shuffledOrder[swapIndex];
        _shuffledOrder[swapIndex] = first;
      }
      await play(_shuffledOrder.first);
      return;
    }

    final index = queue.indexWhere((song) => song.path == nowPlaying?.path);
    final nextIndex = index >= 0 ? (index + 1) % queue.length : 0;
    await play(queue[nextIndex]);
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    if (shuffleEnabled && _shuffledOrder.isNotEmpty) {
      final index = _shuffledOrder.indexWhere(
        (song) => song.path == nowPlaying?.path,
      );
      final previousIndex = index <= 0 ? _shuffledOrder.length - 1 : index - 1;
      await play(_shuffledOrder[previousIndex]);
      return;
    }
    final index = queue.indexWhere((song) => song.path == nowPlaying?.path);
    final previousIndex = index <= 0 ? queue.length - 1 : index - 1;
    await play(queue[previousIndex]);
  }

  Future<void> disposePlayer() async {
    await _stateSubscription?.cancel();
    await _completeSubscription?.cancel();
    if (audioHandler != null) return;
    await player.dispose();
  }

  void _clearPlaybackState() {
    nowPlaying = null;
    activePlaylist = null;
    isPlaying = false;
    notifyListeners();
  }
}
