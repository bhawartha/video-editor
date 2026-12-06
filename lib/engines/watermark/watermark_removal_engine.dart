import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/log.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/models/watermark_region.dart';

typedef WatermarkProgressCallback = void Function(double progress, String status);

class WatermarkRemovalEngine {
  static int? _activeSessionId;

  static Future<void> cancelProcessing() async {
    if (_activeSessionId != null) {
      await FFmpegKit.cancel(_activeSessionId!);
      _activeSessionId = null;
    }
  }

  /// Builds FFmpeg filter_complex stages for a list of enabled WatermarkRegions.
  /// Returns `(filterStages, outputLabel)`.
  /// Input stream is assumed to be `[0:v]`.
  static (List<String>, String) buildFilterStages({
    required List<WatermarkRegion> regions,
    required int videoWidth,
    required int videoHeight,
    String inputLabel = '0:v',
  }) {
    final enabled = regions.where((r) => r.isEnabled).toList();
    if (enabled.isEmpty || videoWidth <= 16 || videoHeight <= 16) {
      return ([], inputLabel);
    }

    final List<String> stages = [];
    String currentLabel = inputLabel;

    for (int i = 0; i < enabled.length; i++) {
      final reg = enabled[i];
      // Clamp coordinates safely inside frame with >=1px border for delogo
      final int x = (reg.x * videoWidth)
          .round()
          .clamp(1, max(1, videoWidth - 6));
      final int y = (reg.y * videoHeight)
          .round()
          .clamp(1, max(1, videoHeight - 6));
      int w = (reg.width * videoWidth)
          .round()
          .clamp(4, max(4, videoWidth - x - 1));
      int h = (reg.height * videoHeight)
          .round()
          .clamp(4, max(4, videoHeight - y - 1));

      if (w % 2 != 0 && w > 4) w -= 1;
      if (h % 2 != 0 && h > 4) h -= 1;

      final outLabel = 'wm$i';

      switch (reg.mode) {
        case WatermarkRemovalMode.delogo:
          stages.add('[$currentLabel]delogo=x=$x:y=$y:w=$w:h=$h[$outLabel]');
          break;

        case WatermarkRemovalMode.blur:
          // boxblur requires luma_radius <= min(w, h) / 2 - 1
          final int maxSafeRadius = max(1, (min(w, h) ~/ 2) - 1);
          final int radius = reg.blurStrength.round().clamp(1, maxSafeRadius);
          stages.add(
            '[$currentLabel]split[base$i][cropSrc$i];'
            '[cropSrc$i]crop=$w:$h:$x:$y,boxblur=$radius:2[blurred$i];'
            '[base$i][blurred$i]overlay=$x:$y[$outLabel]',
          );
          break;

        case WatermarkRemovalMode.pixelate:
          final int blockSize = (reg.blurStrength / 1.5).round().clamp(4, 24);
          final int pw = max(2, w ~/ blockSize);
          final int ph = max(2, h ~/ blockSize);
          stages.add(
            '[$currentLabel]split[base$i][cropSrc$i];'
            '[cropSrc$i]crop=$w:$h:$x:$y,'
            'scale=$pw:$ph:flags=neighbor,'
            'scale=$w:$h:flags=neighbor[pix$i];'
            '[base$i][pix$i]overlay=$x:$y[$outLabel]',
          );
          break;

        case WatermarkRemovalMode.patch:
          final rgbHex = (reg.patchColorValue & 0x00FFFFFF)
              .toRadixString(16)
              .padLeft(6, '0')
              .toUpperCase();
          stages.add(
            '[$currentLabel]drawbox=x=$x:y=$y:w=$w:h=$h:color=0x$rgbHex@1.0:t=fill[$outLabel]',
          );
          break;
      }

      currentLabel = outLabel;
    }

    return (stages, currentLabel);
  }

  /// Generates a grayscale PNG mask image at (videoWidth x videoHeight)
  /// with white painted strokes on a black background.
  static Future<String?> generateBrushMaskPng({
    required List<WatermarkBrushStroke> strokes,
    required int videoWidth,
    required int videoHeight,
  }) async {
    if (strokes.isEmpty || videoWidth <= 16 || videoHeight <= 16) {
      return null;
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, videoWidth.toDouble(), videoHeight.toDouble()),
    );

    // Black background (transparent/unmasked in alphamerge)
    canvas.drawRect(
      Rect.fromLTWH(0, 0, videoWidth.toDouble(), videoHeight.toDouble()),
      Paint()..color = const Color(0xFF000000),
    );

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final strokeRadiusPx = (stroke.radius * videoWidth).clamp(4.0, 200.0);
      final paint = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeRadiusPx * 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;

      if (stroke.points.length == 1) {
        final pt = stroke.points.first;
        canvas.drawCircle(
          Offset(pt.x * videoWidth, pt.y * videoHeight),
          strokeRadiusPx,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      } else {
        final path = Path();
        final first = stroke.points.first;
        path.moveTo(first.x * videoWidth, first.y * videoHeight);
        for (int i = 1; i < stroke.points.length; i++) {
          final p = stroke.points[i];
          path.lineTo(p.x * videoWidth, p.y * videoHeight);
        }
        canvas.drawPath(path, paint);
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(videoWidth, videoHeight);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) return null;

    final tempDir = await getTemporaryDirectory();
    final maskPath =
        '${tempDir.path}${Platform.pathSeparator}wm_mask_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File(maskPath);
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return maskPath;
  }

  /// Builds FFmpeg filter_complex stages for brush strokes using an external PNG mask [maskInputIndex:v].
  static (List<String>, String) buildBrushFilterStages({
    required List<WatermarkBrushStroke> strokes,
    required WatermarkRemovalMode mode,
    required double strength,
    required int patchColorValue,
    required int videoWidth,
    required int videoHeight,
    required String inputLabel,
    int maskInputIndex = 1,
  }) {
    if (strokes.isEmpty || videoWidth <= 16 || videoHeight <= 16) {
      return ([], inputLabel);
    }

    // Compute tight bounding box across all strokes (for delogo / patch)
    double minX = 1.0, minY = 1.0, maxX = 0.0, maxY = 0.0;
    double maxR = 0.02;
    for (final s in strokes) {
      if (s.radius > maxR) maxR = s.radius;
      for (final p in s.points) {
        if (p.x < minX) minX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.x > maxX) maxX = p.x;
        if (p.y > maxY) maxY = p.y;
      }
    }
    final padX = maxR + 0.01;
    final padY = (maxR * videoWidth / videoHeight) + 0.01;
    final int bx = ((minX - padX) * videoWidth)
        .round()
        .clamp(1, max(1, videoWidth - 6))
        .toInt();
    final int by = ((minY - padY) * videoHeight)
        .round()
        .clamp(1, max(1, videoHeight - 6))
        .toInt();
    int bw = (((maxX + padX) * videoWidth).round() - bx)
        .clamp(4, max(4, videoWidth - bx - 1))
        .toInt();
    int bh = (((maxY + padY) * videoHeight).round() - by)
        .clamp(4, max(4, videoHeight - by - 1))
        .toInt();
    if (bw % 2 != 0 && bw > 4) bw -= 1;
    if (bh % 2 != 0 && bh > 4) bh -= 1;

    final List<String> stages = [];
    // Soften mask edges slightly so painted removal blends seamlessly
    stages.add('[$maskInputIndex:v]format=gray,gblur=sigma=2.5[bmask]');
    stages.add('[$inputLabel]split[bbase][bsrc]');

    switch (mode) {
      case WatermarkRemovalMode.delogo:
        stages.add('[bsrc]delogo=x=$bx:y=$by:w=$bw:h=$bh,format=yuva420p[bproc]');
        break;

      case WatermarkRemovalMode.blur:
        final int r = strength.round().clamp(2, 30);
        stages.add('[bsrc]boxblur=$r:2,format=yuva420p[bproc]');
        break;

      case WatermarkRemovalMode.pixelate:
        final int blockSize = (strength / 1.5).round().clamp(4, 24);
        final int pw = max(2, videoWidth ~/ blockSize);
        final int ph = max(2, videoHeight ~/ blockSize);
        stages.add(
          '[bsrc]scale=$pw:$ph:flags=neighbor,scale=$videoWidth:$videoHeight:flags=neighbor,format=yuva420p[bproc]',
        );
        break;

      case WatermarkRemovalMode.patch:
        final rgbHex = (patchColorValue & 0x00FFFFFF)
            .toRadixString(16)
            .padLeft(6, '0')
            .toUpperCase();
        stages.add(
          '[bsrc]drawbox=x=$bx:y=$by:w=$bw:h=$bh:color=0x$rgbHex@1.0:t=fill,format=yuva420p[bproc]',
        );
        break;
    }

    stages.add('[bproc][bmask]alphamerge[bmasked]');
    stages.add('[bbase][bmasked]overlay=0:0:shortest=1[wmbout]');
    return (stages, 'wmbout');
  }

  /// Processes the source video to remove watermarks (boxes and/or brush strokes)
  /// and writes a cleaned MP4 for instant in-app preview & fast export.
  static Future<String> processVideoWatermark({
    required String sourceVideoPath,
    required String projectId,
    required List<WatermarkRegion> regions,
    List<WatermarkBrushStroke> brushStrokes = const [],
    WatermarkRemovalMode brushMode = WatermarkRemovalMode.delogo,
    double brushStrength = 14.0,
    int brushPatchColorValue = 0xFF000000,
    required int videoWidth,
    required int videoHeight,
    required int totalDurationMs,
    WatermarkProgressCallback? onProgress,
  }) async {
    final enabled = regions.where((r) => r.isEnabled).toList();
    if (enabled.isEmpty && brushStrokes.isEmpty) {
      throw Exception('No active watermark boxes or brush marks to process.');
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final cleanDir = Directory(
      '${docsDir.path}${Platform.pathSeparator}cleaned_videos',
    );
    if (!await cleanDir.exists()) {
      await cleanDir.create(recursive: true);
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath =
        '${cleanDir.path}${Platform.pathSeparator}clean_${projectId}_$timestamp.mp4';

    onProgress?.call(0.05, 'Preparing watermark removal...');

    String? maskPngPath;
    try {
      if (brushStrokes.isNotEmpty) {
        maskPngPath = await generateBrushMaskPng(
          strokes: brushStrokes,
          videoWidth: videoWidth,
          videoHeight: videoHeight,
        );
      }

      final List<String> allStages = [];
      String currentLabel = '0:v';

      if (enabled.isNotEmpty) {
        final (boxStages, boxOut) = buildFilterStages(
          regions: enabled,
          videoWidth: videoWidth,
          videoHeight: videoHeight,
          inputLabel: currentLabel,
        );
        allStages.addAll(boxStages);
        currentLabel = boxOut;
      }

      if (maskPngPath != null) {
        final (brushStages, brushOut) = buildBrushFilterStages(
          strokes: brushStrokes,
          mode: brushMode,
          strength: brushStrength,
          patchColorValue: brushPatchColorValue,
          videoWidth: videoWidth,
          videoHeight: videoHeight,
          inputLabel: currentLabel,
          maskInputIndex: 1,
        );
        allStages.addAll(brushStages);
        currentLabel = brushOut;
      }

      final maskInputArg =
          maskPngPath != null ? '-loop 1 -i "$maskPngPath" ' : '';
      final filterComplex = allStages.join(';');
      final command =
          '-y -i "$sourceVideoPath" '
          '$maskInputArg'
          '-filter_complex "$filterComplex" '
          '-map "[$currentLabel]" -map "0:a?" '
          '-c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p '
          '-c:a copy '
          '"$outputPath"';

    final int durationMs = totalDurationMs > 0 ? totalDurationMs : 15000;
    onProgress?.call(0.10, 'Removing watermark (10%)...');

    final completer = Completer<FFmpegSession>();

    final session = await FFmpegKit.executeAsync(
      command,
      (FFmpegSession completedSession) {
        if (!completer.isCompleted) {
          completer.complete(completedSession);
        }
      },
      (Log log) {
        final msg = log.getMessage();
        final timeMatch = RegExp(r'time=(\d+):(\d+):(\d+\.\d+)').firstMatch(msg);
        if (timeMatch != null && durationMs > 0) {
          final hours = int.tryParse(timeMatch.group(1) ?? '0') ?? 0;
          final mins = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
          final secs = double.tryParse(timeMatch.group(3) ?? '0.0') ?? 0.0;
          final currentMs =
              (hours * 3600000) + (mins * 60000) + (secs * 1000).toInt();
          if (currentMs > 0) {
            final progress = (0.10 + (currentMs / durationMs) * 0.88)
                .clamp(0.10, 0.98);
            final pct = (progress * 100).toInt();
            onProgress?.call(progress, 'Removing watermark ($pct%)...');
          }
        }
      },
      (Statistics stats) {
        final currentMs = stats.getTime();
        if (currentMs > 0 && durationMs > 0) {
          final progress = (0.10 + (currentMs / durationMs) * 0.88)
              .clamp(0.10, 0.98);
          final pct = (progress * 100).toInt();
          onProgress?.call(progress, 'Removing watermark ($pct%)...');
        }
      },
    );

    _activeSessionId = session.getSessionId();
    final finishedSession = await completer.future;
    _activeSessionId = null;

    final returnCode = await finishedSession.getReturnCode();
    if (ReturnCode.isSuccess(returnCode)) {
      final outFile = File(outputPath);
      if (await outFile.exists() && await outFile.length() > 0) {
        onProgress?.call(1.0, 'Watermark removed!');
        return outputPath;
      }
      throw Exception('Watermark removal produced an empty file.');
    } else if (ReturnCode.isCancel(returnCode)) {
      throw Exception('Watermark removal was cancelled.');
    } else {
      final logs = await finishedSession.getAllLogsAsString();
      String errorSnippet = 'Watermark removal failed';
      if (logs != null && logs.isNotEmpty) {
        final lines = logs.trim().split('\n');
        errorSnippet = lines.length > 6
            ? lines.sublist(lines.length - 6).join('\n')
            : logs;
      }
      throw Exception(errorSnippet);
    }
    } finally {
      if (maskPngPath != null) {
        try {
          final f = File(maskPngPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }
}
