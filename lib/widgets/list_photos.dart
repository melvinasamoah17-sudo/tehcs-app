import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/dash_theme.dart';

/// Photos of a shopping list, from the camera or the gallery, for customers
/// who would rather not type it.
class ListPhotos extends StatefulWidget {
  static const max = 4;
  final List<File> photos;
  final ValueChanged<List<File>> onChanged;
  final bool enabled;
  const ListPhotos(
      {super.key,
      required this.photos,
      required this.onChanged,
      this.enabled = true});

  @override
  State<ListPhotos> createState() => _ListPhotosState();
}

class _ListPhotosState extends State<ListPhotos> {
  String? _message;

  @override
  void initState() {
    super.initState();
    _recover();
  }

  /// Android can close the app while the camera is open; this fetches the
  /// photo that was taken.
  Future<void> _recover() async {
    if (!Platform.isAndroid) return;
    try {
      final lost = await ImagePicker().retrieveLostData();
      _add(lost.files ?? const []);
    } catch (_) {}
  }

  Future<void> _take(bool camera) async {
    FocusScope.of(context).unfocus();
    setState(() => _message = null);
    try {
      final picker = ImagePicker();
      if (camera) {
        final shot = await picker.pickImage(
            source: ImageSource.camera, imageQuality: 75, maxWidth: 1800);
        _add([if (shot != null) shot]);
      } else {
        _add(await picker.pickMultiImage(imageQuality: 75, maxWidth: 1800));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = camera
          ? 'Could not open the camera. Check that TEHCS may use it in your '
              'phone settings.'
          : 'Could not open your photos.');
    }
  }

  void _add(List<XFile> picked) {
    if (!mounted || picked.isEmpty) return;
    final all = [...widget.photos, for (final p in picked) File(p.path)];
    if (all.length > ListPhotos.max) {
      setState(
          () => _message = 'You can send up to ${ListPhotos.max} photos.');
    }
    widget.onChanged(all.take(ListPhotos.max).toList());
  }

  static final _button = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10));

  @override
  Widget build(BuildContext context) {
    final open = widget.enabled && widget.photos.length < ListPhotos.max;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, runSpacing: 8, children: [
        OutlinedButton.icon(
            onPressed: open ? () => _take(true) : null,
            style: _button,
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            label: const Text('Take a photo')),
        OutlinedButton.icon(
            onPressed: open ? () => _take(false) : null,
            style: _button,
            icon: const Icon(Icons.photo_library_outlined, size: 20),
            label: const Text('Upload a photo')),
      ]),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(_message!,
              style: GoogleFonts.inter(fontSize: 13, color: Dash.red)),
        ),
      if (widget.photos.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final (i, p) in widget.photos.indexed)
              Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(p,
                      width: 84,
                      height: 84,
                      cacheWidth: 250,
                      fit: BoxFit.cover,
                      semanticLabel: 'Photo ${i + 1} of your list',
                      errorBuilder: (_, __, ___) => Container(
                          width: 84,
                          height: 84,
                          color: Dash.light,
                          child: Icon(Icons.image_outlined,
                              color: Dash.textMute))),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton.filled(
                    tooltip: 'Remove photo ${i + 1}',
                    style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(32, 32),
                        padding: EdgeInsets.zero),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: widget.enabled
                        ? () => widget
                            .onChanged([...widget.photos]..removeAt(i))
                        : null,
                  ),
                ),
              ]),
          ]),
        ),
    ]);
  }
}
