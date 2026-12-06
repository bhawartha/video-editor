import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:video_player/video_player.dart';
import '../../domain/models/video_clip.dart';

class VideoImportEngine {
  /// Open device media picker to select an MP4 or MOV video
  static Future<File?> pickVideoFile() async {
    final platformFile = await FilePicker.pickFile(
      type: FileType.video,
    );

    if (platformFile != null && platformFile.path != null) {
      return File(platformFile.path!);
    }
    return null;
  }

  /// Extract rich metadata from the video file
  static Future<VideoClip> extractClipMetadata(File file) async {
    final filePath = file.path;
    final fileSize = await file.length();
    final clipId = 'clip_${DateTime.now().millisecondsSinceEpoch}';

    int width = 1080;
    int height = 1920;
    int durationMs = 0;
    double fps = 30.0;

    try {
      // Primary: Use FFprobe for exhaustive media stream analysis
      final session = await FFprobeKit.getMediaInformation(filePath);
      final mediaInfo = session.getMediaInformation();

      if (mediaInfo != null) {
        final durationStr = mediaInfo.getDuration();
        if (durationStr != null && double.tryParse(durationStr) != null) {
          durationMs = (double.parse(durationStr) * 1000).round();
        }

        final streams = mediaInfo.getStreams();
        for (final stream in streams) {
          if (stream.getType() == 'video') {
            final w = stream.getWidth();
            final h = stream.getHeight();
            if (w != null && h != null) {
              width = w;
              height = h;
            }

            // Check fps
            final rFrameRate = stream.getRealFrameRate();
            if (rFrameRate != null && rFrameRate.contains('/')) {
              final parts = rFrameRate.split('/');
              final num = double.tryParse(parts[0]) ?? 30.0;
              final den = double.tryParse(parts[1]) ?? 1.0;
              fps = den > 0 ? num / den : 30.0;
            }
            break;
          }
        }
      }
    } catch (_) {
      // Fallback: Use Flutter VideoPlayerController to extract dimensions and duration
    }

    if (durationMs <= 0) {
      try {
        final controller = VideoPlayerController.file(file);
        await controller.initialize();
        durationMs = controller.value.duration.inMilliseconds;
        final size = controller.value.size;
        if (size.width > 0 && size.height > 0) {
          width = size.width.round();
          height = size.height.round();
        }
        await controller.dispose();
      } catch (_) {
        if (durationMs <= 0) durationMs = 5000; // Safe default
      }
    }

    return VideoClip(
      id: clipId,
      filePath: filePath,
      sourceDurationMs: durationMs,
      trimStartMs: 0,
      trimEndMs: durationMs,
      width: width,
      height: height,
      fps: fps,
      fileSize: fileSize,
    );
  }
}
