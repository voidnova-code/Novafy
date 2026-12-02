import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'music_library.dart';

// Shared with the rest of Novafy's dark theme so this screen matches
// Home / Search / Library / Add Song instead of falling back to
// Material 3's auto-generated dark surface colors.
const _kBackground = Color(0xFF0B0B0B);
const _kSurface = Color(0xFF181818);
const _kElevatedSurface = Color(0xFF282828);
const _kBorder = Color(0xFF333333);
const _kAccent = Color(0xFF1ED760);
const _kTextSecondary = Color(0xFFB3B3B3);
const _kTextTertiary = Color(0xFF777777);
const _kDanger = Color(0xFFFF6B6B);

const _monthAbbreviations = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({
    super.key,
    required this.supabaseClient,
    required this.library,
  });

  final SupabaseClient supabaseClient;
  final MusicLibrary library;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  List<_DailyUsage> _usage = [];
  List<_PendingUser> _pendingUsers = [];
  bool _isLoading = true;
  String? _loadError;
  String? _reviewingUserId;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final usageResult = await widget.supabaseClient.rpc(
        'admin_daily_usage',
        params: {'p_days': 14},
      );
      if (usageResult is! List) {
        throw StateError('The usage report returned an invalid response.');
      }

      final usage = <_DailyUsage>[];
      for (final row in usageResult) {
        if (row is! Map ||
            row['usage_day'] is! String ||
            row['active_users'] is! num ||
            row['sessions'] is! num) {
          throw StateError('The usage report contains invalid data.');
        }
        usage.add(
          _DailyUsage(
            day: DateTime.parse(row['usage_day'] as String),
            activeUsers: (row['active_users'] as num).toInt(),
            sessions: (row['sessions'] as num).toInt(),
          ),
        );
      }

      final pendingResult = await widget.supabaseClient
          .from('user_access')
          .select('user_id, name, email, nickname, created_at')
          .eq('status', 'pending')
          .order('created_at');
      final pendingUsers = <_PendingUser>[];
      for (final row in pendingResult) {
        final userId = row['user_id'];
        final name = row['name'];
        final email = row['email'];
        final nickname = row['nickname'];
        final createdAt = row['created_at'];
        if (userId is! String ||
            name is! String ||
            email is! String ||
            nickname is! String ||
            createdAt is! String) {
          throw StateError('A pending profile contains invalid data.');
        }
        pendingUsers.add(
          _PendingUser(
            userId: userId,
            name: name,
            email: email,
            nickname: nickname,
            createdAt: DateTime.parse(createdAt),
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _usage = usage;
        _pendingUsers = pendingUsers;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = error.toString();
      });
    }
  }

  Future<void> _reviewUser(_PendingUser user, String status) async {
    if (_reviewingUserId != null) return;
    setState(() => _reviewingUserId = user.userId);

    try {
      final result = await widget.supabaseClient
          .from('user_access')
          .update({'status': status})
          .eq('user_id', user.userId)
          .eq('status', 'pending')
          .select('user_id');
      if (result.isEmpty) {
        throw StateError('This profile was already reviewed.');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'approved' ? 'Profile approved' : 'Profile declined',
            ),
          ),
        );
      }
      await _loadDashboard();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update profile: $error')),
      );
    } finally {
      if (mounted) setState(() => _reviewingUserId = null);
    }
  }

  Future<void> _deleteSong(Song song) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _kElevatedSurface,
        title: const Text(
          'Delete song from cloud?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          '“${song.title}” will be removed for all users.',
          style: const TextStyle(color: _kTextSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            // Destructive action -> danger color, not the brand green
            // used for confirm/positive actions elsewhere in the app.
            style: FilledButton.styleFrom(
              backgroundColor: _kDanger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.library.deleteSong(song);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete "${song.title}": $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: _kAccent),
                    )
                  : _loadError != null
                  ? _LoadError(message: _loadError!, onRetry: _loadDashboard)
                  : RefreshIndicator(
                      color: _kAccent,
                      backgroundColor: _kElevatedSurface,
                      onRefresh: _loadDashboard,
                      child: _content(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // Matches the big-bold-title header used by Home / Search / Library /
  // Add Song instead of a default AppBar, which broke that convention
  // and carried its own elevation tint. A back button is included since
  // this screen is pushed on top of the tab shell rather than being a
  // tab itself.
  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text(
              'Admin dashboard',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _isLoading ? null : _loadDashboard,
            icon: const Icon(Icons.refresh, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        _usageCard(),
        const SizedBox(height: 28),
        Text(
          'Pending profiles (${_pendingUsers.length})',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (_pendingUsers.isEmpty)
          _darkPanel(
            child: const Text(
              'No profiles are waiting for review.',
              style: TextStyle(color: _kTextSecondary),
            ),
          )
        else
          for (final user in _pendingUsers) _pendingUserCard(user),
        const SizedBox(height: 28),
        const Text(
          'Shared music',
          style: TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        AnimatedBuilder(animation: widget.library, builder: _sharedMusic),
      ],
    );
  }

  Widget _sharedMusic(BuildContext context, Widget? _) {
    final songs = widget.library.songs;
    if (songs.isEmpty) {
      return _darkPanel(
        child: const Text(
          'No shared songs yet.',
          style: TextStyle(color: _kTextSecondary),
        ),
      );
    }

    return _darkPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < songs.length; i++) ...[
            ListTile(
              title: Text(
                songs[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                songs[i].artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _kTextSecondary),
              ),
              trailing: IconButton(
                tooltip: 'Delete shared song',
                onPressed: () => _deleteSong(songs[i]),
                icon: const Icon(Icons.delete_outline, color: _kDanger),
              ),
            ),
            if (i != songs.length - 1)
              const Divider(height: 1, color: _kBorder, indent: 16, endIndent: 16),
          ],
        ],
      ),
    );
  }

  Widget _usageCard() {
    final totalSessions = _usage.fold<int>(
      0,
      (total, day) => total + day.sessions,
    );
    final peakUsers = _usage.fold<int>(
      0,
      (peak, day) => day.activeUsers > peak ? day.activeUsers : peak,
    );

    return _darkPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'App usage · last 14 days',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Daily active users',
            style: TextStyle(color: _kTextSecondary),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 170,
            width: double.infinity,
            child: _usage.isEmpty
                ? const Center(
                    child: Text(
                      'No usage data yet',
                      style: TextStyle(color: _kTextSecondary),
                    ),
                  )
                : CustomPaint(
                    painter: _UsageChartPainter(_usage),
                    child: const SizedBox.expand(),
                  ),
          ),
          if (_usage.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '$totalSessions app sessions · peak $peakUsers active users in one day',
              style: const TextStyle(color: _kTextSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pendingUserCard(_PendingUser user) {
    final isReviewing = _reviewingUserId == user.userId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _darkPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              user.name.isEmpty ? 'Name not provided' : user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              user.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _kTextSecondary),
            ),
            if (user.nickname.isNotEmpty)
              Text(
                'Nickname: ${user.nickname}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _kTextSecondary),
              ),
            const SizedBox(height: 4),
            Text(
              'Requested ${_formatDate(user.createdAt)}',
              style: const TextStyle(color: _kTextTertiary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isReviewing
                        ? null
                        : () => _reviewUser(user, 'approved'),
                    icon: const Icon(Icons.check),
                    label: const Text('Approve'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _kAccent,
                      foregroundColor: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isReviewing
                        ? null
                        : () => _reviewUser(user, 'declined'),
                    icon: const Icon(Icons.close),
                    label: const Text('Decline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kDanger,
                      side: const BorderSide(color: _kDanger),
                    ),
                  ),
                ),
              ],
            ),
            if (isReviewing) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(
                color: _kAccent,
                backgroundColor: _kBorder,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Flat bordered container used instead of Material's Card everywhere
  // on this page, so panels match the plain 0xFF181818 containers used
  // on Home / Library / Search / Add Song rather than picking up Card's
  // default Material 3 elevation + surfaceTintColor (which overlays a
  // faint green tint pulled from the app's color scheme).
  Widget _darkPanel({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: child,
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: _kDanger, size: 40),
            const SizedBox(height: 12),
            const Text(
              'Could not load admin data',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kTextSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: _kAccent,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyUsage {
  const _DailyUsage({
    required this.day,
    required this.activeUsers,
    required this.sessions,
  });

  final DateTime day;
  final int activeUsers;
  final int sessions;
}

class _PendingUser {
  const _PendingUser({
    required this.userId,
    required this.name,
    required this.email,
    required this.nickname,
    required this.createdAt,
  });

  final String userId;
  final String name;
  final String email;
  final String nickname;
  final DateTime createdAt;
}

enum _LabelAlign { right, center }

class _UsageChartPainter extends CustomPainter {
  const _UsageChartPainter(this.days);

  final List<_DailyUsage> days;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty || size.width <= 0 || size.height <= 0) return;

    const right = 8.0;
    const top = 12.0;
    const bottom = 22.0;

    final maxUsers = days.fold<int>(
      0,
      (max, day) => day.activeUsers > max ? day.activeUsers : max,
    );
    final scaleMax = maxUsers == 0 ? 1 : maxUsers;

    // The left margin used to be a hardcoded 24px, so a 3-digit active-user
    // count (or just a wider font) could get clipped off the edge of the
    // chart. Measure the widest Y-axis label first and size the margin to it.
    double maxLabelWidth = 0;
    for (var line = 0; line <= 3; line++) {
      final value = (scaleMax * (3 - line) / 3).round();
      final width = _measure('$value').width;
      if (width > maxLabelWidth) maxLabelWidth = width;
    }
    final left = maxLabelWidth + 14;

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final gridPaint = Paint()
      ..color = _kBorder
      ..strokeWidth = 1;
    final barPaint = Paint()
      ..color = _kAccent
      ..style = PaintingStyle.fill;

    for (var line = 0; line <= 3; line++) {
      final y = top + chartHeight * line / 3;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
      final value = (scaleMax * (3 - line) / 3).round();
      _paintLabel(canvas, '$value', Offset(left - 8, y), _LabelAlign.right);
    }

    final slotWidth = chartWidth / days.length;
    // math.min instead of a raw clamp() here and below: clamp() throws if
    // the lower bound ever ends up above the upper bound (e.g. a chart laid
    // out narrower/shorter than the minimum visual size), which was a latent
    // crash risk in the original painter.
    final barWidth = math.min(slotWidth * 0.58, slotWidth);

    for (var index = 0; index < days.length; index++) {
      final day = days[index];
      final rawHeight = math.min(
        chartHeight * day.activeUsers / scaleMax,
        chartHeight,
      );
      // Keep a sliver visible for any nonzero value, without risking an
      // invalid clamp() when chartHeight itself is very small.
      final barHeight = day.activeUsers > 0
          ? math.max(rawHeight, math.min(2.0, chartHeight))
          : rawHeight;
      final x = left + slotWidth * index + (slotWidth - barWidth) / 2;
      final y = top + chartHeight - barHeight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barWidth, barHeight),
          const Radius.circular(3),
        ),
        barPaint,
      );

      if (index.isEven || index == days.length - 1) {
        _paintLabel(
          canvas,
          _shortDate(day.day),
          Offset(left + slotWidth * index + slotWidth / 2, size.height - bottom + 6),
          _LabelAlign.center,
        );
      }
    }
  }

  TextPainter _measure(String text) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Color(0xFF888888), fontSize: 9),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void _paintLabel(
    Canvas canvas,
    String text,
    Offset anchor,
    _LabelAlign align,
  ) {
    final painter = _measure(text);
    final dx = align == _LabelAlign.right
        ? anchor.dx - painter.width
        : anchor.dx - painter.width / 2;
    final dy = align == _LabelAlign.right ? anchor.dy - painter.height / 2 : anchor.dy;
    painter.paint(canvas, Offset(dx, dy));
  }

  // Was "${day.day}" before -> just the day-of-month number, which is
  // ambiguous (and looks broken) whenever the 14-day window crosses a
  // month boundary, e.g. "28, 29, 30, 1, 2".
  String _shortDate(DateTime date) =>
      '${_monthAbbreviations[date.month - 1]} ${date.day}';

  @override
  bool shouldRepaint(covariant _UsageChartPainter oldDelegate) {
    return oldDelegate.days != days;
  }
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}