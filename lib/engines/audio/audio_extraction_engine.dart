import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

class AudioExtractionEngine {
  /// Extracts 16kHz, 16-bit mono PCM WAV audio from a video file.
  /// This is the precise format expected by Whisper inference engines.
  static Future<String> extract16kHzWav(String videoPath) async {
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final audioOutputDir = Directory('${tempDir.path}${Platform.pathSeparator}audio_extracts');
    if (!await audioOutputDir.exists()) {
      await audioOutputDir.create(recursive: true);
    }

    final outputPath = '${audioOutputDir.path}${Platform.pathSeparator}audio_$timestamp.wav';

    // FFmpeg command:
    // -y: overwrite output
    // -i: input video
    // -vn: strip video track
    // -ar 16000: resample to 16,000 Hz
    // -ac 1: downmix to mono (1 channel)
    // -c:a pcm_s16le: uncompressed 16-bit little-endian PCM
    final command = '-y -i "$videoPath" -vn -ar 16000 -ac 1 -c:a pcm_s16le "$outputPath"';

    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();

    if (ReturnCode.isSuccess(returnCode)) {
      final outputFile = File(outputPath);
      if (await outputFile.exists() && await outputFile.length() > 0) {
        return outputPath;
      } else {
        throw Exception('Audio extraction produced an empty or missing WAV file.');
      }
    } else {
      final logs = (await session.getAllLogsAsString()) ?? '';
      if (logs.contains('Output file does not contain any stream') ||
          logs.contains('does not contain any audio stream') ||
          logs.contains('matches no streams')) {
        throw Exception('The selected video does not contain an audio track to transcribe.');
      }
      throw Exception('FFmpeg audio extraction failed: $logs');
    }
  }

  /// Clean up extracted temporary audio file
  static Future<void> cleanupFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
