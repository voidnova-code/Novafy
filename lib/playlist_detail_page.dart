import 'package:material_ui/material_ui.dart';

import 'music_library.dart';
import 'now_playing_bar.dart';
import 'song_artwork.dart';
import 'song_edit_dialog.dart';

class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage({
    super.key,
    required this.library,
    required this.playlist,
  });

  final MusicLibrary library;
  final Playlist playlist;

  Future<void> _addToPlaylist(BuildContext context, Song song) async {
    final selectablePlaylists = library.playlists
        .where(library.canEditPlaylist)
        .where((item) => item.name != MusicLibrary.likedPlaylistName)
        .toList();

    if (selectablePlaylists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a playlist in Your Library first'),
          backgroundColor: Color(0xFF282828),
        ),
      );
      return;
    }

    final selected = await showDialog<Playlist>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text(
          'Add to playlist',
          style: TextStyle(color: Colors.white),
        ),
        children: selectablePlaylists
            .map(
              (item) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, item),
                child: Text(
                  item.name,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (selected != null) {
      library.addToPlaylist(selected, song);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added to ${selected.name}'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      }
    }
  }

  Future<void> _deleteSong(BuildContext context, Song song) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text(
          'Delete song?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          '"${song.title}" will be deleted from the shared catalog for all users.',
          style: const TextStyle(color: Color(0xFFB3B3B3)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF6B6B),
              foregroundColor: Colors.black,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await library.deleteSong(song);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${song.title}" deleted'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not delete "${song.title}": $error'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      }
    }
  }

  Widget _songTile(
    BuildContext context,
    Playlist livePlaylist,
    Song song,
    bool isCurrent,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SongArtwork(
        path: song.coverArtPath,
        width: 52,
        height: 52,
        borderRadius: BorderRadius.circular(4),
        placeholder: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: const Color(0xFF282828),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(
            isCurrent && library.isPlaying
                ? Icons.graphic_eq
                : Icons.music_note,
            color: isCurrent ? const Color(0xFF1ED760) : Colors.white,
          ),
        ),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isCurrent ? const Color(0xFF1ED760) : Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFFB3B3B3)),
      ),
      trailing: PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, color: Color(0xFFB3B3B3)),
        color: const Color(0xFF282828),
        onSelected: (value) {
          if (value == 'like') {
            library.toggleLiked(song);
          } else if (value == 'add') {
            _addToPlaylist(context, song);
          } else if (value == 'remove') {
            library.removeFromPlaylist(livePlaylist, song);
          } else if (value == 'edit') {
            SongEditDialog.show(context, library, song);
          } else if (value == 'delete') {
            _deleteSong(context, song);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'like',
            child: Text(
              library.isLiked(song) ? 'Remove from Liked' : 'Add to Liked',
              style: const TextStyle(color: Colors.white),
            ),
          ),
          const PopupMenuItem(
            value: 'add',
            child: Text(
              'Add to playlist',
              style: TextStyle(color: Colors.white),
            ),
          ),
          if (library.canEditPlaylist(livePlaylist) &&
              livePlaylist.name != MusicLibrary.likedPlaylistName)
            const PopupMenuItem(
              value: 'remove',
              child: Text(
                'Remove from this playlist',
                style: TextStyle(color: Colors.white),
              ),
            ),
          if (library.canEditSong(song))
            const PopupMenuItem(
              value: 'edit',
              child: Text('Edit song', style: TextStyle(color: Colors.white)),
            ),
          if (library.isAdmin)
            const PopupMenuItem(
              value: 'delete',
              child: Text(
                'Delete from cloud',
                style: TextStyle(color: Color(0xFFFF6B6B)),
              ),
            ),
        ],
      ),
      onTap: () => library.playSongFromPlaylist(livePlaylist, song),
    );
  }

  Future<void> _playAll() async {
    final livePlaylist = library.resolvePlaylist(playlist);
    if (livePlaylist.songs.isEmpty) return;

    final isPlayingThisPlaylist =
        (library.activePlaylist == null ||
            library.samePlaylist(library.activePlaylist!, livePlaylist)) &&
        livePlaylist.songs.any((song) => song.path == library.nowPlaying?.path);
    if (isPlayingThisPlaylist) {
      await library.togglePlayback();
      return;
    }

    await library.playPlaylist(livePlaylist);
  }

  @override
  Widget build(BuildContext context) {
    final isLiked = playlist.name == MusicLibrary.likedPlaylistName;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: library,
                builder: (context, _) {
                  final livePlaylist = library.resolvePlaylist(playlist);
                  final currentMode = library.modeForPlaylist(livePlaylist);
                  final canEdit = library.canEditPlaylist(livePlaylist);
                  final isCurrentPlaylist =
                      library.activePlaylist == null ||
                      library.samePlaylist(
                        library.activePlaylist!,
                        livePlaylist,
                      );

                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Back',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(
                                  Icons.arrow_back,
                                  color: Colors.white,
                                  size: 28,
                                ),
                              ),
                              const Spacer(),
                              if (isLiked)
                                const Icon(
                                  Icons.favorite,
                                  color: Color(0xFF1ED760),
                                ),
                              if (!isLiked &&
                                  !livePlaylist.isSaved &&
                                  livePlaylist.id != null &&
                                  livePlaylist.ownerId !=
                                      library.cloudStore?.currentUserId)
                                IconButton(
                                  tooltip: 'Add playlist to your library',
                                  onPressed: () => library.addPlaylistToLibrary(
                                    livePlaylist,
                                  ),
                                  icon: const Icon(
                                    Icons.library_add_outlined,
                                    color: Colors.white,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isLiked ? 'Liked Songs' : livePlaylist.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${livePlaylist.songs.length} ${livePlaylist.songs.length == 1 ? 'song' : 'songs'}',
                                style: const TextStyle(
                                  color: Color(0xFFB3B3B3),
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                          child: Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.download_outlined,
                                      color: Color(0xFFB3B3B3),
                                      size: 28,
                                    ),
                                    _PlaylistModeOption(
                                      icon: Icons.shuffle,
                                      label: 'Random',
                                      selected:
                                          currentMode ==
                                          PlaylistPlayMode.random,
                                      onTap: () => library.selectPlaylistMode(
                                        livePlaylist,
                                        PlaylistPlayMode.random,
                                      ),
                                    ),
                                    _PlaylistModeOption(
                                      icon: Icons.queue_music,
                                      label: 'Queue',
                                      selected:
                                          currentMode == PlaylistPlayMode.queue,
                                      onTap: () => library.selectPlaylistMode(
                                        livePlaylist,
                                        PlaylistPlayMode.queue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: livePlaylist.songs.isEmpty
                                    ? null
                                    : _playAll,
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF1ED760),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    library.isPlaying &&
                                            isCurrentPlaylist &&
                                            livePlaylist.songs.any(
                                              (song) =>
                                                  song.path ==
                                                  library.nowPlaying?.path,
                                            )
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                    color: Colors.black,
                                    size: 38,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (livePlaylist.songs.isEmpty)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Text(
                              'No songs in this playlist',
                              style: TextStyle(color: Color(0xFFB3B3B3)),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                          sliver: SliverReorderableList(
                            itemCount: livePlaylist.songs.length,
                            onReorderItem: (oldIndex, newIndex) {
                              library.reorderSong(
                                livePlaylist,
                                oldIndex,
                                newIndex,
                              );
                            },
                            proxyDecorator: (child, index, animation) {
                              return Material(
                                elevation: 8,
                                color: const Color(0xFF282828),
                                borderRadius: BorderRadius.circular(8),
                                child: child,
                              );
                            },
                            itemBuilder: (context, index) {
                              final song = livePlaylist.songs[index];
                              final isCurrent =
                                  library.nowPlaying?.path == song.path;
                              final tile = _songTile(
                                context,
                                livePlaylist,
                                song,
                                isCurrent,
                              );
                              return canEdit
                                  ? ReorderableDelayedDragStartListener(
                                      key: ValueKey(song.path),
                                      index: index,
                                      child: tile,
                                    )
                                  : KeyedSubtree(
                                      key: ValueKey(song.path),
                                      child: tile,
                                    );
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            NowPlayingBar(library: library),
          ],
        ),
      ),
    );
  }
}

class _PlaylistModeOption extends StatelessWidget {
  const _PlaylistModeOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF1ED760) : const Color(0xFF282828),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? const Color(0xFF1ED760)
                  : const Color(0xFF3E3E3E),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.black : Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.black : Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
