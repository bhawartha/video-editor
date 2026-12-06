import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../domain/models/caption_font.dart';

/// Copies bundled caption TTF fonts into a real filesystem directory once so
/// FFmpeg/libass (`FFmpegKitConfig.setFontDirectoryList`) can resolve them offline
/// identically to Flutter's in-app preview.
class CaptionFontService {
  static String? _cachedDirPath;

  static Future<String?> ensureExportFontsDirectory() async {
    if (_cachedDirPath != null && await Directory(_cachedDirPath!).exists()) {
      return _cachedDirPath;
    }

    try {
      final supportDir = await getApplicationSupportDirectory();
      final fontsDir = Directory(
        '${supportDir.path}${Platform.pathSeparator}caption_fonts',
      );
      if (!await fontsDir.exists()) {
        await fontsDir.create(recursive: true);
      }

      for (final font in CaptionFonts.catalog) {
        final assetPath = font.assetPath;
        if (assetPath == null) continue;

        final fileName = assetPath.split('/').last;
        final targetFile = File(
          '${fontsDir.path}${Platform.pathSeparator}$fileName',
        );

        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );

        final needsWrite =
            !await targetFile.exists() ||
            await targetFile.length() != bytes.length;
        if (needsWrite) {
          await targetFile.writeAsBytes(bytes, flush: true);
        }
      }

      _cachedDirPath = fontsDir.path;
      return fontsDir.path;
    } catch (e) {
      if (kDebugMode) debugPrint('Failed preparing caption fonts: $e');
      return null;
    }
  }
}
