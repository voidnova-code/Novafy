import 'dart:io';

import 'package:material_ui/material_ui.dart';

class SongArtwork extends StatelessWidget {
  const SongArtwork({
    super.key,
    required this.path,
    required this.width,
    required this.height,
    required this.placeholder,
    this.borderRadius = BorderRadius.zero,
  });

  final String? path;
  final double width;
  final double height;
  final Widget placeholder;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final uri = path == null ? null : Uri.tryParse(path!);
    final isNetworkImage =
        uri != null && (uri.scheme == 'https' || uri.scheme == 'http');

    return ClipRRect(
      borderRadius: borderRadius,
      child: isNetworkImage
          ? Image.network(
              uri.toString(),
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _sizedPlaceholder(),
            )
          : path != null && File(path!).existsSync()
          ? Image.file(
              File(path!),
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _sizedPlaceholder(),
            )
          : _sizedPlaceholder(),
    );
  }

  Widget _sizedPlaceholder() {
    return SizedBox(width: width, height: height, child: placeholder);
  }
}
