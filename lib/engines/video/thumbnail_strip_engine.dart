import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

class ThumbnailStripEngine {
  /// Extracts evenly-spaced video frame thumbnails using FFmpeg for the VN-style timeline.
  static Future<List<String>> extractThumbnails({
    required String videoPath,
    required String projectId,
    required int durationMs,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final thumbDir = Directory(
      '${tempDir.path}${Platform.pathSeparator}thumbs_$projectId',
    );

    if (await thumbDir.exists()) {
      final existing = thumbDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jpg'))
          .map((f) => f.path)
          .toList()
        ..sort();
      if (existing.isNotEmpty) {
        return existing;
      }
    } else {
      await thumbDir.create(recursive: true);
    }

    final totalSec = max(1.0, durationMs / 1000.0);
    // Target ~18-24 frames across the clip
    final double intervalSec = max(0.5, totalSec / 22.0);
    final double fps = 1.0 / intervalSec;
    final outPattern = '${thumbDir.path}${Platform.pathSeparator}thumb_%03d.jpg';

    final command =
        '-y -i "$videoPath" -vf "fps=${fps.toStringAsFixed(3)},scale=110:-1" -q:v 7 "$outPattern"';

    final session = await FFmpegKit.execute(command);
    final rc = await session.getReturnCode();
    if (!ReturnCode.isSuccess(rc)) {
      return [];
    }

    final files = thumbDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.jpg'))
        .map((f) => f.path)
        .toList()
      ..sort();

    return files;
  }
}
