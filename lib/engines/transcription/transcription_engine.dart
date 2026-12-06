import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_flutter_new/whisper_flutter_new.dart';
import '../audio/audio_extraction_engine.dart';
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

      // Step 3: Initialize Whisper engine
      onProgress?.call(
        0.48,
        'Initializing local Whisper (${model.modelName})...',
      );
      final whisper = Whisper(model: model, modelDir: modelDir);

      // Step 4: Run inference in background Isolate
      onProgress?.call(0.55, 'Transcribing speech with on-device AI...');
      final request = TranscribeRequest(
        audio: extractedWavPath,
        language: language,
        splitOnWord: splitOnWord,
        threads: 6, // Snapdragon 7 Gen 3 performance cores
        isTranslate: false,
        isNoTimestamps: false,
      );

      final response = await whisper.transcribe(transcribeRequest: request);

      // Step 5: Word alignment and sentence grouping
      onProgress?.call(0.92, 'Aligning word timestamps...');
      final rawSegments = <RawSubtitleSegment>[];

      if (response.segments != null && response.segments!.isNotEmpty) {
        for (final seg in response.segments!) {
          rawSegments.add(
            RawSubtitleSegment(
              fromMs: seg.fromTs.inMilliseconds,
              toMs: seg.toTs.inMilliseconds,
              text: seg.text,
              confidence: 1.0,
            ),
          );
        }
      } else if (response.text.isNotEmpty) {
        // Fallback if no explicit segment timestamps returned
        rawSegments.add(
          RawSubtitleSegment(fromMs: 0, toMs: 5000, text: response.text),
        );
      }

      final int maxWords = switch (linesMode) {
        1 => 3,
        2 => 6,
        3 => 10,
        _ => 6,
      };

      final sentences = WordAlignmentEngine.alignAndGroupSegments(
        rawSegments,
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
