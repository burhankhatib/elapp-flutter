import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../l10n/bidi_text.dart';
import '../theme/app_tokens.dart';

/// Unified image renderer supporting:
/// 1. `data:image/...;base64,...` inline Data URIs (used by EL App book covers extracted from PDFs),
///    cached in an in-memory LRU buffer for 60fps scrolling.
/// 2. Absolute `http(s)://` and relative `/...` URLs via [CachedNetworkImage] with safe URI encoding.
class ElMediaImage extends StatelessWidget {
  const ElMediaImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.fallback,
  });

  final String? imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Widget? fallback;

  static const int _maxMemoryCacheEntries = 72;
  static final LinkedHashMap<int, Uint8List> _dataUriCache =
      LinkedHashMap<int, Uint8List>();

  /// Decodes a `data:image/...;base64,...` string into raw image bytes with LRU caching.
  static Uint8List? decodeDataUri(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('data:image/')) return null;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx <= 0 || commaIdx >= trimmed.length - 1) return null;

    final cacheKey = Object.hash(trimmed.length, trimmed.hashCode);
    final existing = _dataUriCache.remove(cacheKey);
    if (existing != null) {
      _dataUriCache[cacheKey] = existing;
      return existing;
    }

    try {
      final payload =
          trimmed.substring(commaIdx + 1).replaceAll(RegExp(r'\s+'), '');
      final bytes = base64Decode(payload);
      if (bytes.isEmpty) return null;
      if (_dataUriCache.length >= _maxMemoryCacheEntries) {
        _dataUriCache.remove(_dataUriCache.keys.first);
      }
      _dataUriCache[cacheKey] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final raw = (imageUrl ?? '').trim();

    Widget buildFallback() {
      return fallback ??
          ColoredBox(
            color: colors.surfaceLow,
            child: Center(
              child: Icon(
                Icons.image_outlined,
                color: colors.primaryCyan,
                size: 28,
              ),
            ),
          );
    }

    Widget child;
    if (raw.isEmpty) {
      child = buildFallback();
    } else if (raw.startsWith('data:image/')) {
      final bytes = decodeDataUri(raw);
      if (bytes == null) {
        child = buildFallback();
      } else {
        child = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => buildFallback(),
        );
      }
    } else {
      final resolved = AppConfig.resolveUrl(raw);
      child = CachedNetworkImage(
        imageUrl: resolved,
        width: width,
        height: height,
        fit: fit,
        placeholder: (_, __) => ColoredBox(
          color: colors.surfaceLow,
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primaryCyan.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => buildFallback(),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: child,
      );
    }
    return child;
  }
}

/// Realistic book cover widget with subtle binding-spine highlight and an elegant
/// title-derived gradient fallback matching `BookCoverCard` on `elapp.ai`.
class ElBookCoverArtwork extends StatelessWidget {
  const ElBookCoverArtwork({
    super.key,
    required this.title,
    this.author,
    this.category,
    this.coverUrl,
    this.pageOrChunkCount,
  });

  final String title;
  final String? author;
  final String? category;
  final String? coverUrl;
  final int? pageOrChunkCount;

  static const List<(Color, Color, Color)> _palettes = [
    (Color(0xFFB45309), Color(0xFF7C2D12), Color(0xFF18181B)),
    (Color(0xFF155E75), Color(0xFF1E3A8A), Color(0xFF12141A)),
    (Color(0xFF065F46), Color(0xFF134E4A), Color(0xFF12141A)),
    (Color(0xFF6B21A8), Color(0xFF312E81), Color(0xFF12141A)),
    (Color(0xFF9F1239), Color(0xFF7F1D1D), Color(0xFF12141A)),
    (Color(0xFF334155), Color(0xFF1E293B), Color(0xFF09090B)),
  ];

  (Color, Color, Color) _paletteFor(String seed) {
    var hash = 0;
    for (var i = 0; i < seed.length; i++) {
      hash = seed.codeUnitAt(i) + ((hash << 5) - hash);
    }
    return _palettes[hash.abs() % _palettes.length];
  }

  @override
  Widget build(BuildContext context) {
    final rawCover = (coverUrl ?? '').trim();

    Widget buildStylizedFallback() {
      final palette = _paletteFor(title);
      final cat = (category ?? '').trim();
      final auth = (author ?? '').trim();
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.$1, palette.$2, palette.$3],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (cat.isNotEmpty)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          cat.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.auto_stories_rounded,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ],
              ),
              const Spacer(),
              BidiText(
                title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.35,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        auth.isNotEmpty ? auth : 'EL App Library',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    if (pageOrChunkCount != null && pageOrChunkCount! > 0)
                      Text(
                        '${pageOrChunkCount}p',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFCD34D),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (rawCover.isNotEmpty)
          ElMediaImage(
            imageUrl: rawCover,
            fit: BoxFit.cover,
            fallback: buildStylizedFallback(),
          )
        else
          buildStylizedFallback(),
        // Subtle realistic book-spine highlight along the left edge
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 9,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.34),
                    Colors.white.withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
