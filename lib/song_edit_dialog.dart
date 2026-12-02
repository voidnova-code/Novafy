import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'music_library.dart';

class SongEditDialog {
  static Future<Song?> show(
    BuildContext context,
    MusicLibrary library,
    Song song,
  ) async {
    final titleController = TextEditingController(text: song.title);
    final artistController = TextEditingController(text: song.artist);
    String? selectedCoverPath = song.coverArtPath;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> selectCover() async {
              final picked = await FilePicker.pickFiles(
                type: FileType.custom,
                allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
              );
              if (picked.isEmpty || picked.first.path == null) return;
              setState(() => selectedCoverPath = picked.first.path);
            }

            return AlertDialog(
              backgroundColor: const Color(0xFF282828),
              title: const Text(
                'Edit song',
                style: TextStyle(color: Colors.white),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: selectCover,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          color: const Color(0xFF181818),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF535353)),
                          image: _hasCover(selectedCoverPath)
                              ? DecorationImage(
                                  image: _coverImage(selectedCoverPath!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: !_hasCover(selectedCoverPath)
                            ? const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    color: Color(0xFF1ED760),
                                    size: 38,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Cover art',
                                    style: TextStyle(color: Color(0xFFB3B3B3)),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        labelStyle: TextStyle(color: Color(0xFFB3B3B3)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: artistController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Artist name',
                        labelStyle: TextStyle(color: Color(0xFFB3B3B3)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1ED760),
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != true) {
      titleController.dispose();
      artistController.dispose();
      return null;
    }

    try {
      await library.updateSong(
        song,
        titleController.text,
        artistController.text,
        coverArtPath: selectedCoverPath,
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update "${song.title}": $error'),
            backgroundColor: const Color(0xFF282828),
          ),
        );
      }
      return null;
    } finally {
      titleController.dispose();
      artistController.dispose();
    }
    return library.songs.firstWhere(
      (item) => item.path == song.path,
      orElse: () => song,
    );
  }

  static bool _hasCover(String? path) {
    if (path == null) return false;
    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      return true;
    }
    return File(path).existsSync();
  }

  static ImageProvider _coverImage(String path) {
    final uri = Uri.tryParse(path);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      return NetworkImage(path);
    }
    return FileImage(File(path));
  }
}
