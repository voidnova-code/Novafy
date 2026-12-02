import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'edit_profile_page.dart';
import 'music_library.dart';
import 'playlist_detail_page.dart';
import 'song_artwork.dart';
import 'user_profile.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.library,
    this.profileStore,
    this.onSignOut,
    this.onProfileChanged,
    this.isAdmin = false,
    this.onOpenAdmin,
    this.onOpenLibrary,
  });

  final MusicLibrary library;
  final UserProfileStore? profileStore;
  final Future<void> Function()? onSignOut;
  final Future<void> Function({
    required String name,
    required String nickname,
    String? password,
  })?
  onProfileChanged;
  final bool isAdmin;
  final VoidCallback? onOpenAdmin;

  // Lets the "Made for you" card jump to the Library tab. Previously it had
  // a hardcoded onTap: () {} -- it rippled like a real button but did
  // nothing, which just reads as broken once tapped. Wire this up from
  // wherever the tab/navigation shell lives; until then the card simply
  // isn't tappable instead of faking interactivity.
  final VoidCallback? onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final listenable = profileStore == null
        ? library
        : Listenable.merge([library, profileStore!]);

    return AnimatedBuilder(
      animation: listenable,
      builder: (context, _) {
        final profile = profileStore?.profile;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: _ProfileHeaderChip(
                            profile: profile,
                            // profileStore is only non-null when the caller
                            // actually gave us a persisted store to edit.
                            // Previously a missing store fell back to
                            // `UserProfileStore()` created fresh on every
                            // tap -- any edits made there had nowhere to be
                            // saved and were silently lost. Disabling the
                            // tap is the honest behavior until a real store
                            // is wired in.
                            onTap: profileStore == null
                                ? null
                                : () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (context) => EditProfilePage(
                                          profileStore: profileStore!,
                                          onSignOut: onSignOut,
                                          onProfileChanged: onProfileChanged,
                                        ),
                                      ),
                                    );
                                  },
                          ),
                        ),
                        if (isAdmin)
                          IconButton(
                            tooltip: 'Admin dashboard',
                            onPressed: onOpenAdmin,
                            icon: const Icon(
                              Icons.admin_panel_settings_outlined,
                              color: AppColors.accent,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _greeting(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _sectionTitle('Recently played'),
            if (library.recentlyPlayed.isEmpty &&
                library.recentlyPlayedPlaylists.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: _EmptyStateCard(
                    icon: Icons.history,
                    title: 'No recent activity',
                    subtitle: 'Songs and playlists you play will appear here',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      if (index < library.recentlyPlayedPlaylists.length) {
                        final playlist = library.recentlyPlayedPlaylists[index];
                        final isLiked =
                            playlist.name == MusicLibrary.likedPlaylistName;
                        return _RecentTile(
                          tileKey: ValueKey('recent-playlist-${playlist.name}'),
                          title: playlist.name,
                          // The Liked playlist always gets its purple
                          // gradient + heart treatment, never a song's
                          // cover art -- even though it has songs (which is
                          // exactly why this needs to be an explicit check:
                          // "has songs" used to mean "show the first song's
                          // artwork" for every playlist, Liked included).
                          artworkPath: isLiked || playlist.songs.isEmpty
                              ? null
                              : playlist.songs.first.coverArtPath,
                          icon: isLiked ? Icons.favorite : Icons.queue_music,
                          isLiked: isLiked,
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
                        );
                      }

                      final song =
                          library.recentlyPlayed[index -
                              library.recentlyPlayedPlaylists.length];
                      return _RecentTile(
                        title: song.title,
                        artworkPath: song.coverArtPath,
                        icon: Icons.music_note,
                        onTap: () => library.play(song),
                      );
                    },
                    childCount:
                        library.recentlyPlayedPlaylists.length +
                        library.recentlyPlayed.length,
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 64,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                ),
              ),
            _sectionTitle('Your playlists'),
            if (library.playlists.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: _EmptyStateCard(
                    icon: Icons.queue_music,
                    title: 'No playlists yet',
                    subtitle: 'Create your first playlist in Library',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final playlist = library.playlists[index];
                    return _PlaylistTile(
                      name: playlist.name,
                      count: playlist.songs.length,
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
                    );
                  }, childCount: library.playlists.length),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 64,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                ),
              ),
            _sectionTitle('Made for you'),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                child: _ArtworkCard(
                  title: library.songs.isEmpty
                      ? 'Discover offline music'
                      : '${library.songs.length} saved songs',
                  subtitle: library.songs.isEmpty
                      ? 'Import music to start listening'
                      : 'From your Novafy library',
                  icon: Icons.library_music,
                  width: 210,
                  onTap: onOpenLibrary,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  SliverToBoxAdapter _sectionTitle(String title) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        child: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

// Was a hardcoded 'Good evening' regardless of the actual time of day.
String _greeting() {
  final hour = DateTime.now().hour;
  if (hour < 5) return 'Good evening';
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({
    this.tileKey,
    required this.title,
    required this.artworkPath,
    required this.icon,
    required this.onTap,
    this.isLiked = false,
  });

  final Key? tileKey;
  final String title;
  final String? artworkPath;
  final IconData icon;
  final VoidCallback onTap;
  final bool isLiked;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: tileKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.elevatedSurface,
          borderRadius: BorderRadius.circular(6),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            SongArtwork(
              path: artworkPath,
              width: 64,
              height: 64,
              placeholder: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  gradient: isLiked
                      ? const LinearGradient(
                          colors: AppColors.likedGradient,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                ),
                child: Icon(
                  icon,
                  color: isLiked ? Colors.white : AppColors.accent,
                  size: 28,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtworkCard extends StatelessWidget {
  const _ArtworkCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onTap,
    this.width = 132,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  // Nullable: previously required, with the only caller passing a no-op
  // `() {}`. Leaving it null here means the card genuinely isn't
  // interactive, instead of rippling for a tap that does nothing.
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: width,
              height: 132,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: const LinearGradient(
                  colors: [AppColors.accent, Color(0xFF14532D)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Icon(icon, color: Colors.white, size: 48),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

// Renamed from _EmptyHorizontalCard: that name (and its hardcoded
// width: 300) was left over from when "Recently played" was a horizontal
// scroller. Both places that use it now (the empty "Recently played" grid
// and the empty "playlists" grid) are plain vertical layouts, so a fixed
// 300px card could clip on narrow phones and just looked like a stray
// fixed-width island in an otherwise full-width page. It's full-width now,
// matching where it actually appears.
class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.accent, size: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.name,
    required this.count,
    required this.onTap,
  });

  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLiked = name == MusicLibrary.likedPlaylistName;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: isLiked
                    ? const LinearGradient(
                        colors: AppColors.likedGradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: isLiked ? null : AppColors.elevatedSurface,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(6),
                ),
              ),
              child: Icon(
                isLiked ? Icons.favorite : Icons.queue_music,
                color: isLiked ? Colors.white : AppColors.accent,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$count songs',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeaderChip extends StatelessWidget {
  const _ProfileHeaderChip({required this.profile, required this.onTap});

  final UserProfile? profile;
  // Null when no persisted profileStore was supplied by the caller.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasProfile = profile?.isConfigured ?? false;
    final primaryText = hasProfile ? profile!.displayLabel : 'Profile';
    final secondaryText = hasProfile ? profile!.secondaryLabel : null;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        key: const ValueKey('home-profile-button'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.elevatedSurface),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ProfileAvatar(
                hasProfile: hasProfile,
                picturePath: profile?.picturePath,
                initial: profile?.initial,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      primaryText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (secondaryText != null)
                      Text(
                        secondaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Split out of _ProfileHeaderChip so the image-loading fix below is easy
// to follow on its own.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.hasProfile,
    required this.picturePath,
    required this.initial,
  });

  final bool hasProfile;
  final String? picturePath;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hasProfile ? AppColors.accent : AppColors.elevatedSurface,
      ),
      alignment: Alignment.center,
      child: hasProfile
          ? Text(
              initial ?? '',
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            )
          : const Icon(Icons.person_outline, color: AppColors.accent, size: 20),
    );

    if (picturePath == null) return fallback;

    // Previously this checked File(picturePath).existsSync() synchronously
    // on every build -- and this whole page rebuilds on every library or
    // profile-store change, so that was a blocking disk read firing
    // constantly on the UI thread. Image.file's errorBuilder lets the
    // framework's own async image pipeline handle a missing or corrupt
    // picture and fall back gracefully, with no manual stat() call at all.
    return ClipOval(
      child: Image.file(
        File(picturePath!),
        width: 36,
        height: 36,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }
}