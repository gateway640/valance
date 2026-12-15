import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../utils/media_store.dart';

/// Validates that [bytes] decode into a supported raster image (`png`, `jpg`, `webp`, etc.).
Future<bool> isDecodableImageBytes(Uint8List bytes) async {
  if (bytes.isEmpty) return false;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    frame.image.dispose();
    codec.dispose();
    return true;
  } catch (_) {
    return false;
  }
}

/// Displays an image saved via [MediaStore] cleanly across Android, desktop, and Web.
class StoredMediaImage extends StatefulWidget {
  const StoredMediaImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  final String? path;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  State<StoredMediaImage> createState() => _StoredMediaImageState();
}

class _StoredMediaImageState extends State<StoredMediaImage> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StoredMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _load();
    }
  }

  void _load() {
    final p = widget.path;
    _bytesFuture =
        (p == null || p.trim().isEmpty) ? null : MediaStore.readBytes(p);
  }

  @override
  Widget build(BuildContext context) {
    if (_bytesFuture == null) {
      return widget.placeholder ?? const SizedBox.shrink();
    }
    return FutureBuilder<Uint8List?>(
      future: _bytesFuture,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null || bytes.isEmpty) {
          return widget.placeholder ?? const SizedBox.shrink();
        }
        return Image.memory(
          bytes,
          fit: widget.fit,
          errorBuilder: (_, _, _) =>
              widget.placeholder ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

/// Circular avatar backed by [MediaStore] bytes or immediate [previewBytes],
/// guaranteed never to throw an uncaught codec error.
class StoredMediaAvatar extends StatefulWidget {
  const StoredMediaAvatar({
    super.key,
    required this.path,
    required this.radius,
    required this.fallback,
    this.previewBytes,
    this.backgroundColor,
  });

  final String? path;
  final double radius;
  final Widget fallback;
  final Uint8List? previewBytes;
  final Color? backgroundColor;

  @override
  State<StoredMediaAvatar> createState() => _StoredMediaAvatarState();
}

class _StoredMediaAvatarState extends State<StoredMediaAvatar> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StoredMediaAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.previewBytes != widget.previewBytes) {
      _load();
    }
  }

  void _load() {
    if (widget.previewBytes != null && widget.previewBytes!.isNotEmpty) {
      _bytesFuture = null;
      return;
    }
    final p = widget.path;
    _bytesFuture =
        (p == null || p.trim().isEmpty) ? null : MediaStore.readBytes(p);
  }

  Widget _wrapCircle(Widget child) {
    final size = widget.radius * 2;
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor,
      child: ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final direct = widget.previewBytes;
    if (direct != null && direct.isNotEmpty) {
      return _wrapCircle(
        Image.memory(
          direct,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Center(child: widget.fallback),
        ),
      );
    }

    if (_bytesFuture == null) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: widget.backgroundColor,
        child: widget.fallback,
      );
    }

    return FutureBuilder<Uint8List?>(
      future: _bytesFuture,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null || bytes.isEmpty) {
          return CircleAvatar(
            radius: widget.radius,
            backgroundColor: widget.backgroundColor,
            child: widget.fallback,
          );
        }
        return _wrapCircle(
          Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Center(child: widget.fallback),
          ),
        );
      },
    );
  }
}
