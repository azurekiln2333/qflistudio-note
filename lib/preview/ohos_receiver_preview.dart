import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../markdown/md_preview.dart';
import '../markdown/md_resource_policy.dart';
import '../markdown/md_snapshot_renderer.dart';

/// Displays the copied project that the Core OHOS receiver has admitted.
class OhosReceiverPreview extends StatefulWidget {
  factory OhosReceiverPreview({
    Key? key,
    required String entry,
    required Map<String, Uint8List> files,
  }) {
    // The OHOS transfer budget includes the entry and every admitted file.
    if (files.length > 64 ||
        files.values.fold<int>(0, (total, file) => total + file.length) >
            256 * 1024) {
      throw const FormatException('Copied project exceeds the receiver budget');
    }
    final source = files[entry];
    if (source == null) {
      throw const FormatException('Copied project has no preview entry');
    }
    return OhosReceiverPreview._(
      key: key,
      entry: entry,
      source: utf8.decode(source),
      resources: {
        for (final file in files.entries)
          if (file.key != entry)
            file.key: Uint8List.fromList(file.value).asUnmodifiableView(),
      },
    );
  }

  const OhosReceiverPreview._({
    super.key,
    required this.entry,
    required this.source,
    required Map<String, Uint8List> resources,
  }) : _resources = resources;

  final String entry;
  final String source;
  final Map<String, Uint8List> _resources;

  @override
  State<OhosReceiverPreview> createState() => _OhosReceiverPreviewState();
}

class _OhosReceiverPreviewState extends State<OhosReceiverPreview> {
  final _images = <String, MemoryImage>{};

  MemoryImage? _image(String src) {
    final inline = MarkdownResourcePolicy.dataImageUrl(src);
    if (inline != null) {
      try {
        return _images.putIfAbsent(
          inline,
          () => MemoryImage(UriData.parse(inline).contentAsBytes()),
        );
      } on FormatException {
        return null;
      }
    }
    final path = MarkdownSnapshotRenderer.projectImagePath(
      entry: widget.entry,
      src: src,
    );
    final bytes = widget._resources[path];
    if (path == null || bytes == null) return null;
    return _images.putIfAbsent(path, () => MemoryImage(bytes));
  }

  Widget _buildImage(String src, String alt, double? width, VoidCallback? link) {
    final provider = _image(src);
    final placeholder = Text(alt.isEmpty ? '图片' : alt);
    if (provider == null) return placeholder;
    final image = Image(
      image: provider,
      width: width != null && width.isFinite && width >= 0 ? width : null,
      semanticLabel: alt.isEmpty ? null : alt,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => placeholder,
    );
    return link == null ? image : GestureDetector(onTap: link, child: image);
  }

  void _releaseImages() {
    for (final image in _images.values) {
      PaintingBinding.instance.imageCache.evict(image);
    }
    _images.clear();
  }

  @override
  void didUpdateWidget(OhosReceiverPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget._resources, widget._resources)) _releaseImages();
  }

  @override
  void dispose() {
    _releaseImages();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.source.trim().isEmpty) {
      return const Center(child: Text('空白文档'));
    }
    return MarkdownPreview(source: widget.source, imageBuilder: _buildImage);
  }
}
