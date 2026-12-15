import 'dart:math' as math;

/// Parsed segment of a rich AI or article response (either Markdown prose/lists/headings
/// or a structured comparative table).
sealed class RichContentSegment {
  const RichContentSegment();
}

class MarkdownContentSegment extends RichContentSegment {
  const MarkdownContentSegment(this.markdown);
  final String markdown;
}

class TableContentSegment extends RichContentSegment {
  const TableContentSegment({
    required this.headers,
    required this.rows,
  });

  final List<String> headers;
  final List<List<String>> rows;
}

/// Complete result of normalizing an AI response that may contain semantic HTML,
/// comparative `<table>` blocks, and `<div class="suggested-questions">` follow-ups.
class NormalizedRichContent {
  const NormalizedRichContent({
    required this.segments,
    required this.suggestedQuestions,
    this.suggestedHeader,
  });

  final List<RichContentSegment> segments;
  final List<String> suggestedQuestions;
  final String? suggestedHeader;

  bool get isEmpty =>
      segments.every(
        (s) => switch (s) {
          MarkdownContentSegment(:final markdown) => markdown.trim().isEmpty,
          TableContentSegment(:final headers, :final rows) =>
            headers.isEmpty && rows.isEmpty,
        },
      );
}

/// Converts EL App's semantic HTML responses (`<h2>`, `<p>`, `<strong>`, `<ul>`,
/// `<blockquote>`, `<table>`, `<div class="suggested-questions">`) into:
/// 1. Native Flutter Markdown + Table segments (`parseRichContent`) so `flutter_markdown_plus`
///    renders 100% of responses visibly during streaming and after completion.
/// 2. Clean, tag-free human-readable plain text (`toPlainText`, `buildAiShareText`) for
///    Share sheets, Clipboard Copy, and Edge-TTS speech synthesis.
class HtmlContentNormalizer {
  const HtmlContentNormalizer._();

  static final RegExp _customEmbedRegex = RegExp(
    r'\[(?:WORSHIP_SONG|WORSHIP_CATALOG|CHARACTER|worship-songs?):[^\]]*\]',
    caseSensitive: false,
  );

  static final RegExp _worshipSongTokensRegex = RegExp(
    r'\[worship-songs?:([a-zA-Z0-9_,-]+)\]',
    caseSensitive: false,
  );

  /// Extracts deduplicated worship song UUIDs from `[worship-songs:id1,id2,...]`
  /// or `[worship-song:id]` tokens embedded in saved assistant messages.
  static List<String> extractWorshipSongIds(String raw) {
    if (!raw.contains('[worship-song')) return const [];
    final seen = <String>{};
    final ordered = <String>[];
    for (final m in _worshipSongTokensRegex.allMatches(raw)) {
      final group = m.group(1) ?? '';
      for (final token in group.split(',')) {
        final clean = token.trim();
        if (clean.isNotEmpty && seen.add(clean)) {
          ordered.add(clean);
        }
      }
    }
    return ordered;
  }

  static final RegExp _scriptOrStyleRegex = RegExp(
    r'<(script|style)\b[^>]*>[\s\S]*?</\1>',
    caseSensitive: false,
  );

  static final RegExp _suggestedDivCompleteRegex = RegExp(
    r'<div\b[^>]*class(?:Name)?\s*=\s*["\x27][^"\x27]*suggested-questions[^"\x27]*["\x27][^>]*>([\s\S]*?)</div>',
    caseSensitive: false,
  );

  static final RegExp _suggestedDivPartialTailRegex = RegExp(
    r'<div\b[^>]*class(?:Name)?\s*=\s*["\x27][^"\x27]*suggested-questions[\s\S]*$',
    caseSensitive: false,
  );

  static final RegExp _questionAnchorRegex = RegExp(
    r'<a\b[^>]*(?:data-question\s*=\s*["\x27]true["\x27]|messageButton)[^>]*>([\s\S]*?)</a>',
    caseSensitive: false,
  );

  static final RegExp _trailingIncompleteTagRegex = RegExp(r'<[^>]*$');

  static final RegExp _tableBlockRegex = RegExp(
    r'<table\b[^>]*>([\s\S]*?)(?:</table>|$)',
    caseSensitive: false,
  );

  /// Parses raw HTML/Markdown text into ordered Markdown + Table segments and extracts
  /// clickable follow-up questions.
  static NormalizedRichContent parseRichContent(String raw) {
    if (raw.trim().isEmpty) {
      return const NormalizedRichContent(
        segments: [],
        suggestedQuestions: [],
      );
    }

    var working = raw
        .replaceAll('\r\n', '\n')
        .replaceAll(_customEmbedRegex, '')
        .replaceAll(_scriptOrStyleRegex, '');

    final suggestedQuestions = <String>[];
    String? suggestedHeader;

    // 1. Extract completed `<div class="suggested-questions">...</div>` blocks
    working = working.replaceAllMapped(_suggestedDivCompleteRegex, (match) {
      final inner = match.group(1) ?? '';
      final hMatch = RegExp(
        r'<h[1-6]\b[^>]*>([\s\S]*?)</h[1-6]>',
        caseSensitive: false,
      ).firstMatch(inner);
      if (hMatch != null) {
        final headerText = _stripAllTagsAndDecode(hMatch.group(1) ?? '').trim();
        if (headerText.isNotEmpty) suggestedHeader = headerText;
      }
      for (final qMatch in _questionAnchorRegex.allMatches(inner)) {
        final q = _stripAllTagsAndDecode(qMatch.group(1) ?? '').trim();
        if (q.isNotEmpty && !suggestedQuestions.contains(q)) {
          suggestedQuestions.add(q);
        }
      }
      return '';
    });

    // Strip partial `<div class="suggested-questions"...` while still streaming
    working = working.replaceAll(_suggestedDivPartialTailRegex, '');

    // Also extract any standalone `<a data-question="true">...</a>` outside the wrapper
    working = working.replaceAllMapped(_questionAnchorRegex, (match) {
      final q = _stripAllTagsAndDecode(match.group(1) ?? '').trim();
      if (q.isNotEmpty && !suggestedQuestions.contains(q)) {
        suggestedQuestions.add(q);
      }
      return '';
    });

    // Strip trailing half-streamed HTML tag (e.g. `<strong` or `<a href="...`)
    working = working.replaceAll(_trailingIncompleteTagRegex, '');

    // 2. Split around `<table>...</table>` blocks so tables render as native Flutter widgets
    final segments = <RichContentSegment>[];
    var cursor = 0;

    for (final match in _tableBlockRegex.allMatches(working)) {
      if (match.start > cursor) {
        final beforeMd = _htmlFragmentToMarkdown(
          working.substring(cursor, match.start),
        );
        if (beforeMd.isNotEmpty) {
          segments.add(MarkdownContentSegment(beforeMd));
        }
      }

      final tableInner = match.group(1) ?? '';
      final parsedTable = _parseHtmlTable(tableInner);
      if (parsedTable != null) {
        segments.add(parsedTable);
      }
      cursor = match.end;
    }

    if (cursor < working.length) {
      final tailMd = _htmlFragmentToMarkdown(working.substring(cursor));
      if (tailMd.isNotEmpty) {
        segments.add(MarkdownContentSegment(tailMd));
      }
    }

    return NormalizedRichContent(
      segments: segments,
      suggestedQuestions: suggestedQuestions,
      suggestedHeader: suggestedHeader,
    );
  }

  /// Converts a non-table HTML/Markdown string into clean CommonMark Markdown.
  static String toMarkdown(String raw) {
    final parsed = parseRichContent(raw);
    final buffer = StringBuffer();
    for (final seg in parsed.segments) {
      switch (seg) {
        case MarkdownContentSegment(:final markdown):
          if (buffer.isNotEmpty) buffer.write('\n\n');
          buffer.write(markdown);
        case TableContentSegment(:final headers, :final rows):
          if (buffer.isNotEmpty) buffer.write('\n\n');
          if (headers.isNotEmpty) {
            buffer.writeln(headers.map((h) => '**$h**').join(' — '));
          }
          for (final row in rows) {
            buffer.writeln('- ${row.join(' — ')}');
          }
      }
    }
    return buffer.toString().trim();
  }

  /// Converts raw HTML or Markdown into clean, structured plain text with zero HTML tags
  /// or Markdown syntax symbols — ideal for Copy, Share, and TTS voice synthesis.
  static String toPlainText(String raw) {
    if (raw.trim().isEmpty) return '';

    var working = raw
        .replaceAll('\r\n', '\n')
        .replaceAll(_customEmbedRegex, '')
        .replaceAll(_scriptOrStyleRegex, '')
        .replaceAll(_suggestedDivCompleteRegex, '')
        .replaceAll(_suggestedDivPartialTailRegex, '')
        .replaceAll(_questionAnchorRegex, '')
        .replaceAll(_trailingIncompleteTagRegex, '');

    // Format HTML tables cleanly into readable plain-text lines
    working = working.replaceAllMapped(_tableBlockRegex, (match) {
      final table = _parseHtmlTable(match.group(1) ?? '');
      if (table == null) return '';
      final buf = StringBuffer('\n\n');
      for (final row in table.rows) {
        if (table.headers.isNotEmpty && table.headers.length == row.length) {
          final pairs = <String>[];
          for (var i = 0; i < row.length; i++) {
            final h = table.headers[i].trim();
            final cell = row[i].trim();
            if (cell.isEmpty) continue;
            pairs.add(h.isNotEmpty ? '$h: $cell' : cell);
          }
          if (pairs.isNotEmpty) {
            buf.writeln('• ${pairs.join(' | ')}');
          }
        } else {
          final nonEmpty = row.where((c) => c.trim().isNotEmpty).toList();
          if (nonEmpty.isNotEmpty) {
            buf.writeln('• ${nonEmpty.join(' — ')}');
          }
        }
      }
      buf.write('\n');
      return buf.toString();
    });

    // Ordered lists: `<ol>...</ol>` -> numbered lines
    working = working.replaceAllMapped(
      RegExp(r'<ol\b[^>]*>([\s\S]*?)</ol>', caseSensitive: false),
      (m) {
        var index = 0;
        final inner = (m.group(1) ?? '').replaceAllMapped(
          RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false),
          (li) {
            index++;
            final itemText = _collapseSingleLinePlain(li.group(1) ?? '');
            return itemText.isEmpty ? '' : '\n$index. $itemText';
          },
        );
        return '\n$inner\n\n';
      },
    );

    // Unordered / remaining list items: `<li>...</li>` -> bullet lines
    working = working.replaceAllMapped(
      RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false),
      (li) {
        final itemText = _collapseSingleLinePlain(li.group(1) ?? '');
        return itemText.isEmpty ? '' : '\n• $itemText';
      },
    );
    working = working.replaceAll(
      RegExp(r'<li\b[^>]*>', caseSensitive: false),
      '\n• ',
    );

    // Blockquotes -> quoted paragraphs
    working = working.replaceAllMapped(
      RegExp(
        r'<blockquote\b[^>]*>([\s\S]*?)</blockquote>',
        caseSensitive: false,
      ),
      (m) {
        final quote = _stripAllTagsAndDecode(m.group(1) ?? '').trim();
        return quote.isEmpty ? '' : '\n\n«$quote»\n\n';
      },
    );

    // Headings & paragraphs -> clean paragraph breaks
    working = working.replaceAll(
      RegExp(r'<br\s*/?>', caseSensitive: false),
      '\n',
    );
    working = working.replaceAll(
      RegExp(r'<hr\s*/?>', caseSensitive: false),
      '\n\n',
    );
    working = working.replaceAll(
      RegExp(
        r'</?(?:h[1-6]|p|div|section|article|ul|ol|tr)\b[^>]*>',
        caseSensitive: false,
      ),
      '\n\n',
    );

    // Strip all remaining HTML tags & decode HTML entities
    working = _stripAllTagsAndDecode(working);

    // Also clean any Markdown formatting if the input was Markdown
    working = working
        .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
        .replaceAllMapped(
          RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)'),
          (m) => '${m.group(1)} (${m.group(2)})',
        )
        .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'__([^_]+)__'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '');

    // Normalize line whitespace and consecutive blank lines
    final cleanedLines = working
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim())
        .toList();

    return cleanedLines
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Formats a clean, well-structured share message for an AI answer (zero HTML tags).
  static String buildAiShareText({
    required String rawAnswer,
    String? userQuestion,
    required bool isArabic,
  }) {
    final cleanAnswer = toPlainText(rawAnswer);
    if (cleanAnswer.isEmpty) return '';

    final cleanQuestion =
        userQuestion != null ? toPlainText(userQuestion) : '';
    final buffer = StringBuffer();

    if (cleanQuestion.isNotEmpty) {
      final prefix = isArabic ? 'السؤال' : 'Question';
      buffer.writeln('$prefix: $cleanQuestion');
      buffer.writeln();
    }

    buffer.writeln(cleanAnswer);
    buffer.writeln();
    buffer.write(
      isArabic
          ? '— ال أپ • EL App\nhttps://elapp.ai'
          : '— EL App\nhttps://elapp.ai',
    );

    return buffer.toString().trim();
  }

  // ---------------------------------------------------------------------------
  // Internal HTML -> CommonMark & Table Helpers
  // ---------------------------------------------------------------------------

  static TableContentSegment? _parseHtmlTable(String tableInner) {
    final rowMatches = RegExp(
      r'<tr\b[^>]*>([\s\S]*?)(?:</tr>|$)',
      caseSensitive: false,
    ).allMatches(tableInner);

    var headers = <String>[];
    final rows = <List<String>>[];

    for (final rMatch in rowMatches) {
      final rowHtml = rMatch.group(1) ?? '';
      final thMatches = RegExp(
        r'<th\b[^>]*>([\s\S]*?)</th>',
        caseSensitive: false,
      ).allMatches(rowHtml).toList();
      if (thMatches.isNotEmpty && headers.isEmpty && rows.isEmpty) {
        headers = thMatches
            .map((c) => _collapseCellText(c.group(1) ?? ''))
            .toList();
        continue;
      }

      final cellMatches = RegExp(
        r'<t[dh]\b[^>]*>([\s\S]*?)</t[dh]>',
        caseSensitive: false,
      ).allMatches(rowHtml).toList();
      if (cellMatches.isEmpty) continue;

      final cells = cellMatches
          .map((c) => _collapseCellText(c.group(1) ?? ''))
          .toList();
      if (cells.any((c) => c.isNotEmpty)) {
        rows.add(cells);
      }
    }

    if (headers.isEmpty && rows.isEmpty) return null;

    // Normalize column count across headers and rows
    var colCount = headers.length;
    for (final r in rows) {
      colCount = math.max(colCount, r.length);
    }
    if (colCount == 0) return null;

    final normalizedHeaders = headers.isEmpty
        ? const <String>[]
        : List<String>.generate(
            colCount,
            (i) => i < headers.length ? headers[i] : '',
          );
    final normalizedRows = rows
        .map(
          (r) => List<String>.generate(
            colCount,
            (i) => i < r.length ? r[i] : '',
          ),
        )
        .toList();

    return TableContentSegment(
      headers: normalizedHeaders,
      rows: normalizedRows,
    );
  }

  static String _collapseCellText(String cellHtml) {
    var s = cellHtml
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '• ')
        .replaceAll(RegExp(r'</li>', caseSensitive: false), '\n');
    s = _stripAllTagsAndDecode(s);
    return s
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .join('\n');
  }

  static String _collapseSingleLinePlain(String html) {
    final s = html.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ');
    return _stripAllTagsAndDecode(s).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _htmlFragmentToMarkdown(String fragment) {
    if (fragment.trim().isEmpty) return '';
    if (!fragment.contains('<') && !fragment.contains('&')) {
      return fragment.trim();
    }

    var s = fragment;

    // 1. Anchors: `<a href="url">label</a>` -> `[label](url)`
    s = s.replaceAllMapped(
      RegExp(
        r'<a\b[^>]*href\s*=\s*["\x27]([^"\x27]+)["\x27][^>]*>([\s\S]*?)</a>',
        caseSensitive: false,
      ),
      (m) {
        final url = decodeHtmlEntities((m.group(1) ?? '').trim());
        final label = _inlineHtmlToMarkdown(m.group(2) ?? '').trim();
        if (url.isEmpty) return label;
        return '[${label.isEmpty ? url : label}]($url)';
      },
    );

    // 2. Inline emphasis (`<strong>`, `<b>`, `<em>`, `<i>`, `<code>`)
    s = _applyInlineEmphasisToMarkdown(s);

    // 3. Ordered lists (`<ol>...</ol>`)
    for (var pass = 0; pass < 2; pass++) {
      s = s.replaceAllMapped(
        RegExp(r'<ol\b[^>]*>([\s\S]*?)</ol>', caseSensitive: false),
        (m) {
          var idx = 0;
          final items = (m.group(1) ?? '').replaceAllMapped(
            RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false),
            (li) {
              idx++;
              final text = _collapseListItemMarkdown(li.group(1) ?? '');
              return text.isEmpty ? '' : '\n$idx. $text';
            },
          );
          return '\n\n$items\n\n';
        },
      );

      s = s.replaceAllMapped(
        RegExp(r'<ul\b[^>]*>([\s\S]*?)</ul>', caseSensitive: false),
        (m) {
          final items = (m.group(1) ?? '').replaceAllMapped(
            RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false),
            (li) {
              final text = _collapseListItemMarkdown(li.group(1) ?? '');
              return text.isEmpty ? '' : '\n- $text';
            },
          );
          return '\n\n$items\n\n';
        },
      );
    }

    // Handle streaming/unclosed `<li>` items
    s = s.replaceAllMapped(
      RegExp(r'<li\b[^>]*>([\s\S]*?)</li>', caseSensitive: false),
      (li) {
        final text = _collapseListItemMarkdown(li.group(1) ?? '');
        return text.isEmpty ? '' : '\n- $text';
      },
    );
    s = s.replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n- ');
    s = s.replaceAll(RegExp(r'</(?:ul|ol|li)>', caseSensitive: false), '\n');

    // 4. Blockquotes (`<blockquote>...</blockquote>` + unclosed streaming tail)
    s = s.replaceAllMapped(
      RegExp(
        r'<blockquote\b[^>]*>([\s\S]*?)(?:</blockquote>|$)',
        caseSensitive: false,
      ),
      (m) {
        final inner = _stripRemainingTagsToMarkdownLines(m.group(1) ?? '');
        if (inner.isEmpty) return '';
        final quoted = inner
            .split('\n')
            .map((line) => line.trim().isEmpty ? '>' : '> ${line.trim()}')
            .join('\n');
        return '\n\n$quoted\n\n';
      },
    );

    // 5. Headings (`<h1>`..`<h6>`) — support both closed and live-streaming open tags
    for (var level = 1; level <= 6; level++) {
      final hashes = '#' * math.min(level, 4);
      s = s.replaceAllMapped(
        RegExp('<h$level\\b[^>]*>([\\s\\S]*?)</h$level>', caseSensitive: false),
        (m) {
          final headingText = _stripAllTagsAndDecode(m.group(1) ?? '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          return headingText.isEmpty ? '' : '\n\n$hashes $headingText\n\n';
        },
      );
      s = s.replaceAll(
        RegExp('<h$level\\b[^>]*>', caseSensitive: false),
        '\n\n$hashes ',
      );
      s = s.replaceAll(
        RegExp('</h$level>', caseSensitive: false),
        '\n\n',
      );
    }

    // 6. Line breaks, horizontal rules, and block boundaries
    s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '  \n');
    s = s.replaceAll(RegExp(r'<hr\s*/?>', caseSensitive: false), '\n\n---\n\n');
    s = s.replaceAll(
      RegExp(
        r'</?(?:p|div|section|article|header|footer)\b[^>]*>',
        caseSensitive: false,
      ),
      '\n\n',
    );

    // 7. Strip any remaining inline/unknown tags and decode HTML entities
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = decodeHtmlEntities(s);

    // Normalize spacing while preserving Markdown line breaks
    final lines = s.split('\n').map((line) {
      final hasHardBreak = line.endsWith('  ');
      final trimmed = line.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
      return hasHardBreak && trimmed.isNotEmpty ? '$trimmed  ' : trimmed;
    }).toList();

    return lines
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _inlineHtmlToMarkdown(String html) {
    final withEmphasis = _applyInlineEmphasisToMarkdown(html);
    return decodeHtmlEntities(withEmphasis.replaceAll(RegExp(r'<[^>]+>'), ''));
  }

  static String _applyInlineEmphasisToMarkdown(String input) {
    var s = input;

    // Code spans
    s = s.replaceAllMapped(
      RegExp(r'<code\b[^>]*>([\s\S]*?)</code>', caseSensitive: false),
      (m) {
        final inner = _stripAllTagsAndDecode(m.group(1) ?? '').trim();
        return inner.isEmpty ? '' : '`$inner`';
      },
    );

    // Strong / Bold (`<strong>...</strong>`, `<b>...</b>`)
    s = s.replaceAllMapped(
      RegExp(
        r'<(strong|b)\b[^>]*>([\s\S]*?)</\1>',
        caseSensitive: false,
      ),
      (m) => _wrapMarkdownDelimiter(m.group(2) ?? '', '**'),
    );

    // Unclosed streaming `<strong>` at the tail of the stream
    s = s.replaceAllMapped(
      RegExp(r'<(?:strong|b)\b[^>]*>([^<]+)$', caseSensitive: false),
      (m) => _wrapMarkdownDelimiter(m.group(1) ?? '', '**'),
    );

    // Emphasis / Italic (`<em>...</em>`, `<i>...</i>`)
    s = s.replaceAllMapped(
      RegExp(
        r'<(em|i)\b[^>]*>([\s\S]*?)</\1>',
        caseSensitive: false,
      ),
      (m) => _wrapMarkdownDelimiter(m.group(2) ?? '', '*'),
    );

    return s;
  }

  /// Wraps [rawInner] in [delim] (`**` or `*`), keeping leading/trailing whitespace
  /// outside the delimiters so CommonMark flanking rules always parse emphasis accurately
  /// across Arabic and Latin punctuation.
  static String _wrapMarkdownDelimiter(String rawInner, String delim) {
    final cleaned = rawInner
        .replaceAll(RegExp(r'</?p\b[^>]*>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ');
    final leadingMatch = RegExp(r'^\s+').firstMatch(cleaned);
    final trailingMatch = RegExp(r'\s+$').firstMatch(cleaned);
    final leading = leadingMatch?.group(0) ?? '';
    final trailing = trailingMatch?.group(0) ?? '';
    final core = cleaned.trim();
    if (core.isEmpty) return leading;
    return '$leading$delim$core$delim$trailing';
  }

  static String _collapseListItemMarkdown(String itemHtml) {
    var s = itemHtml
        .replaceAll(RegExp(r'</?p\b[^>]*>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = decodeHtmlEntities(s);
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _stripRemainingTagsToMarkdownLines(String html) {
    var s = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<p\b[^>]*>', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    return decodeHtmlEntities(s).trim();
  }

  static String _stripAllTagsAndDecode(String html) {
    return decodeHtmlEntities(html.replaceAll(RegExp(r'<[^>]+>'), ''));
  }

  /// Decodes common named and numeric (`&#123;`, `&#x1F...;`) HTML entities.
  static String decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;

    const named = <String, String>{
      '&nbsp;': ' ',
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&#39;': "'",
      '&apos;': "'",
      '&laquo;': '«',
      '&raquo;': '»',
      '&ldquo;': '“',
      '&rdquo;': '”',
      '&lsquo;': '‘',
      '&rsquo;': '’',
      '&ndash;': '–',
      '&mdash;': '—',
      '&hellip;': '…',
      '&bull;': '•',
      '&middot;': '·',
      '&copy;': '©',
      '&reg;': '®',
      '&trade;': '™',
    };

    var out = input;
    named.forEach((entity, char) {
      out = out.replaceAll(entity, char);
    });

    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });

    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '', radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
      return String.fromCharCode(code);
    });

    return out;
  }
}
