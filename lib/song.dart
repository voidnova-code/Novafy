import 'package:flutter/foundation.dart';

@immutable
class Song {
  const Song({
    required this.title,
    required this.artist,
    required this.path,
    this.coverArtPath,
    this.coverArtStoragePath,
    this.ownerId,
    this.isCloud = false,
  });

  final String title;
  final String artist;
  final String path;
  final String? coverArtPath;
  final String? coverArtStoragePath;
  final String? ownerId;
  final bool isCloud;
}
