import 'package:material_ui/material_ui.dart';

import 'music_library.dart';
import 'pulse_ring_logo.dart';
import 'song_artwork.dart';
import 'song_detail_page.dart';

class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, required this.library});

  final MusicLibrary library;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: library,
      builder: (context, _) {
        final song = library.nowPlaying;
        if (song == null) return const SizedBox.shrink();

        final hasCover = song.coverArtPath != null;

        return InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => SongDetailPage(library: library),
                fullscreenDialog: true,
              ),
            );
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 64,
            margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF282828),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF333333)),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                SizedBox(
                  width: 44,
                  height: 44,
                  child: hasCover
                      ? SongArtwork(
                          path: song.coverArtPath,
                          width: 44,
                          height: 44,
                          borderRadius: BorderRadius.circular(22),
                          placeholder: const PulseRingLogo(size: 44),
                        )
                      : const PulseRingLogo(size: 44),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFB3B3B3),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Shuffle',
                  onPressed: library.toggleShuffle,
                  icon: Icon(
                    Icons.shuffle,
                    color: library.shuffleEnabled
                        ? const Color(0xFF1ED760)
                        : const Color(0xFFB3B3B3),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous',
                  onPressed: library.previous,
                  icon: const Icon(Icons.skip_previous, color: Colors.white),
                ),
                IconButton(
                  tooltip: library.isPlaying ? 'Pause' : 'Play',
                  onPressed: library.togglePlayback,
                  icon: Icon(
                    library.isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
                IconButton(
                  tooltip: 'Next',
                  onPressed: library.next,
                  icon: const Icon(Icons.skip_next, color: Colors.white),
                ),
                IconButton(
                  tooltip: 'Repeat',
                  onPressed: library.toggleRepeat,
                  icon: Icon(
                    Icons.repeat,
                    color: library.repeatEnabled
                        ? const Color(0xFF1ED760)
                        : const Color(0xFFB3B3B3),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        );
      },
    );
  }
}
