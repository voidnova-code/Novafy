import 'package:material_ui/material_ui.dart';

/// Shared palette for Novafy's dark, Spotify-style theme.
///
/// Every page currently repeats these as raw hex literals
/// (`Color(0xFF1ED760)`, `Color(0xFF181818)`, etc.) scattered across
/// home_page.dart, login.dart, library_page.dart, search_page.dart,
/// addsong_page.dart and admin_dashboard_page.dart. Pulling them into one
/// place means a future rebrand/retheme is a one-line change here instead
/// of a find-and-replace across every file in the project.
///
/// Adopt it gradually: importing this in a page and swapping its literal
/// `Color(0xFF...)` values for the matching `AppColors.xxx` constant is a
/// safe, no-behavior-change refactor you can do file by file.
class AppColors {
  AppColors._();

  static const background = Color(0xFF0B0B0B);
  static const surface = Color(0xFF181818);
  static const elevatedSurface = Color(0xFF282828);
  static const border = Color(0xFF333333);
  static const accent = Color(0xFF1ED760);
  static const textSecondary = Color(0xFFB3B3B3);
  static const textTertiary = Color(0xFF777777);
  static const danger = Color(0xFFFF6B6B);

  /// The purple gradient used for the "Liked Songs" playlist, matching
  /// Spotify's own treatment of that special playlist. Previously this
  /// exact color pair was hand-typed in two different widgets in
  /// home_page.dart (_RecentTile and _PlaylistTile) and could have drifted
  /// out of sync if only one copy was ever updated.
  static const likedGradient = [Color(0xFF6026D9), Color(0xFFA78BFA)];
}