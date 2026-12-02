import 'package:material_ui/material_ui.dart';

import 'music_library.dart';
import 'playlist_detail_page.dart';

class PlaylistBrowserPage extends StatelessWidget {
  const PlaylistBrowserPage({super.key, required this.library});

  final MusicLibrary library;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('Find playlists'),
        backgroundColor: const Color(0xFF121212),
      ),
      body: AnimatedBuilder(
        animation: library,
        builder: (context, _) {
          final playlists = library.availablePlaylists
              .where(
                (playlist) =>
                    playlist.ownerId != library.cloudStore?.currentUserId,
              )
              .toList();

          if (playlists.isEmpty) {
            return const Center(
              child: Text(
                'No community playlists yet',
                style: TextStyle(color: Color(0xFFB3B3B3)),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              final isAdded = library.playlists.any(
                (item) => item.id == playlist.id,
              );
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF282828),
                  child: Icon(Icons.queue_music, color: Color(0xFF1ED760)),
                ),
                title: Text(
                  playlist.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${playlist.songs.length} songs',
                  style: const TextStyle(color: Color(0xFFB3B3B3)),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (context) => PlaylistDetailPage(
                      library: library,
                      playlist: playlist,
                    ),
                  ),
                ),
                trailing: FilledButton(
                  onPressed: isAdded
                      ? null
                      : () => library.addPlaylistToLibrary(playlist),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1ED760),
                    foregroundColor: Colors.black,
                  ),
                  child: Text(isAdded ? 'Added' : 'Add'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
