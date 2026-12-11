import '../../domain/models/caption_sentence.dart';
import '../../domain/models/caption_word.dart';

class RawSubtitleSegment {
  final int fromMs;
  final int toMs;
  final String text;
  final double confidence;

  RawSubtitleSegment({
    required this.fromMs,
    required this.toMs,
    required this.text,
    this.confidence = 1.0,
  });
}

class WordAlignmentEngine {
  /// Transforms raw Whisper segments into structured CaptionSentence and CaptionWord entities.
  static List<CaptionSentence> alignAndGroupSegments(
    List<RawSubtitleSegment> rawSegments, {
    int maxWordsPerSentence = 4,
    int maxSilenceGapMs = 280,
  }) {
    if (rawSegments.isEmpty) return [];

    final List<CaptionWord> allWords = [];
    int wordCounter = 0;

    for (final seg in rawSegments) {
      final cleanText = seg.text.trim();
      if (cleanText.isEmpty) continue;

      final wordsInSeg = cleanText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (wordsInSeg.isEmpty) continue;

      if (wordsInSeg.length == 1) {
        // Direct word-level segment from Whisper
        allWords.add(CaptionWord(
          id: 'w_${wordCounter++}',
          text: wordsInSeg.first,
          startMs: seg.fromMs,
          endMs: seg.toMs > seg.fromMs ? seg.toMs : seg.fromMs + 300,
          confidence: seg.confidence,
        ));
      } else {
        // Multi-word phrase segment: Interpolate word boundaries proportionally
        final segDuration = seg.toMs - seg.fromMs;
        final totalChars = wordsInSeg.fold<int>(0, (sum, w) => sum + w.length);
        int currentWordStart = seg.fromMs;

        for (int i = 0; i < wordsInSeg.length; i++) {
          final word = wordsInSeg[i];
          final charRatio = totalChars > 0 ? word.length / totalChars : 1.0 / wordsInSeg.length;
          final wordDuration = (segDuration * charRatio).round().clamp(100, segDuration);
          final wordEnd = (i == wordsInSeg.length - 1)
              ? seg.toMs
              : (currentWordStart + wordDuration);

          allWords.add(CaptionWord(
            id: 'w_${wordCounter++}',
            text: word,
            startMs: currentWordStart,
            endMs: wordEnd > currentWordStart ? wordEnd : currentWordStart + 150,
            confidence: seg.confidence,
          ));

          currentWordStart = wordEnd;
        }
      }
    }

    if (allWords.isEmpty) return [];

    // Group words into natural sentence cards (by punctuation, pause, or max word limit)
    final List<CaptionSentence> sentences = [];
    List<CaptionWord> currentSentenceWords = [];
    int sentenceCounter = 0;

    for (int i = 0; i < allWords.length; i++) {
      final word = allWords[i];
      currentSentenceWords.add(word);

      final isLastWord = (i == allWords.length - 1);
      final hasPunctuation = word.text.endsWith('.') ||
          word.text.endsWith('!') ||
          word.text.endsWith('?') ||
          word.text.endsWith(';') ||
          word.text.endsWith('\n');

      bool hasSilenceGap = false;
      if (!isLastWord) {
        final nextWord = allWords[i + 1];
        if (nextWord.startMs - word.endMs >= maxSilenceGapMs) {
          hasSilenceGap = true;
        }
      }

      final reachedMaxWords = currentSentenceWords.length >= maxWordsPerSentence;

      if (hasPunctuation || hasSilenceGap || reachedMaxWords || isLastWord) {
        sentences.add(CaptionSentence(
          id: 'sent_${sentenceCounter++}',
          words: List<CaptionWord>.from(currentSentenceWords),
        ));
        currentSentenceWords.clear();
      }
    }

    return sentences;
  }

  /// Dynamically regroups caption words to match the desired lines-per-subtitle display:
  /// - linesMode == 1: 1-2 words per sentence (strictly single-line, punchy Hormozi style)
  /// - linesMode == 2: 3-4 words per sentence (strictly 2-line Reels/Shorts format)
  /// - linesMode == 3: 5-7 words per sentence (strictly 3-line format)
  static List<CaptionSentence> regroupSentencesByLines(
    List<CaptionSentence> existingSentences,
    int linesMode, {
    int maxSilenceGapMs = 280,
  }) {
    if (existingSentences.isEmpty) return [];

    // Extract all words in chronological sequence, preserving word edits and timestamps
    final List<CaptionWord> allWords = [];
    for (final sentence in existingSentences) {
      allWords.addAll(sentence.words);
    }

    if (allWords.isEmpty) return [];

    final int maxWords = switch (linesMode) {
      1 => 2, // Strictly 1-line: 1-2 words
      2 => 4, // Strictly 2-line: 3-4 words
      3 => 7, // Strictly 3-line: 5-7 words
      _ => 4,
    };

    final List<CaptionSentence> newSentences = [];
    List<CaptionWord> currentWords = [];
    int sentenceIndex = 0;

    for (int i = 0; i < allWords.length; i++) {
      final word = allWords[i];
      currentWords.add(word);

      final isLastWord = (i == allWords.length - 1);

      // Strong punctuation stops
      final hasStrongPunctuation = word.text.endsWith('.') ||
          word.text.endsWith('!') ||
          word.text.endsWith('?') ||
          word.text.endsWith(';');

      // For 1-line and 2-line mode, pause on commas/dashes for natural rhythmic reading
      final hasSoftPunctuation = (linesMode <= 2) &&
          (word.text.endsWith(',') || word.text.endsWith(':') || word.text.endsWith('-'));

      bool hasSilenceGap = false;
      if (!isLastWord) {
        final nextWord = allWords[i + 1];
        if (nextWord.startMs - word.endMs >= maxSilenceGapMs) {
          hasSilenceGap = true;
        }
      }

      final reachedMaxWords = currentWords.length >= maxWords;

      if (hasStrongPunctuation || hasSoftPunctuation || hasSilenceGap || reachedMaxWords || isLastWord) {
        newSentences.add(CaptionSentence(
          id: 'sent_${sentenceIndex++}',
          words: List<CaptionWord>.from(currentWords),
        ));
        currentWords.clear();
      }
    }

    return newSentences;
  }

  /// Distributes words across at most [maxLines] rows with balanced word count per row.
  /// Guarantees that the resulting list contains AT MOST [maxLines] rows.
  static List<List<CaptionWord>> splitWordsIntoLines(List<CaptionWord> words, int maxLines) {
    if (words.isEmpty) return [];
    final effectiveMaxLines = maxLines.clamp(1, 3);

    if (effectiveMaxLines == 1 || words.length <= 1) {
      return [words];
    }

    if (effectiveMaxLines == 2) {
      if (words.length == 2) {
        return [
          [words[0]],
          [words[1]],
        ];
      } else if (words.length == 3) {
        return [
          [words[0], words[1]],
          [words[2]],
        ];
      } else {
        final mid = (words.length / 2).ceil();
        return [
          words.sublist(0, mid),
          words.sublist(mid),
        ];
      }
    }

    // effectiveMaxLines == 3
    if (words.length <= 2) {
      return [words];
    } else if (words.length == 3) {
      return [
        [words[0]],
        [words[1]],
        [words[2]],
      ];
    } else {
      final perLine = (words.length / 3).ceil();
      final line1End = perLine.clamp(1, words.length);
      final line2End = (perLine * 2).clamp(line1End, words.length);

      final line1 = words.sublist(0, line1End);
      final line2 = words.sublist(line1End, line2End);
      final line3 = words.sublist(line2End);

      final result = <List<CaptionWord>>[];
      if (line1.isNotEmpty) result.add(line1);
      if (line2.isNotEmpty) result.add(line2);
      if (line3.isNotEmpty) result.add(line3);
      return result;
    }
  }
}
