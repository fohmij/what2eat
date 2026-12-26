import 'package:flutter/material.dart';

/// Displays text with automatic hyphenated line breaks (`-`) when words
/// exceed the available width on cards.
class HyphenatedText extends StatelessWidget {
  const HyphenatedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.start,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;

  static const _vowels = 'aeiouyäöüAEIOUYÄÖÜ';

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth || constraints.maxWidth <= 0) {
          return Text(
            text,
            style: style,
            maxLines: maxLines,
            overflow: overflow,
            textAlign: textAlign,
          );
        }

        final formatted = formatWithHyphens(
          text: text,
          style: effectiveStyle,
          maxWidth: constraints.maxWidth,
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: maxLines,
        );

        return Text(
          formatted,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
        );
      },
    );
  }

  static String formatWithHyphens({
    required String text,
    required TextStyle style,
    required double maxWidth,
    TextDirection textDirection = TextDirection.ltr,
    TextScaler textScaler = TextScaler.noScaling,
    int? maxLines,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return text;

    double measure(String value) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      return painter.width;
    }

    if (measure(trimmed) <= maxWidth) {
      return trimmed;
    }

    final words = trimmed.split(RegExp(r'\s+'));
    final lines = <String>[];
    var currentLine = '';

    void pushLine(String line) {
      if (line.isNotEmpty) {
        lines.add(line);
      }
    }

    int findSplitIndex(String word, double availableWidth) {
      var maxFit = 0;
      for (var i = 2; i <= word.length - 2; i++) {
        if (measure('${word.substring(0, i)}-') <= availableWidth) {
          maxFit = i;
        } else {
          break;
        }
      }
      if (maxFit < 2) return -1;

      // Prefer breaking after a vowel followed by a consonant (simple German
      // syllable heuristic) close to maxFit for cleaner hyphenation.
      for (var i = maxFit; i >= 2; i--) {
        final prev = word[i - 1];
        final next = word[i];
        final prevIsVowel = _vowels.contains(prev);
        final nextIsVowel = _vowels.contains(next);
        if (prevIsVowel && !nextIsVowel && i >= maxFit - 3) {
          return i;
        }
      }
      return maxFit;
    }

    for (final rawWord in words) {
      var word = rawWord;
      while (word.isNotEmpty) {
        final candidate = currentLine.isEmpty ? word : '$currentLine $word';
        if (measure(candidate) <= maxWidth) {
          currentLine = candidate;
          word = '';
          break;
        }

        // If the word fits on a fresh line and we already have text on the
        // current line, move it cleanly to the next line.
        if (currentLine.isNotEmpty && measure(word) <= maxWidth) {
          pushLine(currentLine);
          currentLine = word;
          word = '';
          break;
        }

        // Try splitting with a hyphen on the current line (if empty or if
        // enough space remains) so long words break cleanly with '-'.
        final prefixSpace = currentLine.isEmpty
            ? maxWidth
            : maxWidth - measure('$currentLine ');
        final splitAt = word.length >= 4 && !word.contains('-')
            ? findSplitIndex(word, prefixSpace)
            : -1;

        if (splitAt >= 2) {
          final part = '${word.substring(0, splitAt)}-';
          currentLine = currentLine.isEmpty ? part : '$currentLine $part';
          pushLine(currentLine);
          currentLine = '';
          word = word.substring(splitAt);
        } else if (currentLine.isNotEmpty) {
          pushLine(currentLine);
          currentLine = '';
        } else {
          // Word cannot be split cleanly; place it as-is and let Text handle it.
          currentLine = word;
          word = '';
        }
      }
    }

    pushLine(currentLine);

    if (maxLines != null && lines.length > maxLines) {
      // Join remaining lines into the last visible line so Flutter's
      // TextOverflow.ellipsis renders "..." cleanly at the end.
      final head = lines.take(maxLines - 1).toList();
      final tail = lines.skip(maxLines - 1).join(' ');
      return [...head, tail].join('\n');
    }

    return lines.join('\n');
  }
}
