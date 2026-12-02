// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novafy/edit_profile_page.dart';
import 'package:novafy/home_page.dart';
import 'package:novafy/main.dart';
import 'package:novafy/music_library.dart';
import 'package:novafy/novafy_audio_handler.dart';
import 'package:novafy/playlist_detail_page.dart';
import 'package:novafy/now_playing_bar.dart';
import 'package:novafy/password_reset_page.dart';
import 'package:novafy/song_artwork.dart';
import 'package:novafy/song_detail_page.dart';
import 'package:novafy/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Login page requires a profile and has no guest access', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MyApp());

    expect(find.text('Novafy'), findsOneWidget);

    expect(find.text('Create profile'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nickname'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    expect(find.text('Continue as Guest'), findsNothing);

    await tester.tap(find.text('Already have a profile? Log in'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Name'), findsNothing);
    expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nickname'), findsNothing);
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    expect(find.text('Enter your email and password.'), findsNothing);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Resend confirmation email'), findsOneWidget);
  });

  testWidgets('Password reset requires matching passwords', (
    WidgetTester tester,
  ) async {
    var changed = false;
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordResetPage(
          onPasswordChanged: (_) async => changed = true,
          onComplete: () => completed = true,
        ),
      ),
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'New password'),
      'different-one',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm new password'),
      'different-two',
    );
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();

    expect(changed, isFalse);
    expect(completed, isFalse);
    expect(find.text('The new passwords do not match.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm new password'),
      'different-one',
    );
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();

    expect(changed, isTrue);
    expect(completed, isTrue);
  });

  testWidgets('Bottom navigation opens all application pages', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({
      'novafy_catalog_sharing_notice_accepted': true,
    });
    await tester.pumpWidget(const MaterialApp(home: MainShell()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsWidgets);
    expect(find.text('Search songs in the community library'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Your Library'), findsOneWidget);
    expect(find.text(MusicLibrary.likedPlaylistName), findsOneWidget);

    await tester.tap(find.text('Add Song'));
    await tester.pumpAndSettle();
    expect(find.text('Add Songs'), findsOneWidget);
    expect(find.text('Upload Songs'), findsOneWidget);
  });

  testWidgets('Song artwork placeholder keeps its requested dimensions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 300,
          height: 100,
          child: Align(
            alignment: Alignment.centerLeft,
            child: SongArtwork(
              path: null,
              width: 52,
              height: 52,
              placeholder: Icon(Icons.music_note),
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(SongArtwork)), const Size(52, 52));
  });

  testWidgets('Admin dashboard entry is only shown to admins', (
    WidgetTester tester,
  ) async {
    final library = MusicLibrary();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomePage(library: library)),
      ),
    );
    expect(find.byTooltip('Admin dashboard'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(library: library, isAdmin: true, onOpenAdmin: () {}),
        ),
      ),
    );
    expect(find.byTooltip('Admin dashboard'), findsOneWidget);
  });

  test('Liked playlist toggles and persists membership', () {
    const song = Song(
      title: 'Test Song',
      artist: 'Test Artist',
      path: r'C:\Novafy\Music\Test Song.mp3',
    );
    final library = MusicLibrary();

    expect(library.likedPlaylist.name, MusicLibrary.likedPlaylistName);
    expect(library.isLiked(song), isFalse);

    library.toggleLiked(song);
    expect(library.isLiked(song), isTrue);

    library.toggleLiked(song);
    expect(library.isLiked(song), isFalse);
  });

  test('Non-admin users cannot delete a shared cloud song', () async {
    final library = MusicLibrary();
    const song = Song(
      title: 'Shared Song',
      artist: 'Friend',
      path: 'owner/shared-song.mp3',
      isCloud: true,
    );

    await expectLater(library.deleteSong(song), throwsA(isA<StateError>()));
  });

  test('Saved community playlists can be removed but not edited', () {
    final library = MusicLibrary();
    final sharedPlaylist = Playlist(
      id: 'shared-playlist-id',
      ownerId: 'another-user',
      name: 'Friend mix',
      songs: [],
    );

    library.addPlaylistToLibrary(sharedPlaylist);

    final saved = library.playlists.singleWhere(
      (playlist) => playlist.id == sharedPlaylist.id,
    );
    expect(saved.isSaved, isTrue);
    expect(library.canEditPlaylist(saved), isFalse);

    library.removePlaylistFromLibrary(saved);
    expect(
      library.playlists.any((playlist) => playlist.id == sharedPlaylist.id),
      isFalse,
    );
  });

  test('Users can remove songs from their own playlists', () {
    final library = MusicLibrary();
    const song = Song(
      title: 'Shared Song',
      artist: 'Friend',
      path: 'owner/shared-song.mp3',
      isCloud: true,
    );
    final playlist = Playlist(name: 'My mix', songs: [song]);

    library.removeFromPlaylist(playlist, song);

    expect(playlist.songs, isEmpty);
  });

  test('Malformed saved playlist JSON does not prevent startup', () async {
    SharedPreferences.setMockInitialValues({
      'novafy_playlist_songs': ['{bad json', '[]'],
    });
    final library = MusicLibrary();

    await library.load();

    expect(library.likedPlaylist.name, MusicLibrary.likedPlaylistName);
  });

  test('Adding a song does not like it until the user chooses to', () {
    const song = Song(
      title: 'Imported Song',
      artist: 'Unknown artist',
      path: r'C:\Novafy\Music\Imported Song.mp3',
    );
    final library = MusicLibrary();

    library.addSongs([song]);

    expect(library.songs, contains(song));
    expect(library.isLiked(song), isFalse);
    expect(library.likedPlaylist.songs, isEmpty);
  });

  test(
    'Song metadata, cover paths, and playlists are never stored locally',
    () async {
      SharedPreferences.setMockInitialValues({
        'novafy_song_paths': ['old-local-song.mp3'],
        'novafy_song_titles': ['Old Song'],
        'novafy_song_artists': ['Old Artist'],
        'novafy_song_cover_arts': ['old-cover.jpg'],
        'novafy_playlists': ['Old Playlist'],
        'novafy_playlist_songs': ['old song membership'],
        'novafy_recent_songs': ['old song path'],
        'novafy_recent_playlists': ['Old Playlist'],
        'novafy_playlist_modes': '{"Old Playlist":"random"}',
      });
      const song = Song(
        title: 'Cloud Song',
        artist: 'Cloud Artist',
        path: 'user-id/cloud-song.mp3',
        coverArtPath: 'https://example.test/cloud-cover.jpg',
        isCloud: true,
      );
      final library = MusicLibrary();

      library.addSongs([song]);
      await library.save();

      final preferences = await SharedPreferences.getInstance();
      for (final key in [
        'novafy_song_paths',
        'novafy_song_titles',
        'novafy_song_artists',
        'novafy_song_cover_arts',
        'novafy_playlists',
        'novafy_playlist_songs',
        'novafy_recent_songs',
        'novafy_recent_playlists',
        'novafy_playlist_modes',
      ]) {
        expect(preferences.get(key), isNull, reason: '$key must not be stored');
      }
    },
  );

  test('Recently opened playlists are not stored on device', () async {
    SharedPreferences.setMockInitialValues({});
    final library = MusicLibrary();
    final firstPlaylist = Playlist(name: 'First Mix', songs: []);
    final secondPlaylist = Playlist(name: 'Second Mix', songs: []);
    library.playlists.addAll([firstPlaylist, secondPlaylist]);

    library.markPlaylistRecentlyPlayed(firstPlaylist);
    library.markPlaylistRecentlyPlayed(secondPlaylist);
    await library.save();

    expect(library.recentlyPlayedPlaylists.map((playlist) => playlist.name), [
      'Second Mix',
      'First Mix',
    ]);
    final restoredLibrary = MusicLibrary();
    await restoredLibrary.load();

    expect(restoredLibrary.recentlyPlayedPlaylists, isEmpty);
  });

  test('Stopping from notification clears the app playback state', () async {
    final handler = NovafyAudioHandler();
    final library = MusicLibrary(audioHandler: handler);
    library.nowPlaying = const Song(
      title: 'Notification Song',
      artist: 'Test Artist',
      path: r'C:\Novafy\Music\Notification Song.mp3',
    );
    library.isPlaying = true;

    handler.onPlaybackStopped?.call();

    expect(library.nowPlaying, isNull);
    expect(library.isPlaying, isFalse);
    await handler.dispose();
  });

  test('Completed player state clears the in-app playing indicator', () async {
    final library = MusicLibrary();

    library.player.state = PlayerState.playing;
    await Future<void>.delayed(Duration.zero);
    expect(library.isPlaying, isTrue);

    library.player.state = PlayerState.completed;
    await Future<void>.delayed(Duration.zero);
    expect(library.isPlaying, isFalse);
  });

  test('Song metadata can be edited and cover art is retained', () async {
    SharedPreferences.setMockInitialValues({});
    const original = Song(
      title: 'Old name',
      artist: 'Old artist',
      path: r'C:\Novafy\Music\Old name.mp3',
    );
    final library = MusicLibrary();
    library.addSongs([original]);

    await library.updateSong(
      original,
      'New name',
      'New artist',
      coverArtPath: r'C:\Novafy\Covers\cover.jpg',
    );

    expect(library.songs.first.title, 'New name');
    expect(library.songs.first.artist, 'New artist');
    expect(library.songs.first.coverArtPath, r'C:\Novafy\Covers\cover.jpg');
    expect(library.likedPlaylist.songs, isEmpty);
  });

  test('Songs in a playlist can be reordered in both directions', () {
    SharedPreferences.setMockInitialValues({});
    const songA = Song(
      title: 'A',
      artist: 'Artist',
      path: r'C:\Novafy\Music\A.mp3',
    );
    const songB = Song(
      title: 'B',
      artist: 'Artist',
      path: r'C:\Novafy\Music\B.mp3',
    );
    const songC = Song(
      title: 'C',
      artist: 'Artist',
      path: r'C:\Novafy\Music\C.mp3',
    );
    final library = MusicLibrary();
    library.createPlaylist('My Mix');
    final playlist = library.playlists.firstWhere((p) => p.name == 'My Mix');
    library.addToPlaylist(playlist, songA);
    library.addToPlaylist(playlist, songB);
    library.addToPlaylist(playlist, songC);
    library.queue.addAll(playlist.songs);

    // Move song C (index 2) to the top (index 0).
    library.reorderSong(playlist, 2, 0);
    expect(playlist.songs.map((s) => s.title).toList(), ['C', 'A', 'B']);
    expect(library.queue.map((s) => s.title).toList(), ['C', 'A', 'B']);

    // Move song C (index 0) back to the bottom (index 2).
    library.reorderSong(playlist, 0, 2);
    expect(playlist.songs.map((s) => s.title).toList(), ['A', 'B', 'C']);
  });

  testWidgets('Long-pressing a playlist song drags it to a new position', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const songA = Song(
      title: 'First Track',
      artist: 'Artist',
      path: r'C:\Novafy\Music\First.mp3',
    );
    const songB = Song(
      title: 'Middle Track',
      artist: 'Artist',
      path: r'C:\Novafy\Music\Middle.mp3',
    );
    const songC = Song(
      title: 'Bottom Track',
      artist: 'Artist',
      path: r'C:\Novafy\Music\Bottom.mp3',
    );
    final library = MusicLibrary();
    library.createPlaylist('Drag Mix');
    final playlist = library.playlists.firstWhere((p) => p.name == 'Drag Mix');
    library.addToPlaylist(playlist, songA);
    library.addToPlaylist(playlist, songB);
    library.addToPlaylist(playlist, songC);

    await tester.pumpWidget(
      MaterialApp(
        home: PlaylistDetailPage(library: library, playlist: playlist),
      ),
    );

    final bottomTile = find.ancestor(
      of: find.text('Bottom Track'),
      matching: find.byType(ListTile),
    );
    final firstTile = find.ancestor(
      of: find.text('First Track'),
      matching: find.byType(ListTile),
    );
    final bottomCenter = tester.getCenter(bottomTile);
    final firstCenter = tester.getCenter(firstTile);

    final gesture = await tester.startGesture(bottomCenter);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(firstCenter + const Offset(0, 10));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(playlist.songs.map((s) => s.title).toList(), [
      'Bottom Track',
      'First Track',
      'Middle Track',
    ]);
    expect(
      tester.getTopLeft(find.text('Bottom Track')).dy,
      lessThan(tester.getTopLeft(find.text('First Track')).dy),
    );
  });

  test(
    'Playlist Queue mode plays top to bottom and wraps back to top',
    () async {
      SharedPreferences.setMockInitialValues({});
      const outsideSong = Song(
        title: 'Outside Song',
        artist: 'Other',
        path: r'C:\Novafy\Music\Outside.mp3',
      );
      const track1 = Song(
        title: 'Track 1',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track1.mp3',
      );
      const track2 = Song(
        title: 'Track 2',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track2.mp3',
      );
      const track3 = Song(
        title: 'Track 3',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track3.mp3',
      );

      final library = MusicLibrary(onPlayAudio: (_) async {});
      library.addSongs([outsideSong, track1, track2, track3]);
      library.createPlaylist('Roadtrip');
      final playlist = library.playlists.firstWhere(
        (p) => p.name == 'Roadtrip',
      );
      library.addToPlaylist(playlist, track1);
      library.addToPlaylist(playlist, track2);
      library.addToPlaylist(playlist, track3);

      await library.selectPlaylistMode(playlist, PlaylistPlayMode.queue);
      expect(library.nowPlaying?.title, 'Track 1');
      expect(library.shuffleEnabled, isFalse);

      await library.handleTrackCompleted();
      expect(library.nowPlaying?.title, 'Track 2');

      await library.next();
      expect(library.nowPlaying?.title, 'Track 3');

      await library.handleTrackCompleted();
      expect(library.nowPlaying?.title, 'Track 1');

      library.repeatEnabled = true;
      await library.handleTrackCompleted();
      expect(library.nowPlaying?.title, 'Track 1');
    },
  );

  test(
    'Playlist Random mode plays randomly within the playlist only',
    () async {
      SharedPreferences.setMockInitialValues({});
      const outsideSong = Song(
        title: 'Outside Song',
        artist: 'Other',
        path: r'C:\Novafy\Music\Outside.mp3',
      );
      const track1 = Song(
        title: 'Track 1',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track1.mp3',
      );
      const track2 = Song(
        title: 'Track 2',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track2.mp3',
      );
      const track3 = Song(
        title: 'Track 3',
        artist: 'Artist',
        path: r'C:\Novafy\Music\Track3.mp3',
      );

      final library = MusicLibrary(
        onPlayAudio: (_) async {},
        random: math.Random(42),
      );
      library.addSongs([outsideSong, track1, track2, track3]);
      library.createPlaylist('Shuffle Mix');
      final playlist = library.playlists.firstWhere(
        (p) => p.name == 'Shuffle Mix',
      );
      library.addToPlaylist(playlist, track1);
      library.addToPlaylist(playlist, track2);
      library.addToPlaylist(playlist, track3);

      await library.selectPlaylistMode(playlist, PlaylistPlayMode.random);
      expect(library.shuffleEnabled, isTrue);

      final firstCycle = <String>[library.nowPlaying!.title];
      await library.next();
      firstCycle.add(library.nowPlaying!.title);
      await library.next();
      firstCycle.add(library.nowPlaying!.title);

      expect(firstCycle.toSet(), {'Track 1', 'Track 2', 'Track 3'});
      expect(firstCycle, isNot(contains('Outside Song')));

      final lastOfFirstCycle = library.nowPlaying!.title;
      await library.next();
      expect(library.nowPlaying!.title, isNot(lastOfFirstCycle));
      expect({
        'Track 1',
        'Track 2',
        'Track 3',
      }, contains(library.nowPlaying!.title));
    },
  );

  testWidgets('Playlist page exposes Random and Queue playback options', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const track1 = Song(
      title: 'Top Song',
      artist: 'Artist',
      path: r'C:\Novafy\Music\Top.mp3',
    );
    const track2 = Song(
      title: 'Second Song',
      artist: 'Artist',
      path: r'C:\Novafy\Music\Second.mp3',
    );
    const track3 = Song(
      title: 'Bottom Song',
      artist: 'Artist',
      path: r'C:\Novafy\Music\Bottom.mp3',
    );

    final library = MusicLibrary(
      onPlayAudio: (_) async {},
      random: math.Random(7),
    );
    library.createPlaylist('Focus');
    final playlist = library.playlists.firstWhere((p) => p.name == 'Focus');
    library.addToPlaylist(playlist, track1);
    library.addToPlaylist(playlist, track2);
    library.addToPlaylist(playlist, track3);

    await tester.pumpWidget(
      MaterialApp(
        home: PlaylistDetailPage(library: library, playlist: playlist),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Random'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);

    await tester.tap(find.text('Queue'));
    await tester.pumpAndSettle();
    expect(library.modeForPlaylist(playlist), PlaylistPlayMode.queue);
    expect(library.nowPlaying?.title, 'Top Song');
    expect(library.shuffleEnabled, isFalse);

    await tester.tap(find.text('Random'));
    await tester.pumpAndSettle();
    expect(library.modeForPlaylist(playlist), PlaylistPlayMode.random);
    expect(library.shuffleEnabled, isTrue);
    expect(library.nowPlaying?.title, 'Top Song');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('novafy_playlist_modes'), isNull);
  });

  testWidgets('Home recently played artwork reserves overflow-free height', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomePage(library: MusicLibrary())),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Recently played'), findsOneWidget);
  });

  testWidgets('Recently played Home tile opens a playlist', (
    WidgetTester tester,
  ) async {
    final library = MusicLibrary();
    final playlist = Playlist(name: 'Weekend Mix', songs: []);
    library.playlists.add(playlist);
    library.markPlaylistRecentlyPlayed(playlist);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomePage(library: library)),
      ),
    );

    final recentPlaylistTile = find.byKey(
      const ValueKey('recent-playlist-Weekend Mix'),
    );
    expect(recentPlaylistTile, findsOneWidget);
    await tester.tap(recentPlaylistTile);
    await tester.pumpAndSettle();

    expect(find.text('0 songs'), findsOneWidget);
  });

  testWidgets('Liked playlist detail page opens with controls', (
    WidgetTester tester,
  ) async {
    final library = MusicLibrary();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistDetailPage(
            library: library,
            playlist: library.likedPlaylist,
          ),
        ),
      ),
    );

    expect(find.text('Liked Songs'), findsOneWidget);
    expect(find.text('0 songs'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets('Non-admin playlist menu cannot delete songs from cloud', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const song = Song(
      title: 'Playlist Song',
      artist: 'Test Artist',
      path: r'C:\Novafy\Music\Playlist Song.mp3',
    );
    final library = MusicLibrary();
    library.addSongs([song]);
    library.toggleLiked(song);
    final playlist = library.likedPlaylist;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistDetailPage(library: library, playlist: playlist),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Remove from Liked'), findsOneWidget);
    expect(find.text('Add to playlist'), findsOneWidget);
    expect(find.text('Edit song'), findsOneWidget);
    expect(find.text('Delete from cloud'), findsNothing);
  });

  testWidgets('Admin playlist menu includes shared song deletion', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const song = Song(
      title: 'Shared Song',
      artist: 'Test Artist',
      path: 'owner/shared-song.mp3',
      isCloud: true,
    );
    final library = MusicLibrary(isAdmin: true);
    library.addSongs([song]);
    library.toggleLiked(song);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaylistDetailPage(
            library: library,
            playlist: library.likedPlaylist,
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Delete from cloud'), findsOneWidget);
  });

  testWidgets('Now playing bar stays visible outside MainShell', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const song = Song(
      title: 'Playing in Playlist',
      artist: 'Playlist Artist',
      path: r'C:\Novafy\Music\Playing in Playlist.mp3',
    );
    final library = MusicLibrary();
    library.addSongs([song]);
    library.nowPlaying = song;
    library.notifyListeners();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox()),
              NowPlayingBar(library: library),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Playing in Playlist'), findsOneWidget);
    expect(find.text('Playlist Artist'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('Now playing detail shows vinyl, seek, and controls', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const song = Song(
      title: 'Vinyl Song',
      artist: 'Vinyl Artist',
      path: r'C:\Novafy\Music\Vinyl Song.mp3',
    );
    final library = MusicLibrary();
    library.addSongs([song]);
    library.nowPlaying = song;

    await tester.pumpWidget(
      MaterialApp(home: SongDetailPage(library: library)),
    );

    expect(find.text('Vinyl Song'), findsOneWidget);
    expect(find.text('Vinyl Artist'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.byTooltip('Previous'), findsOneWidget);
    expect(find.byTooltip('Next'), findsOneWidget);
  });

  test('User profile saves to private binary file and reloads', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'novafy_profile_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final sourceImage = File('${tempDir.path}${Platform.pathSeparator}src.jpg');
    await sourceImage.writeAsBytes([1, 2, 3, 4]);

    final store = UserProfileStore(directoryProvider: () async => tempDir);
    await store.saveProfile(
      name: 'Sayan',
      email: 'sayan@example.com',
      nickname: 'Nova',
    );

    final profileBin = File(
      '${tempDir.path}${Platform.pathSeparator}Novafy${Platform.pathSeparator}Profile${Platform.pathSeparator}profile.bin',
    );
    expect(await profileBin.exists(), isTrue);
    expect(store.hasProfile, isTrue);
    expect(store.profile?.picturePath, isNull);

    await store.saveProfile(
      name: 'Sayan',
      nickname: 'Nova',
      sourcePicturePath: sourceImage.path,
    );

    final reloaded = UserProfileStore(directoryProvider: () async => tempDir);
    await reloaded.load();

    expect(reloaded.hasProfile, isTrue);
    expect(reloaded.profile?.name, 'Sayan');
    expect(reloaded.profile?.email, 'sayan@example.com');
    expect(reloaded.profile?.nickname, 'Nova');
    expect(reloaded.profile?.picturePath, isNotNull);
    expect(await File(reloaded.profile!.picturePath!).exists(), isTrue);

    await reloaded.saveProfile(
      name: 'Sayan',
      nickname: 'Nova',
      removePicture: true,
    );
    expect(reloaded.profile?.picturePath, isNull);

    await profileBin.delete();
    final reinstalledStore = UserProfileStore(
      directoryProvider: () async => tempDir,
    );
    await reinstalledStore.load();
    expect(reinstalledStore.hasProfile, isFalse);

    await reinstalledStore.saveProfile(
      name: 'Sayan',
      email: 'sayan@example.com',
      nickname: 'Nova',
    );
    final restoredStore = UserProfileStore(
      directoryProvider: () async => tempDir,
    );
    await restoredStore.load();
    expect(restoredStore.profile?.name, 'Sayan');
    expect(restoredStore.profile?.email, 'sayan@example.com');
    expect(restoredStore.profile?.nickname, 'Nova');
  });

  testWidgets('Local profile does not bypass Supabase login', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'novafy_catalog_sharing_notice_accepted': true,
    });
    late Directory tempDir;
    late UserProfileStore reloaded;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('novafy_home_start');
      final store = UserProfileStore(directoryProvider: () async => tempDir);
      await store.saveProfile(
        name: 'Alex Rivera',
        email: 'alex@example.com',
        nickname: 'AR',
      );

      reloaded = UserProfileStore(directoryProvider: () async => tempDir);
      await reloaded.load();
    });
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MyApp(profileStore: reloaded));
    await tester.pumpAndSettle();

    expect(find.text('Create profile'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.text('Good evening'), findsNothing);
  });

  testWidgets('Home profile button opens EditProfilePage and saves profile', (
    WidgetTester tester,
  ) async {
    late Directory tempDir;
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('novafy_edit_ui');
    });
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final store = UserProfileStore(directoryProvider: () async => tempDir);
    final library = MusicLibrary();
    String? updatedPassword;
    await tester.runAsync(
      () => store.saveProfile(
        name: 'Jordan',
        email: 'jordan@example.com',
        nickname: 'Jay',
      ),
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            library: library,
            profileStore: store,
            onProfileChanged:
                ({
                  required String name,
                  required String nickname,
                  String? password,
                }) async {
                  updatedPassword = password;
                },
          ),
        ),
      ),
    );

    // Profile chip is at top-left of Home.
    final profileButton = find.byKey(const ValueKey('home-profile-button'));
    expect(profileButton, findsOneWidget);
    expect(tester.getTopLeft(profileButton).dx, lessThan(40));

    // Tapping opens the Edit Profile page.
    await tester.tap(profileButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(EditProfilePage), findsOneWidget);
    expect(find.text('Edit Profile'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Taylor');
    await tester.enterText(find.widgetWithText(TextField, 'Nickname'), 'Tay');
    await tester.enterText(
      find.widgetWithText(TextField, 'New password (optional)'),
      'new-secret-password',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm new password'),
      'new-secret-password',
    );
    await tester.ensureVisible(find.text('Save Profile'));
    await tester.tap(find.text('Save Profile'));
    await tester.pump();

    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (find.byType(EditProfilePage).evaluate().isEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 500));

    expect(store.profile?.name, 'Taylor');
    expect(store.profile?.email, 'jordan@example.com');
    expect(store.profile?.nickname, 'Tay');
    expect(updatedPassword, 'new-secret-password');
    expect(find.byType(EditProfilePage), findsNothing);
    expect(store.hasProfile, isTrue);
    expect(find.text('Tay'), findsOneWidget);
    expect(find.text('Taylor'), findsOneWidget);
  });
}
