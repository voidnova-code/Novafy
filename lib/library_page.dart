import 'package:material_ui/material_ui.dart';

import 'music_library.dart';
import 'playlist_detail_page.dart';
import 'playlist_browser_page.dart';
import 'song_artwork.dart';
import 'song_edit_dialog.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.library});

  final MusicLibrary library;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: library,
      builder: (context, _) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Your Library',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Find playlists',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) =>
                                PlaylistBrowserPage(library: library),
                          ),
                        ),
                        icon: const Icon(
                          Icons.explore_outlined,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Create playlist',
                        onPressed: () => _createPlaylist(context),
                        icon: const Icon(Icons.add, color: Colors.white),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                'Playlists',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                ...library.playlists.map(
                  (playlist) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient:
                            playlist.name == MusicLibrary.likedPlaylistName
                            ? const LinearGradient(
                                colors: [Color(0xFF6026D9), Color(0xFFA78BFA)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        color: playlist.name == MusicLibrary.likedPlaylistName
                            ? null
                            : const Color(0xFF282828),
                      ),
                      child: playlist.name == MusicLibrary.likedPlaylistName
                          ? const Icon(
                              Icons.favorite,
                              color: Colors.white,
                              size: 28,
                            )
                          : const Icon(
                              Icons.queue_music,
                              color: Color(0xFF1ED760),
                            ),
                    ),
                    title: Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${playlist.isSaved ? 'Added playlist' : 'Playlist'} • '
                      '${playlist.songs.length} '
                      '${playlist.songs.length == 1 ? 'song' : 'songs'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFB3B3B3)),
                    ),
                    trailing: playlist.isSaved
                        ? IconButton(
                            tooltip: 'Remove from Your Library',
                            onPressed: () =>
                                library.removePlaylistFromLibrary(playlist),
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: Color(0xFFB3B3B3),
                            ),
                          )
                        : null,
                    onTap: () {
                      library.markPlaylistRecentlyPlayed(playlist);
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (context) => PlaylistDetailPage(
                            library: library,
                            playlist: playlist,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                ...library.songs
                    .where(library.isUploadedByCurrentUser)
                    .map(
                      (song) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: SongArtwork(
                          path: song.coverArtPath,
                          width: 52,
                          height: 52,
                          borderRadius: BorderRadius.circular(4),
                          placeholder: Container(
                            color: const Color(0xFF282828),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.music_note,
                              color: Color(0xFF1ED760),
                            ),
                          ),
                        ),
                        title: Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Song • ${song.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFFB3B3B3)),
                        ),
                        onTap: () => library.play(song),
                        trailing: PopupMenuButton<String>(
                          icon: const Icon(
                            Icons.more_vert,
                            color: Color(0xFFB3B3B3),
                          ),
                          color: const Color(0xFF282828),
                          onSelected: (value) {
                            if (value == 'like') {
                              library.toggleLiked(song);
                              _showMessage(
                                context,
                                library.isLiked(song)
                                    ? 'Added to Liked'
                                    : 'Removed from Liked',
                              );
                            } else if (value == 'add') {
                              _addToPlaylist(context, song);
                            } else if (value == 'delete') {
                              _deleteSong(context, song);
                            } else if (value == 'edit') {
                              SongEditDialog.show(context, library, song);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'like',
                              child: Row(
                                children: [
                                  Icon(
                                    library.isLiked(song)
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: const Color(0xFF1ED760),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    library.isLiked(song)
                                        ? 'Remove from Liked'
                                        : 'Add to Liked',
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'add',
                              child: Row(
                                children: [
                                  Icon(Icons.playlist_add, color: Colors.white),
                                  SizedBox(width: 8),
                                  Text(
                                    'Add to playlist',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                            if (library.canEditSong(song))
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Edit',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            if (library.isAdmin)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delete_outline,
                                      color: Color(0xFFFF6B6B),
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Delete',
                                      style: TextStyle(
                                        color: Color(0xFFFF6B6B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                const Padding(
                  padding: EdgeInsets.only(top: 24, bottom: 8),
                  child: Text(
                    'Songs you uploaded',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!library.songs.any(library.isUploadedByCurrentUser))
                  const Padding(
                    padding: EdgeInsets.only(top: 100),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.library_music_outlined,
                            color: Color(0xFF535353),
                            size: 64,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Your library is empty',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Your uploaded songs will appear here',
                            style: TextStyle(color: Color(0xFFB3B3B3)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createPlaylist(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text(
          'Create playlist',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Playlist name',
            hintStyle: TextStyle(color: Color(0xFFB3B3B3)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name != null) library.createPlaylist(name);
  }

  void _showMessage(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF282828),
      ),
    );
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

  Future<void> _addToPlaylist(BuildContext context, Song song) async {
    final selectablePlaylists = library.playlists
        .where(library.canEditPlaylist)
        .where((playlist) => playlist.name != MusicLibrary.likedPlaylistName)
        .toList();

    if (selectablePlaylists.isEmpty) {
      _showMessage(context, 'Create a playlist in Your Library first');
      return;
    }

    final playlist = await showDialog<Playlist>(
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
    if (playlist != null) library.addToPlaylist(playlist, song);
  }
}
