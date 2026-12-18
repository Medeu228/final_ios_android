import 'dart:io';

import 'package:flutter/material.dart';

/// Product photo: a local file (just picked), a network URL, or a placeholder.
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    this.url = '',
    this.file,
    this.size,
    this.borderRadius = 12,
  });

  final String url;
  final File? file;
  final double? size; // null = fill the parent
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        color: scheme.onSurfaceVariant,
        size: size == null ? 48 : size! * 0.45,
      ),
    );

    final cacheWidth = size == null ? null : (size! * 3).round();
    Widget image;
    if (file != null) {
      image = Image.file(
        file!,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        errorBuilder: (context, error, stack) => placeholder,
      );
    } else if (url.isNotEmpty) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : placeholder,
        errorBuilder: (context, error, stack) => placeholder,
      );
    } else {
      image = placeholder;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size ?? double.infinity,
        height: size ?? double.infinity,
        child: image,
      ),
    );
  }
}
