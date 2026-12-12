import 'dart:convert';

/// Parses both Vercel AI SDK Data Stream (`0:"..."`) and UI Message SSE (`data: {...}`)
/// chunks emitted by `POST https://elapp.ai/api/chat`.
class SseStreamParser {
  const SseStreamParser._();

  /// Extracts a text delta from a single line of an EL App `/api/chat` stream.
  static String extractTextDelta(String rawLine) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty || trimmed.startsWith('8:') || trimmed.startsWith('e:') || trimmed.startsWith('d:')) {
      return '';
    }

    // Vercel AI SDK Data Stream protocol text token: `0:"Hello"`
    if (trimmed.startsWith('0:')) {
      try {
        final decoded = jsonDecode(trimmed.substring(2));
        return decoded is String ? decoded : '';
      } catch (_) {
        return '';
      }
    }

    final jsonPayload = trimmed.startsWith('data:')
        ? trimmed.substring(5).trim()
        : trimmed;
    if (jsonPayload.isEmpty || jsonPayload == '[DONE]') {
      return '';
    }

    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is String) return decoded;
      if (decoded is Map<String, dynamic>) {
        final type = decoded['type'] as String?;
        // Ignore error/metadata frames unless they carry a text delta
        if (type == 'error') {
          final errText = decoded['errorText'] ?? decoded['message'];
          if (errText is String && errText.isNotEmpty) {
            throw SseStreamException(errText);
          }
          return '';
        }
        final delta = decoded['delta'] ??
            decoded['textDelta'] ??
            (type == 'text-delta' ? decoded['text'] : null);
        return delta is String ? delta : '';
      }
    } on SseStreamException {
      rethrow;
    } catch (_) {
      return '';
    }

    return '';
  }

  /// Processes an accumulated UTF-8 buffer, emitting complete line deltas to [onDelta]
  /// and returning any trailing partial line yet to be newline-terminated.
  static String drainBuffer(
    String buffer,
    void Function(String delta) onDelta, {
    bool flush = false,
  }) {
    final lines = buffer.split('\n');
    final remainder = flush ? '' : (lines.isNotEmpty ? lines.removeLast() : '');

    for (final line in lines) {
      final delta = extractTextDelta(line);
      if (delta.isNotEmpty) {
        onDelta(delta);
      }
    }

    if (flush && remainder.isNotEmpty) {
      final delta = extractTextDelta(remainder);
      if (delta.isNotEmpty) {
        onDelta(delta);
      }
      return '';
    }

    return remainder;
  }
}

class SseStreamException implements Exception {
  const SseStreamException(this.message);
  final String message;

  @override
  String toString() => message;
}
