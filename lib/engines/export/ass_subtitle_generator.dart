import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/models/caption_sentence.dart';
import '../../domain/models/caption_style.dart';
import '../../domain/models/caption_word.dart';
import '../alignment/word_alignment_engine.dart';

class AssSubtitleGenerator {
  /// Converts Flutter Color to ASS BGR color format: &HBBGGRR& (6 hex digits)
  static String colorToBgrHex(Color color) {
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);

    final bHex = b.toRadixString(16).padLeft(2, '0').toUpperCase();
    final gHex = g.toRadixString(16).padLeft(2, '0').toUpperCase();
    final rHex = r.toRadixString(16).padLeft(2, '0').toUpperCase();

    return '&H$bHex$gHex$rHex&';
  }

  /// Converts Flutter Color to ASS Alpha format: &HAA& (2 hex digits)
  /// In ASS, 00 = fully opaque, FF = fully transparent.
  static String colorToAlphaHex(Color color, {double opacityMultiplier = 1.0}) {
    final effectiveAlpha = (color.a * opacityMultiplier).clamp(0.0, 1.0);
    final assAlpha = ((1.0 - effectiveAlpha) * 255).round().clamp(0, 255);
    final aHex = assAlpha.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '&H$aHex&';
  }

  /// Converts Flutter Color to full ASS style format: &HAABBGGRR
  static String colorToAssStyle(Color color, {double opacityMultiplier = 1.0}) {
    final effectiveAlpha = (color.a * opacityMultiplier).clamp(0.0, 1.0);
    final assAlpha = ((1.0 - effectiveAlpha) * 255).round().clamp(0, 255);
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);

    final aHex = assAlpha.toRadixString(16).padLeft(2, '0').toUpperCase();
    final bHex = b.toRadixString(16).padLeft(2, '0').toUpperCase();
    final gHex = g.toRadixString(16).padLeft(2, '0').toUpperCase();
    final rHex = r.toRadixString(16).padLeft(2, '0').toUpperCase();

    return '&H$aHex$bHex$gHex$rHex';
  }

  /// Format milliseconds into ASS timestamp format: H:MM:SS.cc
  static String formatAssTime(int ms) {
    if (ms < 0) ms = 0;
    final totalSec = ms / 1000.0;
    final h = (totalSec / 3600).floor();
    final m = ((totalSec % 3600) / 60).floor();
    final s = (totalSec % 60).floor();
    final cs = ((ms % 1000) / 10).floor();

    final mStr = m.toString().padLeft(2, '0');
    final sStr = s.toString().padLeft(2, '0');
    final csStr = cs.toString().padLeft(2, '0');

    return '$h:$mStr:$sStr.$csStr';
  }

  /// Generates a complete .ass subtitle file on disk that exactly matches
  /// the in-app Flutter preview layout, positioning, scaling, and styling.
  static Future<String> generateAssFile({
    required List<CaptionSentence> sentences,
    required CaptionStyle style,
    required int videoWidth,
    required int videoHeight,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${tempDir.path}/subtitles_$timestamp.ass');

    // Scale font size proportionally to video resolution (relative to preview canvas height)
    // In Flutter, the video preview canvas height is ~380.0 logical points.
    final double referenceCanvasHeight = 380.0;
    final double fontScale = videoHeight > 0
        ? (videoHeight / referenceCanvasHeight)
        : 3.3;
    final int assFontSize = (style.fontSize * fontScale).round().clamp(22, 160);

    // Calculate normalized pixel coordinates (center-based)
    final int posX = (style.positionX * videoWidth).round();
    final int posY = (style.positionY * videoHeight).round();

    // Style colors for [V4+ Styles]
    final primaryStyleColor = colorToAssStyle(style.textColor);
    final highlightStyleColor = colorToAssStyle(style.highlightTextColor);
    final outlineStyleColor = colorToAssStyle(
      style.hasOutline ? style.outlineColor : Colors.black,
      opacityMultiplier: style.hasOutline ? 1.0 : (style.hasShadow ? 0.7 : 0.0),
    );

    // Inline override colors
    final primaryTextBgr = colorToBgrHex(style.textColor);
    final highlightTextBgr = colorToBgrHex(style.highlightTextColor);
    final outlineBgr = colorToBgrHex(
      style.hasOutline ? style.outlineColor : Colors.black,
    );
    final highlightOutlineBgr = colorToBgrHex(style.highlightOutlineColor);

    // Box colors
    final boxBgr = colorToBgrHex(style.boxBackgroundColor);
    final boxAlpha = colorToAlphaHex(
      style.boxBackgroundColor,
      opacityMultiplier: style.boxBackgroundOpacity,
    );
    final borderBgr = colorToBgrHex(Colors.white);
    final borderAlpha = colorToAlphaHex(Colors.white, opacityMultiplier: 0.18);

    // Border and shadow width
    final int outlineWidth = style.hasOutline
        ? (style.outlineWidth * (fontScale / 3.3)).round().clamp(1, 10)
        : 0;
    final int highlightOutlineWidth =
        (style.highlightOutlineWidth * (fontScale / 3.3)).round().clamp(0, 15);
    final int shadowDepth = style.hasShadow
        ? (3 * (fontScale / 3.3)).round().clamp(1, 8)
        : 0;

    final buffer = StringBuffer();

    // 1. Script Info Header
    buffer.writeln('[Script Info]');
    buffer.writeln('Title: Vidio Captions');
    buffer.writeln('ScriptType: v4.00+');
    buffer.writeln(
      'WrapStyle: 2',
    ); // No auto wrapping - exact split linebreaks enforced
    buffer.writeln('ScaledBorderAndShadow: yes');
    buffer.writeln('PlayResX: $videoWidth');
    buffer.writeln('PlayResY: $videoHeight');
    buffer.writeln('');

    // 2. Styles Definition
    buffer.writeln('[V4+ Styles]');
    buffer.writeln(
      'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, '
      'Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
      'Alignment, MarginL, MarginR, MarginV, Encoding',
    );

    // Style Default: Alignment 5 = centered at \pos(x, y)
    final resolvedFont = style.resolvedFont;
    final String assFontName = resolvedFont.assFontName;
    final int assBoldFlag = (!resolvedFont.preserveNativeWeight && style.isBold)
        ? -1
        : 0;
    final int assItalicFlag = resolvedFont.isItalic ? -1 : 0;
    buffer.writeln(
      'Style: Default,$assFontName,$assFontSize,$primaryStyleColor,$highlightStyleColor,$outlineStyleColor,$outlineStyleColor,'
      '$assBoldFlag,$assItalicFlag,0,0,100,100,0,0,1,$outlineWidth,$shadowDepth,5,10,10,10,1',
    );
    buffer.writeln('');

    // 3. Events & Dialogue Generation
    buffer.writeln('[Events]');
    buffer.writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
    );

    for (final sentence in sentences) {
      if (sentence.words.isEmpty) continue;

      // Group words strictly into the configured lines
      final lineRows = WordAlignmentEngine.splitWordsIntoLines(
        sentence.words,
        style.linesMode,
      );

      // ---------------------------------------------------------
      // LAYER 0: Render unified rounded container box if enabled
      // Split across silent dialog gaps (> 300ms) so box hides during silence.
      // ---------------------------------------------------------
      if (style.boxBackgroundOpacity > 0.05) {
        final double boxWidth = videoWidth * style.boxMaxWidthPercent;
        final double lineHeight = assFontSize * 1.35;
        final double padV = style.boxPaddingV * fontScale;
        final double boxHeight =
            (style.linesMode * lineHeight) +
            (padV * 2.0) +
            (8.0 * (fontScale / 3.3));

        final int w = boxWidth.round();
        final int h = boxHeight.round();
        final int maxR = (w < h ? w : h) ~/ 2;
        final int r = (style.boxBorderRadius * fontScale).round().clamp(
          0,
          maxR,
        );
        final int c = (r * 0.55228).round();

        // Top-left anchor for \an7
        final int boxLeftX = posX - (w ~/ 2);
        final int boxTopY = posY - (h ~/ 2);

        // Standard ASS cubic bezier rounded rectangle path starting at (0, r)
        final boxPath = (r > 0)
            ? 'm 0 $r '
                  'b 0 ${r - c} ${r - c} 0 $r 0 '
                  'l ${w - r} 0 '
                  'b ${w - r + c} 0 $w ${r - c} $w $r '
                  'l $w ${h - r} '
                  'b $w ${h - r + c} ${w - r + c} $h ${w - r} $h '
                  'l $r $h '
                  'b ${r - c} $h 0 ${h - r + c} 0 ${h - r} '
                  'l 0 $r'
            : 'm 0 0 '
                  'l $w 0 '
                  'l $w $h '
                  'l 0 $h '
                  'l 0 0';

        for (final span in _splitActiveSpeechRanges(sentence.words)) {
          final spanStartStr = formatAssTime(span.$1);
          final spanEndStr = formatAssTime(span.$2);
          buffer.writeln(
            'Dialogue: 0,$spanStartStr,$spanEndStr,Default,,0,0,0,,'
            '{\\an7\\pos($boxLeftX,$boxTopY)\\p1\\bord1\\3c$borderBgr\\3a$borderAlpha\\1c$boxBgr\\1a$boxAlpha\\shad0}$boxPath{\\p0}',
          );
        }
      }

      // ---------------------------------------------------------
      // LAYER 1: Render synchronized spoken words with highlight
      // ---------------------------------------------------------
      for (int wIdx = 0; wIdx < sentence.words.length; wIdx++) {
        final activeWord = sentence.words[wIdx];

        // Keep continuous flow within spoken phrases, but stop before silent gaps (> 300ms)
        final int startMs = activeWord.startMs;
        int endMs = activeWord.endMs;
        if (wIdx < sentence.words.length - 1) {
          final nextStart = sentence.words[wIdx + 1].startMs;
          if (nextStart - activeWord.endMs <= 300 && nextStart > startMs) {
            endMs = nextStart;
          }
        }
        if (endMs <= startMs) {
          endMs = startMs + 100;
        }

        final startStr = formatAssTime(startMs);
        final endStr = formatAssTime(endMs);

        final textBuffer = StringBuffer();
        // Set alignment 5 (middle center) and position without \r to avoid resetting
        textBuffer.write('{\\an5\\pos($posX,$posY)}');

        for (int r = 0; r < lineRows.length; r++) {
          final row = lineRows[r];
          if (r > 0) textBuffer.write('\\N');

          for (int c = 0; c < row.length; c++) {
            final w = row[c];
            final isCurrentWord = (w.id == activeWord.id);
            final wordText = style.isUppercase ? w.text.toUpperCase() : w.text;

            if (c > 0) textBuffer.write(' ');

            if (isCurrentWord) {
              final int activeBold = resolvedFont.preserveNativeWeight ? 0 : 1;
              final int resetBold =
                  (!resolvedFont.preserveNativeWeight && style.isBold) ? 1 : 0;
              textBuffer.write(
                '{\\c$highlightTextBgr\\1a&H00&\\3c$highlightOutlineBgr\\3a&H00&\\bord$highlightOutlineWidth\\b$activeBold}$wordText'
                    '{\\c$primaryTextBgr\\1a&H00&\\3c$outlineBgr\\3a&H00&\\bord$outlineWidth\\b$resetBold}',
              );
            } else {
              textBuffer.write(wordText);
            }
          }
        }

        buffer.writeln(
          'Dialogue: 1,$startStr,$endStr,Default,,0,0,0,,$textBuffer',
        );
      }
    }

    await file.writeAsString(buffer.toString(), flush: true);
    return file.path;
  }

  /// Splits a sentence's active display intervals whenever adjacent words have a
  /// silent dialog gap exceeding [maxGapMs].
  static List<(int, int)> _splitActiveSpeechRanges(
    List<CaptionWord> words, {
    int maxGapMs = 300,
  }) {
    if (words.isEmpty) return const [];
    final ranges = <(int, int)>[];
    int curStart = words.first.startMs;
    int curEnd = words.first.endMs;

    for (int i = 1; i < words.length; i++) {
      final w = words[i];
      if (w.startMs - curEnd > maxGapMs) {
        ranges.add((curStart, curEnd));
        curStart = w.startMs;
        curEnd = w.endMs;
      } else {
        if (w.endMs > curEnd) curEnd = w.endMs;
      }
    }
    ranges.add((curStart, curEnd));
    return ranges;
  }
}
