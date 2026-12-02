import 'package:material_ui/material_ui.dart';

import 'music_library.dart';
import 'song_artwork.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.library});

  final MusicLibrary library;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';

  Future<void> _addToPlaylist(BuildContext context, Song song) async {
    final playlists = widget.library.playlists
        .where(widget.library.canEditPlaylist)
        .where((playlist) => playlist.name != MusicLibrary.likedPlaylistName)
        .toList();
    if (playlists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create a playlist in Your Library first'),
        ),
      );
      return;
    }

    final selected = await showDialog<Playlist>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add to playlist'),
        children: [
          for (final playlist in playlists)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, playlist),
              child: Text(playlist.name),
            ),
        ],
      ),
    );
    if (selected != null) widget.library.addToPlaylist(selected, song);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        final songs = widget.library.songs.where((song) {
          final text = '${song.title} ${song.artist}'.toLowerCase();
          return text.contains(_query.toLowerCase());
        }).toList();

        return CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
                child: Text(
                  'Search',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  style: const TextStyle(color: Colors.black),
                  decoration: InputDecoration(
                    hintText: 'What do you want to listen to?',
                    hintStyle: const TextStyle(color: Color(0xFF535353)),
                    prefixIcon: const Icon(Icons.search, color: Colors.black),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            if (_query.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    'Search songs in the community library',
                    style: TextStyle(color: Color(0xFFB3B3B3)),
                  ),
                ),
              )
            else if (songs.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    'No matching songs',
                    style: TextStyle(color: Color(0xFFB3B3B3)),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                sliver: SliverList.builder(
                  itemCount: songs.length,
                  itemBuilder: (context, index) {
                    final song = songs[index];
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
                          child: const Icon(
                            Icons.music_note,
                            color: Color(0xFF1ED760),
                          ),
                        ),
                      ),
                      title: Text(
                        song.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        song.artist,
                        style: const TextStyle(color: Color(0xFFB3B3B3)),
                      ),
                      trailing: PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.more_vert,
                          color: Color(0xFFB3B3B3),
                        ),
                        onSelected: (action) {
                          if (action == 'like') {
                            widget.library.toggleLiked(song);
                          } else {
                            _addToPlaylist(context, song);
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'like',
                            child: Text(
                              widget.library.isLiked(song)
                                  ? 'Remove from Liked'
                                  : 'Add to Liked',
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'playlist',
                            child: Text('Add to playlist'),
                          ),
                        ],
                      ),
                      onTap: () => widget.library.play(song),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
