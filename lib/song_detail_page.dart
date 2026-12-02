import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'music_library.dart';

class SongDetailPage extends StatefulWidget {
  const SongDetailPage({super.key, required this.library});

  final MusicLibrary library;

  @override
  State<SongDetailPage> createState() => _SongDetailPageState();
}

class _SongDetailPageState extends State<SongDetailPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  Color _coverAccent = const Color(0xFF121212);
  String? _accentSongPath;
  String? _accentCoverPath;
  double _dragAngle = 0;
  double _dragSeconds = 0;
  final GlobalKey _vinylKey = GlobalKey();
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _syncRotation();
    _loadProgress();
    final song = widget.library.nowPlaying;
    if (song != null) _loadCoverAccent(song);
    widget.library.addListener(_syncFromLibrary);
    _positionSubscription = widget.library.player.onPositionChanged.listen(
      _onPosition,
    );
    _durationSubscription = widget.library.player.onDurationChanged.listen(
      _onDuration,
    );
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    widget.library.removeListener(_syncFromLibrary);
    _rotationController.dispose();
    super.dispose();
  }

  void _syncFromLibrary() {
    if (!mounted) return;
    _syncRotation();
    final song = widget.library.nowPlaying;
    if (song == null) {
      setState(() {});
    } else if (song.path != _accentSongPath ||
        song.coverArtPath != _accentCoverPath) {
      _loadCoverAccent(song);
      _loadProgress();
    }
  }

  Future<void> _loadCoverAccent(Song song) async {
    _accentSongPath = song.path;
    final path = song.coverArtPath;
    _accentCoverPath = path;
    if (path == null) {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
      return;
    }

    final uri = Uri.tryParse(path);
    final isNetworkImage =
        uri != null && (uri.scheme == 'https' || uri.scheme == 'http');
    final coverFile = isNetworkImage ? null : File(path);
    if (coverFile != null && !await coverFile.exists()) {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
      return;
    }

    try {
      final bytes = isNetworkImage
          ? (await NetworkAssetBundle(uri).load(path)).buffer.asUint8List()
          : await coverFile!.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      final imageData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (imageData == null) return;

      var red = 0;
      var green = 0;
      var blue = 0;
      var count = 0;
      for (var y = 2; y < 22; y++) {
        for (var x = 2; x < 22; x++) {
          final index = (y * 24 + x) * 4;
          if (imageData.getUint8(index + 3) < 32) continue;
          red += imageData.getUint8(index);
          green += imageData.getUint8(index + 1);
          blue += imageData.getUint8(index + 2);
          count++;
        }
      }

      if (count == 0 ||
          !mounted ||
          widget.library.nowPlaying?.path != song.path) {
        return;
      }
      const darkenFactor = 0.48;
      setState(() {
        _coverAccent = Color.fromARGB(
          255,
          ((red / count) * darkenFactor).round(),
          ((green / count) * darkenFactor).round(),
          ((blue / count) * darkenFactor).round(),
        );
      });
    } on FileSystemException {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
    } on FormatException {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
    } on HttpException {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
    } on SocketException {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
    } on FlutterError {
      if (mounted) setState(() => _coverAccent = const Color(0xFF121212));
    }
  }

  void _syncRotation() {
    if (widget.library.isPlaying) {
      if (!_rotationController.isAnimating) {
        _rotationController.repeat();
      }
    } else {
      _rotationController.stop();
    }
  }

  Future<void> _loadProgress() async {
    final duration = await widget.library.getDuration();
    final position = await widget.library.getPosition();
    if (!mounted) return;
    setState(() {
      _duration = duration ?? Duration.zero;
      _position = position ?? Duration.zero;
    });
  }

  void _onPosition(Duration position) {
    if (!mounted) return;
    setState(() => _position = position);
  }

  void _onDuration(Duration duration) {
    if (!mounted) return;
    setState(() => _duration = duration);
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString();
    final seconds = (duration.inSeconds.remainder(60))
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Offset _centerPoint(DragUpdateDetails details, Size size) {
    final renderObject = _vinylKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox) {
      return Offset(size.width / 2, size.height / 2);
    }
    final renderBox = renderObject;
    final local = renderBox.globalToLocal(details.globalPosition);
    final center = Offset(size.width / 2, size.height / 2);
    return local - center;
  }

  void _onVinylPanStart(DragStartDetails details) {
    _dragAngle = 0;
    _dragSeconds = 0;
  }

  void _onVinylPanUpdate(DragUpdateDetails details, Size size) {
    final position = _centerPoint(details, size);
    if (position.distance < 20) return;

    final angle = math.atan2(position.dy, position.dx);
    if (_dragAngle == 0) {
      _dragAngle = angle;
      return;
    }

    var difference = angle - _dragAngle;
    if (difference > math.pi) difference -= 2 * math.pi;
    if (difference < -math.pi) difference += 2 * math.pi;
    _dragAngle = angle;
    _dragSeconds += difference * 18 / math.pi;

    if (_dragSeconds.abs() >= 1) {
      final milliseconds = (_dragSeconds * 1000).round();
      _dragSeconds -= milliseconds / 1000;
      final target = _position + Duration(milliseconds: milliseconds);
      final clamped = Duration(
        milliseconds: target.inMilliseconds.clamp(
          0,
          _duration.inMilliseconds > 0
              ? _duration.inMilliseconds
              : target.inMilliseconds,
        ),
      );
      widget.library.seek(clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.library.nowPlaying;
    if (song == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF121212),
        body: Center(child: Text('No song playing')),
      );
    }

    final hasCover = song.coverArtPath != null;
    final durationMilliseconds = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : 1;
    final progress = (_position.inMilliseconds / durationMilliseconds).clamp(
      0.0,
      1.0,
    );

    return Scaffold(
      backgroundColor: const Color(0xFF090909),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _coverAccent,
              Color.lerp(_coverAccent, const Color(0xFF090909), 0.82)!,
              const Color(0xFF090909),
            ],
            stops: const [0, 0.48, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 20, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.keyboard_arrow_down,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                    const Spacer(),
                    Column(
                      children: [
                        const Text(
                          'Playing from playlist',
                          style: TextStyle(
                            color: Color(0xFFB3B3B3),
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          widget.library.activePlaylist != null &&
                                  widget.library.activePlaylist!.songs.any(
                                    (item) => item.path == song.path,
                                  )
                              ? widget.library.activePlaylist!.name
                              : widget.library.playlists
                                        .where(
                                          (playlist) => playlist.songs.any(
                                            (item) => item.path == song.path,
                                          ),
                                        )
                                        .map((playlist) => playlist.name)
                                        .firstOrElse(() => 'Novafy') ??
                                    'Novafy',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    const Icon(Icons.more_vert, color: Colors.white),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size.square(
                      math.min(
                        constraints.maxWidth - 48,
                        constraints.maxHeight - 32,
                      ),
                    );

                    return Center(
                      child: GestureDetector(
                        onPanStart: (_) => _onVinylPanStart(DragStartDetails()),
                        onPanUpdate: (details) =>
                            _onVinylPanUpdate(details, size),
                        child: SizedBox(
                          key: _vinylKey,
                          width: size.width,
                          height: size.height,
                          child: AnimatedBuilder(
                            animation: _rotationController,
                            builder: (context, child) {
                              return Transform.rotate(
                                angle: _rotationController.value * 2 * math.pi,
                                child: child,
                              );
                            },
                            child: _VinylDisc(
                              coverPath: hasCover ? song.coverArtPath! : null,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFB3B3B3),
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: widget.library.isLiked(song)
                              ? 'Remove from Liked'
                              : 'Add to Liked',
                          onPressed: () => widget.library.toggleLiked(song),
                          icon: Icon(
                            widget.library.isLiked(song)
                                ? Icons.check_circle
                                : Icons.check_circle_outline,
                            color: const Color(0xFF1ED760),
                            size: 32,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.white,
                        inactiveTrackColor: const Color(0xFF535353),
                        thumbColor: Colors.white,
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: SliderComponentShape.noOverlay,
                      ),
                      child: Slider(
                        value: progress,
                        onChanged: (value) {
                          final target = Duration(
                            milliseconds: (durationMilliseconds * value)
                                .round(),
                          );
                          setState(() => _position = target);
                          widget.library.seek(target);
                        },
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDuration(_position),
                          style: const TextStyle(color: Color(0xFFB3B3B3)),
                        ),
                        Text(
                          _formatDuration(_duration),
                          style: const TextStyle(color: Color(0xFFB3B3B3)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Shuffle',
                          onPressed: widget.library.toggleShuffle,
                          icon: Icon(
                            Icons.shuffle,
                            color: widget.library.shuffleEnabled
                                ? const Color(0xFF1ED760)
                                : Colors.white,
                            size: 30,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Previous',
                          onPressed: widget.library.previous,
                          icon: const Icon(
                            Icons.skip_previous,
                            color: Colors.white,
                            size: 38,
                          ),
                        ),
                        GestureDetector(
                          onTap: widget.library.togglePlayback,
                          child: Container(
                            width: 68,
                            height: 68,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              widget.library.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                              color: Colors.black,
                              size: 40,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next',
                          onPressed: widget.library.next,
                          icon: const Icon(
                            Icons.skip_next,
                            color: Colors.white,
                            size: 38,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Repeat',
                          onPressed: widget.library.toggleRepeat,
                          icon: Icon(
                            Icons.repeat,
                            color: widget.library.repeatEnabled
                                ? const Color(0xFF1ED760)
                                : Colors.white,
                            size: 30,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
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

class _VinylDisc extends StatelessWidget {
  const _VinylDisc({required this.coverPath});

  final String? coverPath;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            Color(0xFF090909),
            Color(0xFF171717),
            Color(0xFF050505),
            Color(0xFF242424),
          ],
          stops: [0.18, 0.30, 0.70, 1],
        ),
        boxShadow: [
          BoxShadow(color: Color(0x66000000), blurRadius: 28, spreadRadius: 4),
        ],
      ),
      child: CustomPaint(
        painter: const _VinylGroovesPainter(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final labelSize =
                math.min(constraints.maxWidth, constraints.maxHeight) * 0.76;
            final path = coverPath;
            final uri = path == null ? null : Uri.tryParse(path);

            return Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: labelSize,
                    height: labelSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF282828),
                      image: path != null
                          ? DecorationImage(
                              image:
                                  uri?.scheme == 'https' ||
                                      uri?.scheme == 'http'
                                  ? NetworkImage(path)
                                  : FileImage(File(path)),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: coverPath == null
                        ? const Icon(
                            Icons.music_note,
                            color: Color(0xFF1ED760),
                            size: 38,
                          )
                        : null,
                  ),
                  if (coverPath != null)
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFF090909),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _VinylGroovesPainter extends CustomPainter {
  const _VinylGroovesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (
      var radius = size.shortestSide * 0.40;
      radius < size.shortestSide * 0.49;
      radius += size.shortestSide * 0.018
    ) {
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VinylGroovesPainter oldDelegate) => false;
}

extension<T> on Iterable<T> {
  T? firstOrElse(T Function() orElse) {
    final iterator = this.iterator;
    if (iterator.moveNext()) return iterator.current;
    return null;
  }
}
