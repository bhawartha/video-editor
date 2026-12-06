import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/log.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/models/editor_effects.dart';
import '../../domain/models/project_model.dart';
import '../../services/caption_font_service.dart';
import '../../services/gallery_bridge.dart';
import '../watermark/watermark_removal_engine.dart';
import 'ass_subtitle_generator.dart';

enum ExportResolution {
  original('Original', 'Source Resolution'),
  p720('720p HD', '720 x 1280'),
  p1080('1080p FHD', '1080 x 1920 (Recommended)'),
  p1440('1440p 2K', '1440 x 2560'),
  p2160('2160p 4K', '2160 x 3840');

  final String label;
  final String dimensions;
  const ExportResolution(this.label, this.dimensions);
}

enum ExportQuality {
  high('High Quality', 18, 'Highest visual fidelity (larger file)'),
  balanced('Balanced', 23, 'Optimal balance of speed & quality'),
  fast('Fast Export', 28, 'Smaller file size, quick processing');

  final String label;
  final int crf;
  final String description;
  const ExportQuality(this.label, this.crf, this.description);
}

typedef ExportProgressCallback = void Function(double progress, String status);

class VideoExportEngine {
  static int? _activeSessionId;

  /// Cancels any currently executing video export session
  static Future<void> cancelExport() async {
    if (_activeSessionId != null) {
      await FFmpegKit.cancel(_activeSessionId!);
      _activeSessionId = null;
    }
  }

  /// Exports project to high-quality MP4 with burned-in synchronized captions
  static Future<String> exportVideo({
    required ProjectModel project,
    ExportResolution resolution = ExportResolution.p1080,
    ExportQuality quality = ExportQuality.high,
    int fps = 30,
    ExportProgressCallback? onProgress,
  }) async {
    if (project.clips.isEmpty) {
      throw Exception('Project does not contain any video clips to export.');
    }

    final primaryClip = project.clips.first;
    final sourceVideoFile = File(primaryClip.filePath);
    if (!await sourceVideoFile.exists()) {
      throw Exception(
        'Source video file not found at: ${primaryClip.filePath}',
      );
    }

    // Use pre-cleaned video if available, otherwise apply watermark filters during export
    bool applyBoxWatermarks = project.watermarkRegions.any((w) => w.isEnabled);
    bool applyBrushWatermarks = project.watermarkBrushStrokes.isNotEmpty;
    if (project.cleanedVideoPath != null &&
        await File(project.cleanedVideoPath!).exists()) {
      applyBoxWatermarks = false;
      applyBrushWatermarks = false;
    }

    String? brushMaskPngPath;
    if (applyBrushWatermarks) {
      brushMaskPngPath = await WatermarkRemovalEngine.generateBrushMaskPng(
        strokes: project.watermarkBrushStrokes,
        videoWidth: primaryClip.width,
        videoHeight: primaryClip.height,
      );
      if (brushMaskPngPath == null) {
        applyBrushWatermarks = false;
      }
    }

    onProgress?.call(0.02, 'Preparing export pipeline...');

    // Determine target width & height based on aspect ratio & resolution
    final dimensions = _calculateTargetDimensions(
      resolution: resolution,
      aspectRatio: project.aspectRatio,
      sourceWidth: primaryClip.width,
      sourceHeight: primaryClip.height,
    );

    final outWidth = dimensions.$1;
    final outHeight = dimensions.$2;

    // 1. Generate ASS Subtitle File for frame-accurate burn-in
    onProgress?.call(0.08, 'Generating stylized subtitle tracks...');
    String? assFilePath;
    if (project.captions.isNotEmpty) {
      assFilePath = await AssSubtitleGenerator.generateAssFile(
        sentences: project.captions,
        style: project.captionStyle,
        videoWidth: outWidth,
        videoHeight: outHeight,
      );
    }

    // Ensure bundled caption fonts & system fonts directory are initialized for libass
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final customFontsDir =
            await CaptionFontService.ensureExportFontsDirectory();
        final fontDirs = <String>[
          ?customFontsDir,
          if (Platform.isAndroid) '/system/fonts',
        ];
        await FFmpegKitConfig.setFontDirectoryList(fontDirs);
      } catch (e) {
        if (kDebugMode) debugPrint('Could not set font directory: $e');
      }
    }

    // 2. Resolve destination path (Public Movies/VidioEditor gallery folder or fallback)
    final outputFilePath = await _resolveOutputPath();

    try {
      // 3. Assemble unified FFmpeg filtergraph matching exact in-app edits
      onProgress?.call(0.12, 'Configuring video render graph...');
      final int targetFps = fps > 0 ? fps : 30;
      final bool isOriginalRes = (resolution == ExportResolution.original);
      final int renderW = isOriginalRes ? primaryClip.width : outWidth;
      final int renderH = isOriginalRes ? primaryClip.height : outHeight;

      final List<String> inputs = [];
      final List<String> allStages = [];
      final clips = project.clips;

      // Check Background Music
      final bgMusicPath = project.audio.bgMusicPath;
      final bool hasBgMusic =
          bgMusicPath != null && await File(bgMusicPath).exists();

      // Build per-clip trimmed, speed-adjusted, normalized streams
      final List<double> clipDurationsSec = [];
      for (int i = 0; i < clips.length; i++) {
        final clip = clips[i];
        final String clipPath =
            (i == 0 && !applyBoxWatermarks && !applyBrushWatermarks &&
                    project.cleanedVideoPath != null &&
                    await File(project.cleanedVideoPath!).exists())
                ? project.cleanedVideoPath!
                : clip.filePath;

        String trimArg = '';
        if (clip.trimStartMs > 0 ||
            (clip.trimEndMs > 0 && clip.trimEndMs < clip.sourceDurationMs)) {
          final ss = (clip.trimStartMs / 1000.0).toStringAsFixed(3);
          final rawDur = ((clip.trimEndMs - clip.trimStartMs) / 1000.0)
              .clamp(0.2, 36000.0);
          trimArg = '-ss $ss -t ${rawDur.toStringAsFixed(3)} ';
        }
        inputs.add('$trimArg-i "$clipPath"');

        final double spd = clip.speed.clamp(0.5, 2.0);
        final double effDurSec = math.max(
          0.2,
          (clip.effectiveDurationMs > 0
                  ? clip.effectiveDurationMs
                  : clip.sourceDurationMs) /
              1000.0,
        );
        clipDurationsSec.add(effDurSec);

        final List<String> vChain = ['setpts=PTS-STARTPTS'];
        if ((spd - 1.0).abs() > 0.01) {
          vChain.add('setpts=PTS/${spd.toStringAsFixed(2)}');
        }
        vChain.add(
          'scale=$renderW:$renderH:force_original_aspect_ratio=decrease:flags=lanczos,'
          'pad=$renderW:$renderH:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=$targetFps,format=yuv420p',
        );
        allStages.add('[$i:v]${vChain.join(',')}[vc$i]');

        if (!project.isOriginalAudioMuted) {
          final List<String> aChain = ['asetpts=PTS-STARTPTS'];
          if ((spd - 1.0).abs() > 0.01) {
            aChain.add('atempo=${spd.toStringAsFixed(2)}');
          }
          allStages.add('[$i:a]${aChain.join(',')}[ac$i]');
        }
      }

      // Extra inputs: Brush PNG mask & Background Music
      int nextInputIdx = clips.length;
      int? maskInputIdx;
      if (applyBrushWatermarks && brushMaskPngPath != null) {
        inputs.add('-loop 1 -i "$brushMaskPngPath"');
        maskInputIdx = nextInputIdx++;
      }
      int? musicInputIdx;
      if (hasBgMusic) {
        inputs.add('-stream_loop -1 -i "$bgMusicPath"');
        musicInputIdx = nextInputIdx++;
      }

      // Join multiple clips with per-clip transitions (xfade / concat)
      String currentVideoLabel = 'vc0';
      String currentAudioLabel = 'ac0';
      double totalVideoDurSec = clipDurationsSec.first;

      if (clips.length > 1) {
        for (int i = 0; i < clips.length - 1; i++) {
          final nextIdx = i + 1;
          final tType = clips[i].transitionOut;
          final outV = 'vjoin$i';
          final outA = 'ajoin$i';

          if (tType == VideoTransitionType.none) {
            if (project.isOriginalAudioMuted) {
              allStages.add(
                '[$currentVideoLabel][vc$nextIdx]concat=n=2:v=1:a=0[$outV]',
              );
            } else {
              allStages.add(
                '[$currentVideoLabel][$currentAudioLabel][vc$nextIdx][ac$nextIdx]'
                'concat=n=2:v=1:a=1[$outV][$outA]',
              );
            }
            totalVideoDurSec += clipDurationsSec[nextIdx];
          } else {
            final double maxTrans = math.min(
              totalVideoDurSec - 0.1,
              clipDurationsSec[nextIdx] - 0.1,
            );
            final double transDur = clips[i]
                .transitionDurationSec
                .clamp(0.2, math.max(0.2, maxTrans));
            final double offset = math.max(0.0, totalVideoDurSec - transDur);
            allStages.add(
              '[$currentVideoLabel][vc$nextIdx]xfade=transition=${tType.xfadeName}:'
              'duration=${transDur.toStringAsFixed(2)}:offset=${offset.toStringAsFixed(2)}[$outV]',
            );
            if (!project.isOriginalAudioMuted) {
              allStages.add(
                '[$currentAudioLabel][ac$nextIdx]acrossfade=d=${transDur.toStringAsFixed(2)}[$outA]',
              );
            }
            totalVideoDurSec = offset + clipDurationsSec[nextIdx];
          }

          currentVideoLabel = outV;
          currentAudioLabel = outA;
        }
      }

      // Apply Box & Brush Watermark Removal on normalized video
      if (applyBoxWatermarks) {
        final (wmStages, wmOutLabel) = WatermarkRemovalEngine.buildFilterStages(
          regions: project.watermarkRegions,
          videoWidth: renderW,
          videoHeight: renderH,
          inputLabel: currentVideoLabel,
        );
        allStages.addAll(wmStages);
        currentVideoLabel = wmOutLabel;
      }

      if (applyBrushWatermarks && maskInputIdx != null) {
        final (
          brushStages,
          brushOutLabel,
        ) = WatermarkRemovalEngine.buildBrushFilterStages(
          strokes: project.watermarkBrushStrokes,
          mode: project.brushRemovalMode,
          strength: project.brushStrength,
          patchColorValue: project.brushPatchColorValue,
          videoWidth: renderW,
          videoHeight: renderH,
          inputLabel: currentVideoLabel,
          maskInputIndex: maskInputIdx,
        );
        allStages.addAll(brushStages);
        currentVideoLabel = brushOutLabel;
      }

      // Apply VN Beats Slide 01 Effects (3-tile mirrored panorama + eased crop)
      for (int k = 0; k < project.videoEffects.length; k++) {
        final fx = project.videoEffects[k];
        final s = (fx.startMs / 1000.0).toStringAsFixed(3);
        final e = (fx.endMs / 1000.0).toStringAsFixed(3);
        final d = math.max(0.15, (fx.endMs - fx.startMs) / 1000.0)
            .toStringAsFixed(3);
        final outFx = 'vfx$k';
        allStages.add(
          '[$currentVideoLabel]split=3[s0_$k][s1_$k][s2_$k];'
          '[s1_$k]hflip[sm_$k];'
          '[s0_$k][sm_$k][s2_$k]hstack=inputs=3[sp_$k];'
          "[sp_$k]crop=w=$renderW:h=$renderH:x='if(between(t,$s,$e),$renderW*(1-cos(PI*(t-$s)/$d)),0)':y=0[$outFx]",
        );
        currentVideoLabel = outFx;
      }

      // Burn-in ASS Subtitles on top (matches app Stack order)
      if (assFilePath != null) {
        final sanitizedAss = assFilePath.replaceAll('\\', '/');
        allStages.add('[$currentVideoLabel]ass=$sanitizedAss[vsub]');
        currentVideoLabel = 'vsub';
      }

      // Audio Mixing (Original Volume / Mute + Background Music with trim & delay)
      String audioMapAndCodec = '';
      if (hasBgMusic && musicInputIdx != null) {
        final bgVol = project.audio.bgMusicVolume.toStringAsFixed(2);
        final delayMs = project.audio.bgMusicStartMs;
        final endMs = project.audio.bgMusicEndMs;
        String trimBgFilter = '';
        if (endMs != null && endMs > delayMs) {
          final durSec = math.max(0.3, (endMs - delayMs) / 1000.0);
          trimBgFilter =
              'atrim=0:${durSec.toStringAsFixed(2)},asetpts=PTS-STARTPTS,';
        }
        final delayFilter = delayMs > 0 ? 'adelay=$delayMs|$delayMs,' : '';

        if (project.isOriginalAudioMuted) {
          allStages.add(
            '[$musicInputIdx:a]$trimBgFilter${delayFilter}volume=$bgVol,apad[abgpad]',
          );
          allStages.add(
            '[abgpad]atrim=0:${totalVideoDurSec.toStringAsFixed(3)}[aout]',
          );
        } else {
          final origVol = project.originalAudioVolume.toStringAsFixed(2);
          allStages.add('[$currentAudioLabel]volume=$origVol[aorig]');
          allStages.add(
            '[$musicInputIdx:a]$trimBgFilter${delayFilter}volume=$bgVol[abg]',
          );
          allStages.add(
            '[aorig][abg]amix=inputs=2:duration=first:dropout_transition=0:normalize=0[aout]',
          );
        }
        audioMapAndCodec = '-map "[aout]" -c:a aac -b:a 192k';
      } else if (project.isOriginalAudioMuted) {
        audioMapAndCodec = '-an';
      } else {
        final origVol = project.originalAudioVolume.toStringAsFixed(2);
        allStages.add('[$currentAudioLabel]volume=$origVol[aout]');
        audioMapAndCodec = '-map "[aout]" -c:a aac -b:a 192k';
      }

      final filterComplex = allStages.join(';');

      // Full FFmpeg encoding command
      final command =
          '-y ${inputs.join(' ')} '
          '-filter_complex "$filterComplex" '
          '-map "[$currentVideoLabel]" $audioMapAndCodec '
          '-c:v libx264 -preset veryfast -crf ${quality.crf} -pix_fmt yuv420p '
          '-r $targetFps '
          '"$outputFilePath"';

      int totalDurationMs = project.totalDurationMs;
      if (totalDurationMs <= 0) {
        totalDurationMs = primaryClip.effectiveDurationMs;
      }
      if (totalDurationMs <= 0) {
        totalDurationMs = primaryClip.sourceDurationMs;
      }
      if (totalDurationMs <= 0 && project.captions.isNotEmpty) {
        totalDurationMs = project.captions.last.endMs + 1000;
      }
      if (totalDurationMs <= 0) {
        totalDurationMs = 15000;
      }

      onProgress?.call(0.15, 'Rendering video frames (15%)...');

      final completer = Completer<FFmpegSession>();

      final session = await FFmpegKit.executeAsync(
        command,
        (FFmpegSession completedSession) {
          if (!completer.isCompleted) {
            completer.complete(completedSession);
          }
        },
        (Log log) {
          // Backup progress parsing directly from FFmpeg console output
          final msg = log.getMessage();
          final timeMatch = RegExp(
            r'time=(\d+):(\d+):(\d+\.\d+)',
          ).firstMatch(msg);
          if (timeMatch != null && totalDurationMs > 0) {
            final hours = int.tryParse(timeMatch.group(1) ?? '0') ?? 0;
            final mins = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
            final secs = double.tryParse(timeMatch.group(3) ?? '0.0') ?? 0.0;
            final currentMs =
                (hours * 3600000) + (mins * 60000) + (secs * 1000).toInt();
            if (currentMs > 0) {
              final progress = (0.15 + (currentMs / totalDurationMs) * 0.80)
                  .clamp(0.15, 0.95);
              final percent = (progress * 100).toInt();
              onProgress?.call(
                progress,
                'Rendering video frames ($percent%)...',
              );
            }
          }
        },
        (Statistics stats) {
          final currentMs = stats.getTime();
          if (currentMs > 0 && totalDurationMs > 0) {
            final progress = (0.15 + (currentMs / totalDurationMs) * 0.80)
                .clamp(0.15, 0.95);
            final percent = (progress * 100).toInt();
            onProgress?.call(progress, 'Rendering video frames ($percent%)...');
          }
        },
      );

      _activeSessionId = session.getSessionId();

      // Await until FFmpeg execution actually finishes!
      final finishedSession = await completer.future;
      _activeSessionId = null;

      final returnCode = await finishedSession.getReturnCode();

      if (ReturnCode.isSuccess(returnCode)) {
        final outFile = File(outputFilePath);
        if (await outFile.exists() && await outFile.length() > 0) {
          onProgress?.call(0.96, 'Saving video to device Gallery (96%)...');
          final galleryPath = await GalleryBridge.saveVideoToGallery(
            outputFilePath,
          );
          onProgress?.call(1.0, 'Export complete (100%)!');
          return galleryPath;
        } else {
          throw Exception('Export generated an empty or missing output file.');
        }
      } else if (ReturnCode.isCancel(returnCode)) {
        throw Exception('Export was cancelled by user.');
      } else {
        final logs = await finishedSession.getAllLogsAsString();
        String errorSnippet = 'FFmpeg render failed';
        if (logs != null && logs.isNotEmpty) {
          final lines = logs.trim().split('\n');
          final tail = lines.length > 6
              ? lines.sublist(lines.length - 6).join('\n')
              : logs;
          errorSnippet = tail;
        }
        throw Exception(errorSnippet);
      }
    } finally {
      // Clean up temporary ASS and mask files
      if (assFilePath != null) {
        try {
          final assFile = File(assFilePath);
          if (await assFile.exists()) {
            await assFile.delete();
          }
        } catch (_) {}
      }
      if (brushMaskPngPath != null) {
        try {
          final maskFile = File(brushMaskPngPath);
          if (await maskFile.exists()) {
            await maskFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Calculates export dimensions maintaining aspect ratio
  static (int, int) _calculateTargetDimensions({
    required ExportResolution resolution,
    required ProjectAspectRatio aspectRatio,
    required int sourceWidth,
    required int sourceHeight,
  }) {
    if (resolution == ExportResolution.original &&
        sourceWidth > 0 &&
        sourceHeight > 0) {
      // Ensure dimensions are even numbers for x264 compatibility
      final w = sourceWidth.isEven ? sourceWidth : sourceWidth - 1;
      final h = sourceHeight.isEven ? sourceHeight : sourceHeight - 1;
      return (w, h);
    }

    final isVertical = (aspectRatio == ProjectAspectRatio.vertical9x16);
    final isSquare = (aspectRatio == ProjectAspectRatio.square1x1);

    int targetLongSide;
    switch (resolution) {
      case ExportResolution.original:
      case ExportResolution.p1080:
        targetLongSide = 1920;
        break;
      case ExportResolution.p720:
        targetLongSide = 1280;
        break;
      case ExportResolution.p1440:
        targetLongSide = 2560;
        break;
      case ExportResolution.p2160:
        targetLongSide = 3840;
        break;
    }

    if (isSquare) {
      final side = targetLongSide == 3840
          ? 2160
          : (targetLongSide == 2560 ? 1440 : 1080);
      return (side, side);
    } else if (isVertical) {
      // 9:16 vertical
      final w = ((targetLongSide * 9) / 16).round();
      return (w.isEven ? w : w - 1, targetLongSide);
    } else {
      // 16:9 landscape
      final h = ((targetLongSide * 9) / 16).round();
      return (targetLongSide, h.isEven ? h : h - 1);
    }
  }

  /// Resolves the destination file path in public Movies/VidioEditor gallery directory
  static Future<String> _resolveOutputPath() async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filename = 'Vidio_$timestamp.mp4';

    if (Platform.isAndroid) {
      // Primary public Movies path
      final moviesDir = Directory('/storage/emulated/0/Movies/VidioEditor');
      try {
        if (!await moviesDir.exists()) {
          await moviesDir.create(recursive: true);
        }
        return '${moviesDir.path}/$filename';
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Could not create public Movies directory: $e');
        }
      }

      // External storage directory fallback
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final exportDir = Directory('${extDir.path}/VidioEditor');
        if (!await exportDir.exists()) {
          await exportDir.create(recursive: true);
        }
        return '${exportDir.path}/$filename';
      }
    }

    // Default application documents directory fallback
    final docsDir = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${docsDir.path}/exports');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    return '${exportDir.path}/$filename';
  }
}
