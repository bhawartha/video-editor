import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_flutter_new/whisper_flutter_new.dart';
import '../audio/audio_extraction_engine.dart';
import '../audio/audio_speech_sync_engine.dart';
import '../alignment/word_alignment_engine.dart';
import '../../domain/models/caption_sentence.dart';

typedef ProgressCallback = void Function(double progress, String status);

class TranscriptionEngine {
  /// Ensures the Whisper model weights exist locally in app support storage.
  /// If not present, downloads with real streaming progress indicators.
  static Future<String> ensureModelReady({
    required WhisperModel model,
    ProgressCallback? onProgress,
  }) async {
    final appSupportDir = await getApplicationSupportDirectory();
    final modelFile = File('${appSupportDir.path}/ggml-${model.modelName}.bin');

    // Minimum expected size threshold (10 MB) to guard against corrupted or 0-byte files
    if (await modelFile.exists()) {
      final length = await modelFile.length();
      if (length > 10 * 1024 * 1024) {
        onProgress?.call(
          0.35,
          'Offline Whisper model (${model.modelName}) ready',
        );
        return appSupportDir.path;
      } else {
        await modelFile.delete();
      }
    }

    onProgress?.call(0.18, 'Preparing ${model.modelName} speech model...');
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 30);

    final uri = Uri.parse(
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-${model.modelName}.bin',
    );

    final request = await client.getUrl(uri);
    final response = await request.close();

    if (response.statusCode != 200) {
      throw Exception(
        'Model download failed (HTTP ${response.statusCode}). Please verify your internet connection.',
      );
    }

    final totalBytes = response.contentLength;
    int receivedBytes = 0;
    final tempFile = File('${modelFile.path}.tmp');
    final sink = tempFile.openWrite();

    try {
      await for (final chunk in response) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          final progress =
              0.18 + (receivedBytes / totalBytes) * 0.27; // 18% to 45%
          final percent = (receivedBytes / totalBytes * 100).toInt();
          final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
          onProgress?.call(
            progress,
            'Downloading model: $receivedMb/$totalMb MB ($percent%)...',
          );
        }
      }
      await sink.flush();
      await sink.close();

      if (await modelFile.exists()) {
        await modelFile.delete();
      }
      await tempFile.rename(modelFile.path);
    } catch (e) {
      await sink.close();
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      throw Exception('Model download interrupted: $e');
    } finally {
      client.close();
    }

    return appSupportDir.path;
  }

  /// Transcribe a video file into synchronized word-level captions
  static Future<List<CaptionSentence>> transcribeVideo({
    required String videoPath,
    WhisperModel model = WhisperModel.base,
    String language = 'auto',
    bool splitOnWord = true,
    int linesMode = 2,
    ProgressCallback? onProgress,
  }) async {
    String? extractedWavPath;

    try {
      // Step 1: Audio extraction (FFmpeg)
      onProgress?.call(0.10, 'Extracting 16kHz audio from video...');
      extractedWavPath = await AudioExtractionEngine.extract16kHzWav(videoPath);

      // Step 2: Ensure Whisper model is present and verified
      final modelDir = await ensureModelReady(
        model: model,
        onProgress: onProgress,
      );

      // Step 3: Initialize Whisper engine & slice active speech via VAD
      onProgress?.call(
        0.48,
        'Preparing speech chunks (${model.modelName})...',
      );
      final whisper = Whisper(model: model, modelDir: modelDir);
      final chunkDirPath =
          '${File(extractedWavPath).parent.path}${Platform.pathSeparator}whisper_chunks_${DateTime.now().millisecondsSinceEpoch}';
      final chunks = await AudioSpeechSyncEngine.extractSpeechChunksFromWav(
        wavPath: extractedWavPath,
        outputDir: chunkDirPath,
        maxChunkMs: 20000,
        useVadFilter: false,
      );

      final rawSegments = <RawSubtitleSegment>[];
      Object? lastChunkError;

      try {
        final effectiveChunks = chunks.isNotEmpty
            ? chunks
            : [
                AudioSpeechChunk(
                  wavPath: extractedWavPath,
                  startMs: 0,
                  endMs: 600000,
                ),
              ];

        // Step 4: Run inference per active speech chunk with real incremental progress
        for (int i = 0; i < effectiveChunks.length; i++) {
          final chunk = effectiveChunks[i];
          final progress = 0.55 + (0.35 * (i / effectiveChunks.length));
          onProgress?.call(
            progress,
            'Transcribing speech (${i + 1}/${effectiveChunks.length})...',
          );

          final request = TranscribeRequest(
            audio: chunk.wavPath,
            language: language,
            // Use multi-word phrase decoding in Whisper; WordAlignmentEngine +
            // AudioSpeechSyncEngine already align words cleanly without Whisper's
            // slow token_timestamps / max_len=1 DTW loop.
            splitOnWord: false,
            threads: 4, // Optimal mobile performance cluster without big.LITTLE contention
            noFallback: true,
            isTranslate: false,
            isNoTimestamps: false,
          );

          try {
            final response = await whisper
                .transcribe(transcribeRequest: request)
                .timeout(const Duration(seconds: 180));

            debugPrint(
              '[TranscriptionEngine] Chunk ${i + 1}/${effectiveChunks.length} '
              '(${chunk.startMs}..${chunk.endMs}ms) -> '
              'segments=${response.segments?.length ?? 0}, '
              'textLen=${response.text.trim().length}',
            );

            if (response.segments != null && response.segments!.isNotEmpty) {
              for (final seg in response.segments!) {
                final clean = seg.text.trim();
                if (clean.isEmpty) continue;
                final fromMs = (chunk.startMs + seg.fromTs.inMilliseconds)
                    .clamp(chunk.startMs, chunk.endMs);
                final toMs = (chunk.startMs + seg.toTs.inMilliseconds)
                    .clamp(fromMs + 100, chunk.endMs);
                rawSegments.add(
                  RawSubtitleSegment(
                    fromMs: fromMs,
                    toMs: toMs,
                    text: clean,
                    confidence: 1.0,
                  ),
                );
              }
            } else if (response.text.trim().isNotEmpty) {
              rawSegments.add(
                RawSubtitleSegment(
                  fromMs: chunk.startMs,
                  toMs: chunk.endMs,
                  text: response.text.trim(),
                ),
              );
            }
          } catch (e) {
            debugPrint(
              '[TranscriptionEngine] Chunk ${i + 1}/${effectiveChunks.length} failed: $e',
            );
            lastChunkError = e;
          }
        }

        // If multi-chunk decoding yielded nothing without throwing, retry once on full WAV
        if (rawSegments.isEmpty && lastChunkError == null && effectiveChunks.length > 1) {
          debugPrint('[TranscriptionEngine] Multi-chunk returned 0 segments; retrying full WAV.');
          onProgress?.call(0.88, 'Retrying full-audio speech pass...');
          final fullResponse = await whisper
              .transcribe(
                transcribeRequest: TranscribeRequest(
                  audio: extractedWavPath,
                  language: language,
                  splitOnWord: false,
                  threads: 4,
                  noFallback: true,
                  isTranslate: false,
                  isNoTimestamps: false,
                ),
              )
              .timeout(const Duration(seconds: 180));

          if (fullResponse.segments != null && fullResponse.segments!.isNotEmpty) {
            for (final seg in fullResponse.segments!) {
              final clean = seg.text.trim();
              if (clean.isEmpty) continue;
              rawSegments.add(
                RawSubtitleSegment(
                  fromMs: seg.fromTs.inMilliseconds,
                  toMs: seg.toTs.inMilliseconds,
                  text: clean,
                  confidence: 1.0,
                ),
              );
            }
          } else if (fullResponse.text.trim().isNotEmpty) {
            rawSegments.add(
              RawSubtitleSegment(
                fromMs: 0,
                toMs: 5000,
                text: fullResponse.text.trim(),
              ),
            );
          }
        }
      } finally {
        try {
          final chunkDir = Directory(chunkDirPath);
          if (await chunkDir.exists()) {
            await chunkDir.delete(recursive: true);
          }
        } catch (_) {}
      }

      if (rawSegments.isEmpty && lastChunkError != null) {
        throw lastChunkError;
      }

      // Step 5: Voice-activity audio sync & word alignment
      onProgress?.call(0.92, 'Syncing captions to spoken voice...');

      final syncedSegments = await AudioSpeechSyncEngine.refineSegmentsFromWav(
        wavPath: extractedWavPath,
        segments: rawSegments,
      );

      final int maxWords = switch (linesMode) {
        1 => 3,
        2 => 6,
        3 => 10,
        _ => 6,
      };

      final sentences = WordAlignmentEngine.alignAndGroupSegments(
        syncedSegments,
        maxWordsPerSentence: maxWords,
      );

      onProgress?.call(1.0, 'Captions ready!');
      return sentences;
    } catch (e) {
      throw Exception('Transcription failed: $e');
    } finally {
      if (extractedWavPath != null) {
        await AudioExtractionEngine.cleanupFile(extractedWavPath);
      }
    }
  }
}
