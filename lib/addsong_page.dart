import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'music_library.dart';

class AddSongPage extends StatefulWidget {
  const AddSongPage({super.key, required this.library});

  final MusicLibrary library;

  @override
  State<AddSongPage> createState() => _AddSongPageState();
}

class _AddSongPageState extends State<AddSongPage> {
  bool _isImporting = false;

  Future<void> _importSongs() async {
    if (widget.library.cloudStore == null) {
      _showMessage(
        'Log in with a Supabase account to upload music to the cloud.',
      );
      return;
    }
    if (kIsWeb) {
      _showMessage('Cloud uploads from the web build are not supported yet.');
      return;
    }

    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg'],
    );
    if (result.isEmpty) return;

    setState(() => _isImporting = true);
    try {
      var importedCount = 0;

      for (final file in result) {
        if (file.path == null) continue;
        final source = File(file.path!);
        if (!await source.exists()) continue;
        final title = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        await widget.library.uploadSong(
          source,
          title: title.isEmpty ? 'Novafy Song' : title,
          artist: 'Unknown artist',
        );
        importedCount++;
      }

      _showMessage(
        importedCount == 0
            ? 'No supported songs were imported.'
            : '$importedCount song${importedCount == 1 ? '' : 's'} uploaded.',
      );
    } catch (error) {
      _showMessage('Cloud upload failed: $error');
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF282828),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Text(
              'Add Songs',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 160,
                  height: 160,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF1ED760), Color(0xFF14532D)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: const Icon(
                    Icons.add_to_photos,
                    color: Colors.white,
                    size: 72,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Upload music to your cloud',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Choose songs to upload to the shared Novafy catalog.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFB3B3B3)),
                ),
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF181818),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF333333)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.privacy_tip_outlined,
                        color: Color(0xFF1ED760),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Novafy only opens files you select. Audio uploads go directly to the shared Supabase catalog; the app does not make a local music copy.',
                          style: TextStyle(
                            color: Color(0xFFB3B3B3),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _isImporting ? null : _importSongs,
                    icon: _isImporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(Icons.file_upload),
                    label: Text(
                      _isImporting ? 'Uploading...' : 'Upload Songs',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1ED760),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
