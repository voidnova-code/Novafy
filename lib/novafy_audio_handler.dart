import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class NovafyAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  NovafyAudioHandler() {
    _stateSubscription = player.onPlayerStateChanged.listen((state) {
      _isPlaying = state == PlayerState.playing;
      _publishPlaybackState();
    });
    _durationSubscription = player.onDurationChanged.listen((duration) {
      final item = mediaItem.value;
      if (item != null) {
        mediaItem.add(item.copyWith(duration: duration));
      }
      _publishPlaybackState();
    });
    _positionSubscription = player.onPositionChanged.listen((position) {
      _position = position;
    });
  }

  final AudioPlayer player = AudioPlayer();
  late final StreamSubscription<PlayerState> _stateSubscription;
  late final StreamSubscription<Duration> _durationSubscription;
  late final StreamSubscription<Duration> _positionSubscription;
  bool _hasMedia = false;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _isLiked = false;

  Future<void> Function()? onSkipNext;
  Future<void> Function()? onSkipPrevious;
  Future<void> Function()? onPlayRequested;
  Future<void> Function()? onToggleLiked;
  VoidCallback? onPlaybackStopped;

  Future<void> setSong({
    required String path,
    required String title,
    required String artist,
    required String? coverArtPath,
    required bool isLiked,
    bool resetPosition = true,
  }) async {
    final previousItem = mediaItem.value;
    _hasMedia = true;
    if (resetPosition) _position = Duration.zero;
    _isLiked = isLiked;
    final parsedArtUri = coverArtPath == null ? null : Uri.tryParse(coverArtPath);
    final isRemoteArt =
        parsedArtUri != null &&
        (parsedArtUri.scheme == 'https' || parsedArtUri.scheme == 'http');
    final artUri = isRemoteArt
        ? parsedArtUri
        : coverArtPath != null && await File(coverArtPath).exists()
        ? Uri.file(coverArtPath)
        : null;
    mediaItem.add(
      MediaItem(
        id: path,
        album: 'Novafy',
        title: title,
        artist: artist,
        artUri: artUri,
        duration: previousItem?.id == path ? previousItem?.duration : null,
      ),
    );
    _publishPlaybackState();
  }

  void updateLiked(bool isLiked) {
    _isLiked = isLiked;
    _publishPlaybackState();
  }

  @override
  Future<void> play() async {
    if (!_hasMedia) return;
    final callback = onPlayRequested;
    if (callback == null) {
      await player.resume();
    } else {
      await callback();
    }
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    await player.seek(position);
    _publishPlaybackState();
  }

  @override
  Future<void> skipToNext() async {
    await onSkipNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    await onSkipPrevious?.call();
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'toggleLiked') {
      await onToggleLiked?.call();
    }
  }

  @override
  Future<void> stop() async {
    await player.stop();
    _hasMedia = false;
    _isPlaying = false;
    _position = Duration.zero;
    mediaItem.add(null);
    _publishPlaybackState();
    onPlaybackStopped?.call();
    await super.stop();
  }

  Future<void> dispose() async {
    await _stateSubscription.cancel();
    await _durationSubscription.cancel();
    await _positionSubscription.cancel();
  }

  void _publishPlaybackState() {
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.custom(
            androidIcon: _isLiked
                ? 'drawable/ic_action_liked'
                : 'drawable/ic_action_like',
            label: _isLiked ? 'Remove from Liked' : 'Add to Liked',
            name: 'toggleLiked',
          ),
          MediaControl.skipToPrevious,
          _isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [1, 2, 3],
        processingState: !_hasMedia
            ? AudioProcessingState.idle
            : AudioProcessingState.ready,
        playing: _isPlaying,
        updatePosition: _position,
        bufferedPosition: _position,
        speed: 1.0,
        queueIndex: 0,
      ),
    );
  }
}
