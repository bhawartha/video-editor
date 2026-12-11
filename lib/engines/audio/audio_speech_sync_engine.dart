import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import '../alignment/word_alignment_engine.dart';

class _SpeechSpan {
  final int startMs;
  final int endMs;

  const _SpeechSpan(this.startMs, this.endMs);

  int get durationMs => endMs - startMs;
}

class AudioSpeechChunk {
  final String wavPath;
  final int startMs;
  final int endMs;

  const AudioSpeechChunk({
    required this.wavPath,
    required this.startMs,
    required this.endMs,
  });

  int get durationMs => endMs - startMs;
}

class _WavPcmLayout {
  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final int dataOffset;
  final int dataSize;

  const _WavPcmLayout({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.dataOffset,
    required this.dataSize,
  });

  int get bytesPerSampleFrame => (bitsPerSample ~/ 8) * channels;
}

/// Pure-Dart Voice Activity Detection (VAD) & audio-envelope aligner operating on
/// 16-bit PCM WAV files so subtitles appear strictly when voice audio is active
/// and stay hidden during silent dialog gaps.
class AudioSpeechSyncEngine {
  static const int _frameMs = 10;

  static _WavPcmLayout? _parseWavLayout(Uint8List bytes) {
    if (bytes.length < 44) return null;

    final bd = ByteData.sublistView(bytes);
    if (ascii.decode(bytes.sublist(0, 4), allowInvalid: true) != 'RIFF' ||
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) != 'WAVE') {
      return null;
    }

    int sampleRate = 16000;
    int channels = 1;
    int bitsPerSample = 16;
    int dataOffset = -1;
    int dataSize = 0;

    int pos = 12;
    while (pos + 8 <= bytes.length) {
      final chunkId = ascii.decode(bytes.sublist(pos, pos + 4), allowInvalid: true);
      final chunkSize = bd.getUint32(pos + 4, Endian.little);
      final payloadStart = pos + 8;

      if (chunkId == 'fmt ' && payloadStart + 16 <= bytes.length) {
        channels = bd.getUint16(payloadStart + 2, Endian.little).clamp(1, 8);
        sampleRate = bd.getUint32(payloadStart + 4, Endian.little).clamp(8000, 96000);
        bitsPerSample = bd.getUint16(payloadStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = payloadStart;
        dataSize = math.min(chunkSize, bytes.length - payloadStart);
        break;
      }

      // Chunks are word-aligned (even byte boundary)
      pos = payloadStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset < 0 || dataSize <= 0 || bitsPerSample != 16) {
      return null;
    }

    return _WavPcmLayout(
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
      dataOffset: dataOffset,
      dataSize: dataSize,
    );
  }

  /// Computes 10ms RMS energy frames from a PCM WAV file.
  static Future<List<double>> extractRmsFramesFromWav(String wavPath) async {
    final file = File(wavPath);
    if (!await file.exists()) return const [];
    final bytes = await file.readAsBytes();
    return extractRmsFramesFromBytes(bytes);
  }

  /// Exposed for unit testing with in-memory WAV bytes.
  static List<double> extractRmsFramesFromBytes(Uint8List bytes) {
    final layout = _parseWavLayout(bytes);
    if (layout == null) return const [];

    final bd = ByteData.sublistView(bytes);
    final bytesPerSampleFrame = layout.bytesPerSampleFrame;
    final samplesPerWindow = math.max(1, (layout.sampleRate * _frameMs) ~/ 1000);
    final windowBytes = samplesPerWindow * bytesPerSampleFrame;
    final frameRms = <double>[];

    for (int offset = layout.dataOffset;
        offset + windowBytes <= layout.dataOffset + layout.dataSize;
        offset += windowBytes) {
      double sumSq = 0.0;
      int count = 0;
      for (int i = 0; i < samplesPerWindow; i++) {
        final samplePos = offset + i * bytesPerSampleFrame;
        // Downmix channels if needed; for 16kHz mono channels == 1
        final int sample = bd.getInt16(samplePos, Endian.little);
        sumSq += sample * sample;
        count++;
      }
      frameRms.add(count > 0 ? math.sqrt(sumSq / count) : 0.0);
    }

    return frameRms;
  }

  /// Refines Whisper [RawSubtitleSegment] boundaries against actual PCM speech energy:
  /// - Trims leading/trailing silence from each segment.
  /// - Splits segments across internal silent gaps (`>= minSilenceSplitMs`) so words
  ///   never stretch across silent pauses.
  static List<RawSubtitleSegment> refineSegmentsWithRms({
    required List<RawSubtitleSegment> segments,
    required List<double> rmsFrames,
    int minSilenceSplitMs = 280,
    int prePadMs = 50,
    int postPadMs = 90,
  }) {
    if (segments.isEmpty || rmsFrames.isEmpty) return segments;

    final sorted = List<double>.from(rmsFrames)..sort();
    final noiseFloor = sorted[(sorted.length * 0.20).floor().clamp(0, sorted.length - 1)];
    final speechRef = sorted[(sorted.length * 0.80).floor().clamp(0, sorted.length - 1)];
    final peak = sorted.last;
    if (peak < 250.0) {
      // Nearly silent track; keep original segments untouched
      return segments;
    }

    // Adaptive threshold between quiet/ambient floor and active vocal energy
    final adaptiveMid = noiseFloor + (speechRef - noiseFloor) * 0.25;
    final double globalSpeechThreshold = math.min(
      peak * 0.45,
      math.max(math.max(noiseFloor * 2.4, adaptiveMid), 380.0),
    );

    final int totalAudioMs = rmsFrames.length * _frameMs;
    final refined = <RawSubtitleSegment>[];

    for (final seg in segments) {
      final cleanText = seg.text.trim();
      if (cleanText.isEmpty) continue;

      final int segStart = seg.fromMs.clamp(0, totalAudioMs);
      final int segEnd = seg.toMs.clamp(segStart + _frameMs, totalAudioMs);
      final int startFrame = (segStart ~/ _frameMs).clamp(0, rmsFrames.length - 1);
      final int endFrame = ((segEnd + _frameMs - 1) ~/ _frameMs).clamp(startFrame + 1, rmsFrames.length);

      // Segment-local speech reference prevents ambient music/hum in a 2s pause
      // from looking like speech when the actual voice in the segment is much louder.
      final segFrames = rmsFrames.sublist(startFrame, endFrame)..sort();
      final segSpeechRef =
          segFrames[(segFrames.length * 0.80).floor().clamp(0, segFrames.length - 1)];
      final double speechThreshold = math.max(
        globalSpeechThreshold,
        segSpeechRef * 0.28,
      );

      // Build raw active speech spans inside [startFrame, endFrame)
      final rawSpans = <_SpeechSpan>[];
      int? activeStart;
      for (int f = startFrame; f < endFrame; f++) {
        final isSpeech = rmsFrames[f] >= speechThreshold;
        if (isSpeech) {
          activeStart ??= f * _frameMs;
        } else if (activeStart != null) {
          rawSpans.add(_SpeechSpan(activeStart, f * _frameMs));
          activeStart = null;
        }
      }
      if (activeStart != null) {
        rawSpans.add(_SpeechSpan(activeStart, endFrame * _frameMs));
      }

      if (rawSpans.isEmpty) {
        // Keep soft speech segment cleanly rather than dropping captions silently
        refined.add(seg);
        continue;
      }

      // Drop isolated sub-50ms noise/breath clicks inside pauses when real speech exists
      final realSpans = rawSpans.where((s) => s.durationMs >= 50).toList();
      final candidateSpans = realSpans.isNotEmpty ? realSpans : rawSpans;

      // Merge tiny consonant/plosive micro-pauses shorter than minSilenceSplitMs
      final mergedSpans = <_SpeechSpan>[];
      for (final span in candidateSpans) {
        if (mergedSpans.isEmpty) {
          mergedSpans.add(span);
        } else {
          final prev = mergedSpans.last;
          if (span.startMs - prev.endMs < minSilenceSplitMs) {
            mergedSpans[mergedSpans.length - 1] = _SpeechSpan(prev.startMs, span.endMs);
          } else {
            mergedSpans.add(span);
          }
        }
      }

      // Pad each active speech island slightly without overlapping neighbors or segment bounds
      final paddedSpans = <_SpeechSpan>[];
      for (int i = 0; i < mergedSpans.length; i++) {
        final minAllowed = i == 0 ? segStart : mergedSpans[i - 1].endMs;
        final maxAllowed = i == mergedSpans.length - 1 ? segEnd : mergedSpans[i + 1].startMs;
        final s = (mergedSpans[i].startMs - prePadMs).clamp(minAllowed, mergedSpans[i].startMs);
        final e = (mergedSpans[i].endMs + postPadMs).clamp(mergedSpans[i].endMs, maxAllowed);
        if (e > s) {
          paddedSpans.add(_SpeechSpan(s, e));
        }
      }

      final words = cleanText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (paddedSpans.length <= 1 || words.length <= 1) {
        final first = paddedSpans.first;
        final last = paddedSpans.last;
        refined.add(
          RawSubtitleSegment(
            fromMs: first.startMs,
            toMs: math.max(last.endMs, first.startMs + 120),
            text: cleanText,
            confidence: seg.confidence,
          ),
        );
        continue;
      }

      // Distribute words strictly across active speech islands (never across silent gaps)
      final totalSpeechMs = paddedSpans.fold<int>(0, (sum, sp) => sum + sp.durationMs);
      int wordCursor = 0;
      for (int i = 0; i < paddedSpans.length && wordCursor < words.length; i++) {
        final span = paddedSpans[i];
        final isLastSpan = i == paddedSpans.length - 1;
        final remainingWords = words.length - wordCursor;
        final int takeCount = isLastSpan
            ? remainingWords
            : ((words.length * (span.durationMs / math.max(1, totalSpeechMs))).round())
                .clamp(1, math.max(1, remainingWords - (paddedSpans.length - 1 - i)));

        final chunkWords = words.sublist(wordCursor, wordCursor + takeCount);
        wordCursor += takeCount;

        refined.add(
          RawSubtitleSegment(
            fromMs: span.startMs,
            toMs: math.max(span.endMs, span.startMs + 100),
            text: chunkWords.join(' '),
            confidence: seg.confidence,
          ),
        );
      }
    }

    return refined;
  }

  static Future<List<RawSubtitleSegment>> refineSegmentsFromWav({
    required String wavPath,
    required List<RawSubtitleSegment> segments,
    int minSilenceSplitMs = 280,
  }) async {
    final frames = await extractRmsFramesFromWav(wavPath);
    return refineSegmentsWithRms(
      segments: segments,
      rmsFrames: frames,
      minSilenceSplitMs: minSilenceSplitMs,
    );
  }

  /// Finds active speech windows `[startMs, endMs]` from 10ms RMS frames so
  /// Whisper only transcribes voiced sections and skips long silent/music gaps.
  static List<({int startMs, int endMs})> findSpeechChunksFromRms(
    List<double> rmsFrames, {
    int maxChunkMs = 12000,
    int minGapSplitMs = 600,
    int padMs = 150,
  }) {
    if (rmsFrames.isEmpty) return const [];

    final sorted = List<double>.from(rmsFrames)..sort();
    final noiseFloor = sorted[(sorted.length * 0.20).floor().clamp(0, sorted.length - 1)];
    final peak = sorted.last;
    final totalAudioMs = rmsFrames.length * _frameMs;

    // Virtually silent track (< ~-60 dBFS)
    if (peak < 30.0) {
      return const [];
    }

    final double speechThreshold = math.min(
      peak * 0.40,
      math.max(noiseFloor * 2.4, 340.0),
    );

    final rawSpans = <_SpeechSpan>[];
    int? activeStart;
    for (int f = 0; f < rmsFrames.length; f++) {
      if (rmsFrames[f] >= speechThreshold) {
        activeStart ??= f * _frameMs;
      } else if (activeStart != null) {
        rawSpans.add(_SpeechSpan(activeStart, f * _frameMs));
        activeStart = null;
      }
    }
    if (activeStart != null) {
      rawSpans.add(_SpeechSpan(activeStart, totalAudioMs));
    }

    if (rawSpans.isEmpty) return const [];

    // Merge spans separated by pauses shorter than minGapSplitMs
    final merged = <_SpeechSpan>[];
    for (final span in rawSpans) {
      if (merged.isEmpty) {
        merged.add(span);
      } else {
        final prev = merged.last;
        if (span.startMs - prev.endMs < minGapSplitMs) {
          merged[merged.length - 1] = _SpeechSpan(prev.startMs, span.endMs);
        } else {
          merged.add(span);
        }
      }
    }

    // Pad each speech island without overlapping neighbors
    final padded = <_SpeechSpan>[];
    for (int i = 0; i < merged.length; i++) {
      final minAllowed = i == 0 ? 0 : merged[i - 1].endMs;
      final maxAllowed = i == merged.length - 1 ? totalAudioMs : merged[i + 1].startMs;
      final s = (merged[i].startMs - padMs).clamp(minAllowed, merged[i].startMs);
      final e = (merged[i].endMs + padMs).clamp(merged[i].endMs, maxAllowed);
      if (e - s >= 120) {
        padded.add(_SpeechSpan(s, e));
      }
    }

    // Split any long continuous speech island into <= maxChunkMs slices at local energy minima
    final chunks = <({int startMs, int endMs})>[];
    for (final span in padded) {
      int cursor = span.startMs;
      while (span.endMs - cursor > maxChunkMs) {
        final targetEnd = cursor + maxChunkMs;
        final searchStartFrame = ((targetEnd - 1500) ~/ _frameMs).clamp(0, rmsFrames.length - 1);
        final searchEndFrame = (targetEnd ~/ _frameMs).clamp(searchStartFrame + 1, rmsFrames.length);
        int bestFrame = searchEndFrame - 1;
        double lowestEnergy = double.infinity;
        for (int f = searchStartFrame; f < searchEndFrame; f++) {
          if (rmsFrames[f] < lowestEnergy) {
            lowestEnergy = rmsFrames[f];
            bestFrame = f;
          }
        }
        final cutMs = math.max(cursor + 2000, bestFrame * _frameMs).clamp(cursor + 1000, span.endMs);
        chunks.add((startMs: cursor, endMs: cutMs));
        cursor = cutMs;
      }
      if (span.endMs > cursor) {
        chunks.add((startMs: cursor, endMs: span.endMs));
      }
    }

    return chunks;
  }

  /// Extracts a valid 16-bit PCM WAV byte slice for `[startMs, endMs]`.
  static Uint8List slicePcmWavBytes(Uint8List wavBytes, int startMs, int endMs) {
    final layout = _parseWavLayout(wavBytes);
    if (layout == null || endMs <= startMs) return Uint8List(0);

    final bytesPerMs = (layout.sampleRate * layout.bytesPerSampleFrame) / 1000.0;
    final align = layout.bytesPerSampleFrame;

    int startByte = ((startMs * bytesPerMs).floor() ~/ align) * align;
    int endByte = ((endMs * bytesPerMs).ceil() ~/ align) * align;
    startByte = startByte.clamp(0, layout.dataSize);
    endByte = endByte.clamp(startByte, layout.dataSize);

    final sliceLen = endByte - startByte;
    if (sliceLen <= 0) return Uint8List(0);

    final out = Uint8List(44 + sliceLen);
    final bd = ByteData.sublistView(out);
    out.setRange(0, 4, ascii.encode('RIFF'));
    bd.setUint32(4, 36 + sliceLen, Endian.little);
    out.setRange(8, 12, ascii.encode('WAVE'));
    out.setRange(12, 16, ascii.encode('fmt '));
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little); // PCM
    bd.setUint16(22, layout.channels, Endian.little);
    bd.setUint32(24, layout.sampleRate, Endian.little);
    bd.setUint32(28, layout.sampleRate * layout.bytesPerSampleFrame, Endian.little);
    bd.setUint16(32, layout.bytesPerSampleFrame, Endian.little);
    bd.setUint16(34, layout.bitsPerSample, Endian.little);
    out.setRange(36, 40, ascii.encode('data'));
    bd.setUint32(40, sliceLen, Endian.little);
    out.setRange(44, 44 + sliceLen, wavBytes, layout.dataOffset + startByte);
    return out;
  }

  /// Splits [wavPath] into WAV chunks in [outputDir].
  ///
  /// By default (`useVadFilter: false`), it covers 100% of the audio from 0ms to
  /// end in ~[maxChunkMs] windows, cutting at local low-energy pauses so no
  /// spoken words are ever skipped while still giving incremental progress.
  static Future<List<AudioSpeechChunk>> extractSpeechChunksFromWav({
    required String wavPath,
    required String outputDir,
    int maxChunkMs = 20000,
    bool useVadFilter = false,
  }) async {
    final file = File(wavPath);
    if (!await file.exists()) return const [];
    final wavBytes = await file.readAsBytes();
    final layout = _parseWavLayout(wavBytes);
    if (layout == null) return const [];

    final rmsFrames = extractRmsFramesFromBytes(wavBytes);
    final bytesPerMs = (layout.sampleRate * layout.bytesPerSampleFrame) / 1000.0;
    final totalMs = bytesPerMs > 0 ? (layout.dataSize / bytesPerMs).round() : 0;
    if (totalMs <= 0) return const [];

    List<({int startMs, int endMs})> spans = useVadFilter
        ? findSpeechChunksFromRms(rmsFrames, maxChunkMs: maxChunkMs)
        : const [];

    if (spans.isEmpty) {
      final fullCoverage = <({int startMs, int endMs})>[];
      int cursor = 0;
      while (totalMs - cursor > maxChunkMs) {
        final targetEnd = cursor + maxChunkMs;
        int cutMs = targetEnd;
        if (rmsFrames.isNotEmpty) {
          final searchStartFrame =
              ((targetEnd - 2000) ~/ _frameMs).clamp(0, rmsFrames.length - 1);
          final searchEndFrame =
              ((targetEnd + 1000) ~/ _frameMs).clamp(searchStartFrame + 1, rmsFrames.length);
          int bestFrame = searchEndFrame - 1;
          double lowestEnergy = double.infinity;
          for (int f = searchStartFrame; f < searchEndFrame; f++) {
            if (rmsFrames[f] < lowestEnergy) {
              lowestEnergy = rmsFrames[f];
              bestFrame = f;
            }
          }
          cutMs = math.max(cursor + 2000, bestFrame * _frameMs)
              .clamp(cursor + 1000, totalMs);
        }
        fullCoverage.add((startMs: cursor, endMs: cutMs));
        cursor = cutMs;
      }
      if (totalMs > cursor) {
        fullCoverage.add((startMs: cursor, endMs: totalMs));
      }
      spans = fullCoverage;
    }

    final dir = Directory(outputDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final chunks = <AudioSpeechChunk>[];
    for (int i = 0; i < spans.length; i++) {
      final span = spans[i];
      final sliceBytes = slicePcmWavBytes(wavBytes, span.startMs, span.endMs);
      if (sliceBytes.length <= 44) continue;
      final chunkPath = '${dir.path}${Platform.pathSeparator}vad_chunk_$i.wav';
      await File(chunkPath).writeAsBytes(sliceBytes, flush: false);
      chunks.add(
        AudioSpeechChunk(
          wavPath: chunkPath,
          startMs: span.startMs,
          endMs: span.endMs,
        ),
      );
    }
    return chunks;
  }
}
