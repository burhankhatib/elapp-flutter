import 'dart:convert';

/// Parses both Vercel AI SDK Data Stream (`0:"..."`) and UI Message SSE (`data: {...}`)
/// chunks emitted by `POST https://elapp.ai/api/chat`, including structured
/// `searchWorshipMusic` tool outputs for live playable music cards in chat.
class SseStreamParser {
  const SseStreamParser._();

  /// Extracts a text delta from a single line of an EL App `/api/chat` stream.
  static String extractTextDelta(String rawLine) {
    final frame = parseLineFrame(rawLine);
    return frame.textDelta;
  }

  /// Extracts either a text delta or a structured `searchWorshipMusic` tool result payload.
  static ({String textDelta, Map<String, dynamic>? worshipToolOutput})
      parseLineFrame(String rawLine) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('8:') ||
        trimmed.startsWith('e:') ||
        trimmed.startsWith('d:')) {
      return (textDelta: '', worshipToolOutput: null);
    }

    // Vercel AI SDK Data Stream protocol text token: `0:"Hello"`
    if (trimmed.startsWith('0:')) {
      try {
        final decoded = jsonDecode(trimmed.substring(2));
        return (
          textDelta: decoded is String ? decoded : '',
          worshipToolOutput: null,
        );
      } catch (_) {
        return (textDelta: '', worshipToolOutput: null);
      }
    }

    // Legacy Vercel Data Stream tool result (`a:{"toolCallId":...,"result":{...}}`)
    if (trimmed.startsWith('a:')) {
      try {
        final decoded = jsonDecode(trimmed.substring(2));
        if (decoded is Map<String, dynamic>) {
          final res = decoded['result'] ?? decoded['output'];
          if (res is Map &&
              res['found'] != false &&
              ((res['songs'] is List && (res['songs'] as List).isNotEmpty) ||
                  (res['albums'] is List &&
                      (res['albums'] as List).isNotEmpty))) {
            return (
              textDelta: '',
              worshipToolOutput: Map<String, dynamic>.from(res),
            );
          }
        }
      } catch (_) {}
      return (textDelta: '', worshipToolOutput: null);
    }

    final jsonPayload = trimmed.startsWith('data:')
        ? trimmed.substring(5).trim()
        : trimmed;
    if (jsonPayload.isEmpty || jsonPayload == '[DONE]') {
      return (textDelta: '', worshipToolOutput: null);
    }

    try {
      final decoded = jsonDecode(jsonPayload);
      if (decoded is String) {
        return (textDelta: decoded, worshipToolOutput: null);
      }
      if (decoded is Map<String, dynamic>) {
        final type = decoded['type'] as String?;
        if (type == 'error') {
          final errText = decoded['errorText'] ?? decoded['message'];
          if (errText is String && errText.isNotEmpty) {
            throw SseStreamException(errText);
          }
          return (textDelta: '', worshipToolOutput: null);
        }

        // AI SDK v5/v6 UI Message Stream tool output (`tool-output-available` / `tool-result`)
        if (type == 'tool-output-available' || type == 'tool-result') {
          final output = decoded['output'] ?? decoded['result'];
          if (output is Map &&
              output['found'] != false &&
              ((output['songs'] is List &&
                      (output['songs'] as List).isNotEmpty) ||
                  (output['albums'] is List &&
                      (output['albums'] as List).isNotEmpty))) {
            return (
              textDelta: '',
              worshipToolOutput: Map<String, dynamic>.from(output),
            );
          }
          return (textDelta: '', worshipToolOutput: null);
        }

        final delta = decoded['delta'] ??
            decoded['textDelta'] ??
            (type == 'text-delta' ? decoded['text'] : null);
        return (
          textDelta: delta is String ? delta : '',
          worshipToolOutput: null,
        );
      }
    } on SseStreamException {
      rethrow;
    } catch (_) {
      return (textDelta: '', worshipToolOutput: null);
    }

    return (textDelta: '', worshipToolOutput: null);
  }

  /// Processes an accumulated UTF-8 buffer, emitting complete line deltas to [onDelta]
  /// (and any `searchWorshipMusic` tool payloads to [onWorshipToolOutput]) while returning
  /// any trailing partial line yet to be newline-terminated.
  static String drainBuffer(
    String buffer,
    void Function(String delta) onDelta, {
    void Function(Map<String, dynamic> worshipOutput)? onWorshipToolOutput,
    bool flush = false,
  }) {
    final lines = buffer.split('\n');
    final remainder = flush ? '' : (lines.isNotEmpty ? lines.removeLast() : '');

    for (final line in lines) {
      final parsed = parseLineFrame(line);
      if (parsed.textDelta.isNotEmpty) {
        onDelta(parsed.textDelta);
      }
      if (parsed.worshipToolOutput != null && onWorshipToolOutput != null) {
        onWorshipToolOutput(parsed.worshipToolOutput!);
      }
    }

    if (flush && remainder.isNotEmpty) {
      final parsed = parseLineFrame(remainder);
      if (parsed.textDelta.isNotEmpty) {
        onDelta(parsed.textDelta);
      }
      if (parsed.worshipToolOutput != null && onWorshipToolOutput != null) {
        onWorshipToolOutput(parsed.worshipToolOutput!);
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
