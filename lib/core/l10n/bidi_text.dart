import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../theme/app_tokens.dart';

/// Utilities for mixed Arabic (RTL) and English/Greek/Hebrew (LTR) theological text.
class BidiUtils {
  const BidiUtils._();

  static final RegExp _arabicOrPersianRegex =
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]');

  /// Detects whether a paragraph is predominantly RTL, falling back to [fallbackRtl].
  static bool isParagraphRtl(String text, {bool fallbackRtl = false}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return fallbackRtl;
    if (Bidi.detectRtlDirectionality(trimmed)) return true;
    final rtlMatches = _arabicOrPersianRegex.allMatches(trimmed).length;
    if (rtlMatches == 0) return false;
    return rtlMatches * 3 >= trimmed.length;
  }

  static TextDirection directionFor(String text, {bool fallbackRtl = false}) {
    return isParagraphRtl(text, fallbackRtl: fallbackRtl)
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  /// Extracts canonical scripture or comparative references (e.g. `John 1:1`, `Romans 8:28`, `Quran 3:45`)
  /// so users can tap citation chips directly below AI responses.
  static List<String> extractCitations(String text) {
    final regex = RegExp(
      r'\b((?:[1-3]\s+)?(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|Ruth|Samuel|Kings|Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|Proverbs|Ecclesiastes|Isaiah|Jeremiah|Ezekiel|Daniel|Hosea|Joel|Amos|Matthew|Mark|Luke|John|Acts|Romans|Corinthians|Galatians|Ephesians|Philippians|Colossians|Thessalonians|Timothy|Titus|Philemon|Hebrews|James|Peter|Jude|Revelation|Quran|Surah)\s+\d+:\d+(?:-\d+)?)\b',
      caseSensitive: false,
    );
    final seen = <String>{};
    for (final match in regex.allMatches(text)) {
      final value = match.group(1)?.trim();
      if (value != null && value.isNotEmpty) {
        seen.add(value);
      }
      if (seen.length >= 6) break;
    }
    return seen.toList();
  }
}

/// Paragraph-aware Bidi text widget ensuring mixed Arabic + Latin citations never flip punctuation.
class BidiText extends StatelessWidget {
  const BidiText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.fallbackRtl = false,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool fallbackRtl;

  @override
  Widget build(BuildContext context) {
    final isRtl = BidiUtils.isParagraphRtl(text, fallbackRtl: fallbackRtl);
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    TextStyle resolvedStyle = baseStyle;
    if (isRtl) {
      try {
        resolvedStyle = GoogleFonts.notoNaskhArabic(textStyle: baseStyle);
      } catch (_) {}
    }

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Text(
        text,
        style: resolvedStyle,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

/// Renders AI theological Markdown with per-block RTL/LTR directionality so streaming
/// Arabic paragraphs with inline English/Greek citations stay stable and legible.
class BidiMarkdown extends StatelessWidget {
  const BidiMarkdown({
    super.key,
    required this.data,
    this.fallbackRtl = false,
    this.onTapLink,
  });

  final String data;
  final bool fallbackRtl;
  final void Function(String url)? onTapLink;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final blocks = data
        .split(RegExp(r'\n{2,}'))
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();

    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _MarkdownParagraphBlock(
            block: blocks[i],
            fallbackRtl: fallbackRtl,
            colors: colors,
            onTapLink: onTapLink,
          ),
        ],
      ],
    );
  }
}

class _MarkdownParagraphBlock extends StatelessWidget {
  const _MarkdownParagraphBlock({
    required this.block,
    required this.fallbackRtl,
    required this.colors,
    this.onTapLink,
  });

  final String block;
  final bool fallbackRtl;
  final ElAppColors colors;
  final void Function(String url)? onTapLink;

  @override
  Widget build(BuildContext context) {
    final isRtl = BidiUtils.isParagraphRtl(block, fallbackRtl: fallbackRtl);
    TextStyle bodyStyle = TextStyle(
      fontSize: isRtl ? 16.0 : 15.0,
      height: isRtl ? 1.72 : 1.56,
      color: colors.foreground,
    );
    if (isRtl) {
      try {
        bodyStyle = GoogleFonts.notoNaskhArabic(textStyle: bodyStyle);
      } catch (_) {}
    }

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: MarkdownBody(
        data: block,
        selectable: true,
        onTapLink: (text, href, title) {
          if (href != null && onTapLink != null) {
            onTapLink!(href);
          }
        },
        styleSheet: MarkdownStyleSheet(
          p: bodyStyle,
          h1: bodyStyle.copyWith(fontSize: 21, fontWeight: FontWeight.w800),
          h2: bodyStyle.copyWith(fontSize: 18.5, fontWeight: FontWeight.w700),
          h3: bodyStyle.copyWith(fontSize: 16.5, fontWeight: FontWeight.w700),
          strong: bodyStyle.copyWith(fontWeight: FontWeight.w700),
          em: bodyStyle.copyWith(fontStyle: FontStyle.italic),
          listBullet: bodyStyle.copyWith(color: colors.primaryCyan),
          blockquote: bodyStyle.copyWith(color: colors.mutedForeground),
          blockquoteDecoration: BoxDecoration(
            color: colors.surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border(
              left: isRtl
                  ? BorderSide.none
                  : BorderSide(color: colors.primaryCyan, width: 3.5),
              right: isRtl
                  ? BorderSide(color: colors.primaryCyan, width: 3.5)
                  : BorderSide.none,
            ),
          ),
          blockquotePadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          code: TextStyle(
            fontSize: 13.5,
            backgroundColor: colors.surfaceLow,
            color: colors.primaryCyan,
          ),
          codeblockDecoration: BoxDecoration(
            color: colors.surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
        ),
      ),
    );
  }
}
