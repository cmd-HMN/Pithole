import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Opens any network or in-memory image fullscreen with pinch/scroll zoom and Save button.
Future<void> showFullscreenImage(
  BuildContext context, {
  required String title,
  String? imageUrl,
  Uint8List? imageBytes,
}) async {
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => _FullscreenImageDialog(
      title: title,
      imageUrl: imageUrl,
      imageBytes: imageBytes,
    ),
  );
}

class _FullscreenImageDialog extends StatefulWidget {
  const _FullscreenImageDialog({required this.title, this.imageUrl, this.imageBytes});
  final String title;
  final String? imageUrl;
  final Uint8List? imageBytes;

  @override
  State<_FullscreenImageDialog> createState() => _FullscreenImageDialogState();
}

class _FullscreenImageDialogState extends State<_FullscreenImageDialog> {
  bool _saving = false;

  Future<void> _saveImage() async {
    setState(() => _saving = true);
    try {
      Uint8List? bytes = widget.imageBytes;
      if (bytes == null && widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
        final resp = await Dio(
          BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 30)),
        ).get<List<int>>(widget.imageUrl!, options: Options(responseType: ResponseType.bytes));
        if (resp.data != null) bytes = Uint8List.fromList(resp.data!);
      }
      if (bytes == null) throw Exception('No image data available to save.');
      if (kIsWeb) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Right-click the image to save on Web.')));
        }
        return;
      }
      final sep = Platform.pathSeparator;
      final home = Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      final downloads = Directory('$home${sep}Downloads');
      if (!downloads.existsSync()) downloads.createSync(recursive: true);
      final safeName = widget.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final outPath = '${downloads.path}${sep}pithole_${safeName}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(outPath).writeAsBytes(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved image to $outPath')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (widget.imageBytes != null) {
      content = Image.memory(widget.imageBytes!, fit: BoxFit.contain);
    } else if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) {
      content = Image.network(
        widget.imageUrl!,
        fit: BoxFit.contain,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : const CircularProgressIndicator(color: Colors.white),
        errorBuilder: (_, __, ___) => const Text('Could not load image', style: TextStyle(color: Colors.white)),
      );
    } else {
      content = const Text('Image not available', style: TextStyle(color: Colors.white));
    }

    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : _saveImage,
                    icon: _saving
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                child: Center(child: content),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
