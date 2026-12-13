import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../theme/app_tokens.dart';
import 'html_content_normalizer.dart';

/// Utilities for mixed Arabic (RTL) and English/Greek/Hebrew (LTR) theological text.
class BidiUtils {
  const BidiUtils._();

  static final RegExp _arabicOrPersianRegex = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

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

  /// Extracts canonical scripture or comparative references (both bracketed citations
  /// like `[يوحنا 1: 1]` / `[John 1:1]` and inline references like `Romans 8:28`, `Quran 3:45`)
  /// so users can tap citation chips directly below AI responses.
  static List<String> extractCitations(String text) {
    final plain = HtmlContentNormalizer.toPlainText(text);
    final seen = <String>{};
    final results = <String>[];

    void addIfUnique(String raw) {
      final clean = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (clean.isEmpty) return;
      final key = clean.toLowerCase();
      if (!seen.contains(key)) {
        seen.add(key);
        results.add(clean);
      }
    }

    // 1. Bracketed citations (e.g. `[John 1:1]`, `[يوحنا 1: 1]`, `[القرآن 3: 45]`)
    final bracketRegex = RegExp(r'\[([^\]\n]{3,42})\](?!\()');
    for (final match in bracketRegex.allMatches(plain)) {
      final inner = match.group(1)?.trim() ?? '';
      if (inner.isEmpty ||
          inner.toUpperCase().startsWith('WORSHIP_') ||
          inner.toUpperCase().startsWith('CHARACTER:') ||
          !RegExp(r'\d').hasMatch(inner)) {
        continue;
      }
      addIfUnique(inner);
      if (results.length >= 6) return results;
    }

    // 2. Inline canonical English / comparative citations
    final inlineRegex = RegExp(
      r'\b((?:[1-3]\s+)?(?:Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|Ruth|Samuel|Kings|Chronicles|Ezra|Nehemiah|Esther|Job|Psalms?|Proverbs|Ecclesiastes|Isaiah|Jeremiah|Ezekiel|Daniel|Hosea|Joel|Amos|Matthew|Mark|Luke|John|Acts|Romans|Corinthians|Galatians|Ephesians|Philippians|Colossians|Thessalonians|Timothy|Titus|Philemon|Hebrews|James|Peter|Jude|Revelation|Quran|Surah)\s+\d+:\d+(?:-\d+)?)\b',
      caseSensitive: false,
    );
    for (final match in inlineRegex.allMatches(plain)) {
      final value = match.group(1);
      if (value != null) {
        addIfUnique(value);
      }
      if (results.length >= 6) break;
    }

    return results;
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
    this.textAlign,
    this.fallbackRtl = false,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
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
        textAlign: textAlign,
      ),
    );
  }
}

/// Renders AI theological responses (both semantic HTML and Markdown, including
/// comparative `<table>` blocks) with per-block RTL/LTR directionality so streaming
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
    final parsed = HtmlContentNormalizer.parseRichContent(data);
    if (parsed.isEmpty) {
      return const SizedBox.shrink();
    }

    final children = <Widget>[];

    for (final segment in parsed.segments) {
      switch (segment) {
        case MarkdownContentSegment(:final markdown):
          final blocks = markdown
              .split(RegExp(r'\n{2,}'))
              .map((b) => b.trim())
              .where((b) => b.isNotEmpty);
          for (final block in blocks) {
            if (children.isNotEmpty) {
              children.add(const SizedBox(height: 10));
            }
            children.add(
              _MarkdownParagraphBlock(
                block: block,
                fallbackRtl: fallbackRtl,
                colors: colors,
                onTapLink: onTapLink,
              ),
            );
          }
        case TableContentSegment(:final headers, :final rows):
          if (children.isNotEmpty) {
            children.add(const SizedBox(height: 12));
          }
          children.add(
            _RichHtmlTableBlock(
              headers: headers,
              rows: rows,
              fallbackRtl: fallbackRtl,
              colors: colors,
            ),
          );
      }
    }

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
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
          h4: bodyStyle.copyWith(fontSize: 15.5, fontWeight: FontWeight.w700),
          strong: bodyStyle.copyWith(fontWeight: FontWeight.w700),
          em: bodyStyle.copyWith(fontStyle: FontStyle.italic),
          a: bodyStyle.copyWith(
            color: colors.primaryCyan,
            decoration: TextDecoration.underline,
            decorationColor: colors.primaryCyan,
          ),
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

/// Renders comparative HTML `<table>` sections natively with clean borders,
/// directional alignment, and horizontal scroll safety on narrow screens.
class _RichHtmlTableBlock extends StatelessWidget {
  const _RichHtmlTableBlock({
    required this.headers,
    required this.rows,
    required this.fallbackRtl,
    required this.colors,
  });

  final List<String> headers;
  final List<List<String>> rows;
  final bool fallbackRtl;
  final ElAppColors colors;

  @override
  Widget build(BuildContext context) {
    final sample = [
      ...headers,
      for (final r in rows) ...r,
    ].join(' ');
    final isRtl = BidiUtils.isParagraphRtl(sample, fallbackRtl: fallbackRtl);
    final colCount = headers.isNotEmpty
        ? headers.length
        : (rows.isNotEmpty ? rows.first.length : 0);
    if (colCount == 0) return const SizedBox.shrink();

    final tableRows = <TableRow>[];

    if (headers.isNotEmpty) {
      tableRows.add(
        TableRow(
          decoration: BoxDecoration(
            color: colors.primaryCyan.withValues(alpha: colors.isDark ? 0.14 : 0.09),
          ),
          children: [
            for (final h in headers)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: BidiText(
                  h,
                  fallbackRtl: isRtl,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.foreground,
                    height: 1.45,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    for (var rIdx = 0; rIdx < rows.length; rIdx++) {
      final row = rows[rIdx];
      tableRows.add(
        TableRow(
          decoration: BoxDecoration(
            color: rIdx.isOdd
                ? colors.surfaceLow.withValues(alpha: 0.55)
                : Colors.transparent,
          ),
          children: [
            for (var cIdx = 0; cIdx < colCount; cIdx++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: BidiText(
                  cIdx < row.length ? row[cIdx] : '',
                  fallbackRtl: isRtl,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: cIdx == 0 && colCount > 2
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: colors.foreground,
                    height: 1.52,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final minTableWidth = colCount <= 2
            ? constraints.maxWidth
            : (colCount * 155.0).clamp(constraints.maxWidth, 920.0);

        return Directionality(
          textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: Container(
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: minTableWidth,
                child: Table(
                  border: TableBorder.symmetric(
                    inside: BorderSide(color: colors.border, width: 0.8),
                  ),
                  defaultVerticalAlignment: TableCellVerticalAlignment.top,
                  children: tableRows,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
