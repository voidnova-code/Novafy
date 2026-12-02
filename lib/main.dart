import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:novafy/addsong_page.dart';
import 'package:novafy/admin_dashboard_page.dart';
import 'package:novafy/home_page.dart';
import 'package:novafy/library_page.dart';
import 'package:novafy/login.dart';
import 'package:novafy/music_library.dart';
import 'package:novafy/novafy_audio_handler.dart';
import 'package:novafy/now_playing_bar.dart';
import 'package:novafy/password_reset_page.dart';
import 'package:novafy/search_page.dart';
import 'package:novafy/cloud_music_store.dart';
import 'package:novafy/supabase_config.dart';
import 'package:novafy/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SupabaseClient? supabaseClient;
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.key,
    );
    supabaseClient = Supabase.instance.client;
  }

  NovafyAudioHandler? audioHandler;
  if (!kIsWeb && Platform.isAndroid) {
    final handler = await AudioService.init(
      builder: NovafyAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.novafy.audio',
        androidNotificationChannelName: 'Music playback',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: false,
        androidNotificationIcon: 'drawable/ic_stat_novafy',
        artDownscaleWidth: 256,
        artDownscaleHeight: 256,
      ),
    );
    audioHandler = handler;
  }
  final profileStore = UserProfileStore();
  await profileStore.load();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  runApp(
    MyApp(
      audioHandler: audioHandler,
      profileStore: profileStore,
      supabaseClient: supabaseClient,
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.audioHandler,
    this.profileStore,
    this.supabaseClient,
  });

  final NovafyAudioHandler? audioHandler;
  final UserProfileStore? profileStore;
  final SupabaseClient? supabaseClient;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final UserProfileStore _profileStore;
  late final bool _ownsProfileStore;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _ownsProfileStore = widget.profileStore == null;
    _profileStore = widget.profileStore ?? UserProfileStore();
    _authSubscription = widget.supabaseClient?.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _navigateTo('/reset-password');
      } else if (state.event == AuthChangeEvent.signedIn) {
        _navigateTo('/home');
      } else if (state.event == AuthChangeEvent.signedOut) {
        _navigateTo('/');
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    if (_ownsProfileStore) {
      _profileStore.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initialRoute = widget.supabaseClient?.auth.currentSession == null
        ? '/'
        : '/home';

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Novafy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0B0B),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1ED760),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      initialRoute: initialRoute,
      routes: {
        '/': (context) => LoginPage(
          supabaseClient: widget.supabaseClient,
          profileStore: _profileStore,
        ),
        '/home': (context) {
          final client = widget.supabaseClient;
          if (client == null) {
            return LoginPage(
              profileStore: _profileStore,
              supabaseClient: client,
            );
          }
          return _AuthorizedHome(
            audioHandler: widget.audioHandler,
            profileStore: _profileStore,
            supabaseClient: client,
          );
        },
        '/reset-password': (context) {
          final client = widget.supabaseClient;
          if (client == null) {
            return LoginPage(
              profileStore: _profileStore,
              supabaseClient: client,
            );
          }
          return PasswordResetPage(
            onPasswordChanged: (password) async {
              await client.auth.updateUser(UserAttributes(password: password));
            },
            onComplete: () => _navigateTo('/home'),
          );
        },
      },
    );
  }

  void _navigateTo(String route) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        route,
        (route) => false,
      );
    });
  }
}

class _AuthorizedHome extends StatefulWidget {
  const _AuthorizedHome({
    required this.audioHandler,
    required this.profileStore,
    required this.supabaseClient,
  });

  final NovafyAudioHandler? audioHandler;
  final UserProfileStore profileStore;
  final SupabaseClient supabaseClient;

  @override
  State<_AuthorizedHome> createState() => _AuthorizedHomeState();
}

class _AuthorizedHomeState extends State<_AuthorizedHome> {
  late Future<_AccessDecision> _accessFuture;

  @override
  void initState() {
    super.initState();
    _accessFuture = _loadAccess();
  }

  Future<_AccessDecision> _loadAccess() async {
    final user = widget.supabaseClient.auth.currentUser;
    if (user == null) {
      return const _AccessDecision(
        authorized: false,
        isAdmin: false,
        status: 'signed_out',
      );
    }

    final access = await widget.supabaseClient
        .from('user_access')
        .select('status')
        .eq('user_id', user.id)
        .maybeSingle();
    final admin = await widget.supabaseClient
        .from('app_admins')
        .select('user_id')
        .eq('user_id', user.id)
        .maybeSingle();
    final status = access == null ? 'pending' : access['status'] as String;
    final isAdmin = admin != null;
    return _AccessDecision(
      authorized: status == 'approved' || isAdmin,
      isAdmin: isAdmin,
      status: status,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AccessDecision>(
      future: _accessFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Color(0xFF0B0B0B),
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return _AccessMessagePage(
            title: 'Could not verify account access',
            message:
                'Check the Supabase setup and connection, then try again.\n${snapshot.error}',
            onRetry: () => setState(() => _accessFuture = _loadAccess()),
            onSignOut: () => widget.supabaseClient.auth.signOut(),
          );
        }

        final decision = snapshot.data!;
        if (!decision.authorized) {
          final isDeclined = decision.status == 'declined';
          return _AccessMessagePage(
            title: isDeclined ? 'Profile not approved' : 'Waiting for approval',
            message: isDeclined
                ? 'The app owner declined this profile. Contact the app owner if you think this is a mistake.'
                : 'Your profile is pending review. You can use Novafy after the app owner approves it.',
            onSignOut: () => widget.supabaseClient.auth.signOut(),
          );
        }

        return MainShell(
          audioHandler: widget.audioHandler,
          profileStore: widget.profileStore,
          supabaseClient: widget.supabaseClient,
          isAdmin: decision.isAdmin,
        );
      },
    );
  }
}

class _AccessMessagePage extends StatelessWidget {
  const _AccessMessagePage({
    required this.title,
    required this.message,
    this.onRetry,
    required this.onSignOut,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.admin_panel_settings_outlined,
                  color: Color(0xFF1ED760),
                  size: 52,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFB3B3B3), height: 1.5),
                ),
                const SizedBox(height: 20),
                if (onRetry != null) ...[
                  FilledButton(
                    onPressed: onRetry,
                    child: const Text('Try again'),
                  ),
                  const SizedBox(height: 8),
                ],
                TextButton(
                  onPressed: () => onSignOut(),
                  child: const Text(
                    'Sign out',
                    style: TextStyle(color: Color(0xFF1ED760)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccessDecision {
  const _AccessDecision({
    required this.authorized,
    required this.isAdmin,
    required this.status,
  });

  final bool authorized;
  final bool isAdmin;
  final String status;
}

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.audioHandler,
    this.profileStore,
    this.supabaseClient,
    this.isAdmin = false,
  });

  final NovafyAudioHandler? audioHandler;
  final UserProfileStore? profileStore;
  final SupabaseClient? supabaseClient;
  final bool isAdmin;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  late final MusicLibrary _library;
  late final UserProfileStore _profileStore;
  late final bool _ownsProfileStore;
  late final CloudMusicStore? _cloudMusicStore;

  @override
  void initState() {
    super.initState();
    final supabaseClient = widget.supabaseClient;
    _cloudMusicStore = supabaseClient?.auth.currentUser == null
        ? null
        : CloudMusicStore(supabaseClient!);
    _library = MusicLibrary(
      audioHandler: widget.audioHandler,
      cloudStore: _cloudMusicStore,
      isAdmin: widget.isAdmin,
    );
    _library.onPlaybackError = (error) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not play song: $error'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      });
    };
    _library.onPersistenceError = (error) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not sync your library to cloud: $error'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      });
    };
    unawaited(
      _library.load().catchError((Object error) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Could not load cloud music: $error'),
              backgroundColor: const Color(0xFF282828),
            ),
          );
        });
      }),
    );
    _ownsProfileStore = widget.profileStore == null;
    _profileStore = widget.profileStore ?? UserProfileStore();
    if (_ownsProfileStore) {
      _profileStore.load();
    }
    final userId = supabaseClient?.auth.currentUser?.id;
    if (userId != null) {
      unawaited(_recordUsageEvent(userId));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showPrivacySetupIfNeeded();
    });
  }

  Future<void> _showPrivacySetupIfNeeded() async {
    final preferences = await SharedPreferences.getInstance();
    final accepted =
        preferences.getBool('novafy_catalog_sharing_notice_accepted') ?? false;
    if (accepted || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text(
          'Shared music catalog',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Novafy does not scan your phone folders or request broad storage access. '
          'Songs you upload are shared with approved Novafy users in the cloud. '
          'Novafy does not keep a local music or cover-art library.',
          style: TextStyle(color: Color(0xFFB3B3B3), height: 1.4),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              await preferences.setBool(
                'novafy_catalog_sharing_notice_accepted',
                true,
              );
              if (context.mounted) Navigator.pop(context);
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1ED760),
              foregroundColor: Colors.black,
            ),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    if (_ownsProfileStore) {
      _profileStore.dispose();
    }
    _library.disposePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        library: _library,
        profileStore: _profileStore,
        onSignOut: widget.supabaseClient?.auth.currentUser == null
            ? null
            : _signOut,
        onProfileChanged: widget.supabaseClient?.auth.currentUser == null
            ? null
            : _updateProfileMetadata,
        isAdmin: widget.isAdmin,
        onOpenAdmin: widget.isAdmin && widget.supabaseClient != null
            ? () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => AdminDashboardPage(
                    supabaseClient: widget.supabaseClient!,
                    library: _library,
                  ),
                ),
              )
            : null,
      ),
      SearchPage(library: _library),
      LibraryPage(library: _library),
      AddSongPage(library: _library),
    ];

    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: IndexedStack(index: _selectedIndex, children: pages),
            ),
            AnimatedBuilder(
              animation: _library,
              builder: (context, _) => NowPlayingBar(library: _library),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        height: 72,
        selectedIndex: _selectedIndex,
        backgroundColor: const Color(0xFF0B0B0B),
        indicatorColor: const Color(0xFF282828),
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: Color(0xFF1ED760)),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.search),
            selectedIcon: Icon(Icons.search, color: Color(0xFF1ED760)),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music, color: Color(0xFF1ED760)),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle, color: Color(0xFF1ED760)),
            label: 'Add Song',
          ),
        ],
      ),
    );
  }

  Future<void> _signOut() async {
    final handler = widget.audioHandler;
    if (handler == null) {
      await _library.player.stop();
    } else {
      await handler.stop();
    }
    await widget.supabaseClient!.auth.signOut();
  }

  Future<void> _updateProfileMetadata({
    required String name,
    required String nickname,
    String? password,
  }) async {
    await widget.supabaseClient!.auth.updateUser(
      UserAttributes(
        data: {'name': name, 'nickname': nickname},
        password: password,
      ),
    );
  }

  Future<void> _recordUsageEvent(String userId) async {
    try {
      await widget.supabaseClient!.from('app_usage_events').insert({
        'user_id': userId,
      });
    } catch (error) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not record app usage: $error')),
        );
      });
    }
  }
}
