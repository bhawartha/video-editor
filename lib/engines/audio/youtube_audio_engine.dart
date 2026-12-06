import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/log.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

typedef YoutubeConvertProgress = void Function(double progress, String status);

class YoutubeAudioResult {
  final String localMp3Path;
  final String suggestedFileName;
  final String title;
  final String author;
  final Duration? duration;

  const YoutubeAudioResult({
    required this.localMp3Path,
    required this.suggestedFileName,
    required this.title,
    required this.author,
    this.duration,
  });
}

class _DownloadedMedia {
  final String filePath;
  final String title;
  final String author;
  final Duration? duration;

  const _DownloadedMedia({
    required this.filePath,
    required this.title,
    required this.author,
    this.duration,
  });
}

class YoutubeAudioEngine {
  static bool _isCancelled = false;
  static int? _activeFfmpegSessionId;
  static YoutubeExplode? _activeYt;
  static HttpClient? _activeHttpClient;

  static Future<void> cancel() async {
    _isCancelled = true;
    try {
      _activeHttpClient?.close(force: true);
    } catch (_) {}
    _activeHttpClient = null;
    try {
      _activeYt?.close();
    } catch (_) {}
    _activeYt = null;
    if (_activeFfmpegSessionId != null) {
      await FFmpegKit.cancel(_activeFfmpegSessionId!);
      _activeFfmpegSessionId = null;
    }
  }

  static String? extractVideoId(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;

    final parsed = VideoId.parseVideoId(trimmed);
    if (parsed != null) return parsed;

    // Handle mobile-shared YouTube Shorts links with ?si=... query params
    final shortsMatch = RegExp(
      r'youtube\..+?/shorts/([A-Za-z0-9_-]{11})(?:\?|&|/|$)',
    ).firstMatch(trimmed);
    return shortsMatch?.group(1);
  }

  static String sanitizeFileName(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      return 'YouTube_Audio_${DateTime.now().millisecondsSinceEpoch}';
    }
    return cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned;
  }

  /// Extracts YouTube video info, downloads an unrestricted stream (prioritizing
  /// Android muxed itag=18 which bypasses YouTube's 1MB adaptive PO-token 403 block),
  /// and converts its audio track to MP3 via FFmpegKit.
  static Future<YoutubeAudioResult> convertYoutubeLinkToMp3({
    required String url,
    YoutubeConvertProgress? onProgress,
  }) async {
    _isCancelled = false;
    final videoIdStr = extractVideoId(url);
    if (videoIdStr == null) {
      throw Exception('Could not recognize a valid YouTube link or video ID.');
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final ytDir = Directory(
      '${docsDir.path}${Platform.pathSeparator}youtube_audio',
    );
    if (!await ytDir.exists()) {
      await ytDir.create(recursive: true);
    }

    final ts = DateTime.now().millisecondsSinceEpoch;
    String? rawMediaPath;

    try {
      onProgress?.call(0.06, 'Connecting to YouTube...');

      var media = await _tryDirectInnertubeDownload(
        videoIdStr: videoIdStr,
        ytDir: ytDir,
        ts: ts,
        onProgress: onProgress,
      );

      media ??= await _fallbackYoutubeExplodeDownload(
        videoIdStr: videoIdStr,
        ytDir: ytDir,
        ts: ts,
        onProgress: onProgress,
      );

      rawMediaPath = media.filePath;
      if (_isCancelled) throw Exception('Conversion cancelled.');

      final safeName = sanitizeFileName(media.title);
      final mp3Path =
          '${ytDir.path}${Platform.pathSeparator}${safeName}_$ts.mp3';
      final durationMs = media.duration?.inMilliseconds ?? 180000;

      onProgress?.call(0.66, 'Converting to MP3...');
      await _transcodeToMp3(
        inputPath: rawMediaPath,
        outputPath: mp3Path,
        durationMs: durationMs,
        onProgress: onProgress,
      );

      if (_isCancelled) throw Exception('Conversion cancelled.');

      final outFile = File(mp3Path);
      if (!await outFile.exists() || await outFile.length() == 0) {
        throw Exception('MP3 conversion produced an empty file.');
      }

      onProgress?.call(1.0, 'MP3 Ready!');
      return YoutubeAudioResult(
        localMp3Path: mp3Path,
        suggestedFileName: safeName,
        title: media.title,
        author: media.author,
        duration: media.duration,
      );
    } finally {
      if (rawMediaPath != null) {
        try {
          final f = File(rawMediaPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  /// Fast single-roundtrip Innertube player fetch + full direct CDN download.
  /// Prioritizes muxed formats (e.g. itag 18) because YouTube serves them with
  /// HTTP 200 at full speed without PO-token 1MB 403 truncation.
  static Future<_DownloadedMedia?> _tryDirectInnertubeDownload({
    required String videoIdStr,
    required Directory ytDir,
    required int ts,
    YoutubeConvertProgress? onProgress,
  }) async {
    final clientConfigs = <(String, Map<String, dynamic>)>[
      (
        'Android Client',
        YoutubeApiClient.androidSdkless.payload['context']!['client']
            as Map<String, dynamic>,
      ),
      (
        'Android Fallback',
        YoutubeApiClient.android.payload['context']!['client']
            as Map<String, dynamic>,
      ),
      (
        'Android VR',
        YoutubeApiClient.androidVr.payload['context']!['client']
            as Map<String, dynamic>,
      ),
    ];

    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    _activeHttpClient = http;

    try {
      for (final cfg in clientConfigs) {
        if (_isCancelled) throw Exception('Conversion cancelled.');
        final clientMap = cfg.$2;
        final ua = clientMap['userAgent'] as String?;

        try {
          onProgress?.call(0.10, 'Fetching stream (${cfg.$1})...');
          final req = await http.postUrl(
            Uri.parse(
              'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
            ),
          );
          if (ua != null) {
            req.headers.set(HttpHeaders.userAgentHeader, ua);
          }
          req.headers.set(
            'X-Youtube-Client-Name',
            '${clientMap['clientName'] ?? 'ANDROID'}',
          );
          req.headers.set(
            'X-Youtube-Client-Version',
            '${clientMap['clientVersion'] ?? '20.10.38'}',
          );
          req.headers.set('Origin', 'https://www.youtube.com');
          req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
          req.write(
            jsonEncode({
              'context': {'client': clientMap},
              'videoId': videoIdStr,
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          );

          final resp = await req.close().timeout(const Duration(seconds: 8));
          if (resp.statusCode != 200) continue;

          final jsonStr = await resp
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 8));
          final payload = jsonDecode(jsonStr) as Map<String, dynamic>;

          final playability =
              payload['playabilityStatus'] as Map<String, dynamic>?;
          if (playability?['status'] != 'OK') continue;

          final vd = payload['videoDetails'] as Map<String, dynamic>?;
          final title =
              (vd?['title'] as String?)?.trim().isNotEmpty == true
                  ? (vd!['title'] as String).trim()
                  : 'YouTube_Audio_$videoIdStr';
          final author =
              (vd?['author'] as String?)?.trim().isNotEmpty == true
                  ? (vd!['author'] as String).trim()
                  : 'YouTube';
          final secs = int.tryParse('${vd?['lengthSeconds'] ?? ''}');
          final duration = secs != null ? Duration(seconds: secs) : null;

          final streamingData =
              payload['streamingData'] as Map<String, dynamic>?;
          final formatsRaw = (streamingData?['formats'] as List?) ?? const [];
          final directMuxed = formatsRaw
              .whereType<Map<String, dynamic>>()
              .where((f) => f['url'] is String && (f['url'] as String).isNotEmpty)
              .toList();

          if (directMuxed.isEmpty) continue;

          // Prefer itag 18 (360p MP4 with AAC audio — lightweight and reliable)
          directMuxed.sort((a, b) {
            final aScore = a['itag'] == 18 ? 0 : 1;
            final bScore = b['itag'] == 18 ? 0 : 1;
            return aScore.compareTo(bScore);
          });

          for (final fmt in directMuxed) {
            if (_isCancelled) throw Exception('Conversion cancelled.');
            final rawUrl = fmt['url'] as String;
            final mime = (fmt['mimeType'] as String?) ?? 'audio/mp4';
            final ext = mime.contains('webm') ? 'webm' : 'mp4';
            final outPath =
                '${ytDir.path}${Platform.pathSeparator}yt_raw_$ts.$ext';
            final hintBytes = int.tryParse('${fmt['contentLength'] ?? ''}') ?? 0;

            final ok = await _streamDirectUrl(
              http: http,
              url: Uri.parse(rawUrl),
              userAgent: ua,
              outFile: File(outPath),
              hintTotalBytes: hintBytes,
              onProgress: onProgress,
            );

            if (ok) {
              return _DownloadedMedia(
                filePath: outPath,
                title: title,
                author: author,
                duration: duration,
              );
            }
          }
        } catch (e) {
          if (_isCancelled) rethrow;
        }
      }
      return null;
    } finally {
      if (identical(_activeHttpClient, http)) {
        _activeHttpClient = null;
      }
      try {
        http.close(force: true);
      } catch (_) {}
    }
  }

  static Future<bool> _streamDirectUrl({
    required HttpClient http,
    required Uri url,
    required String? userAgent,
    required File outFile,
    required int hintTotalBytes,
    YoutubeConvertProgress? onProgress,
  }) async {
    IOSink? sink;
    try {
      final dlReq = await http.getUrl(url);
      if (userAgent != null) {
        dlReq.headers.set(HttpHeaders.userAgentHeader, userAgent);
      }
      final dlResp = await dlReq.close().timeout(const Duration(seconds: 10));
      if (dlResp.statusCode < 200 || dlResp.statusCode >= 300) {
        await dlResp.drain<void>().catchError((_) {});
        return false;
      }

      final totalBytes =
          dlResp.contentLength > 0 ? dlResp.contentLength : hintTotalBytes;
      sink = outFile.openWrite();

      onProgress?.call(0.18, 'Downloading audio stream...');
      int downloaded = 0;
      int lastReportedBytes = 0;

      await for (final chunk in dlResp.timeout(const Duration(seconds: 15))) {
        if (_isCancelled) throw Exception('Conversion cancelled.');
        sink.add(chunk);
        downloaded += chunk.length;
        if (downloaded - lastReportedBytes >= 65536 || downloaded == totalBytes) {
          lastReportedBytes = downloaded;
          _reportDownloadProgress(downloaded, totalBytes, onProgress);
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (!await outFile.exists() || await outFile.length() == 0) {
        return false;
      }
      if (totalBytes > 0 && await outFile.length() < totalBytes * 0.95) {
        // Incomplete download (e.g. CDN cut connection early)
        await outFile.delete().catchError((_) => outFile);
        return false;
      }
      _reportDownloadProgress(downloaded, totalBytes, onProgress);
      return true;
    } catch (e) {
      if (_isCancelled) rethrow;
      if (await outFile.exists()) {
        await outFile.delete().catchError((_) => outFile);
      }
      return false;
    } finally {
      if (sink != null) {
        await sink.close().catchError((_) {});
      }
    }
  }

  /// Fallback via YoutubeExplode (TV client with watch page) if direct Innertube failed.
  static Future<_DownloadedMedia> _fallbackYoutubeExplodeDownload({
    required String videoIdStr,
    required Directory ytDir,
    required int ts,
    YoutubeConvertProgress? onProgress,
  }) async {
    if (_isCancelled) throw Exception('Conversion cancelled.');
    onProgress?.call(0.14, 'Trying alternate extractor...');

    final yt = YoutubeExplode();
    _activeYt = yt;
    try {
      final videoId = VideoId(videoIdStr);
      final video = await yt.videos
          .get(videoId)
          .timeout(const Duration(seconds: 10))
          .then<Video?>((v) => v)
          .catchError((_) => null);

      final manifest = await yt.videos.streamsClient
          .getManifest(
            videoId,
            ytClients: [YoutubeApiClient.tv],
            requireWatchPage: true,
          )
          .timeout(const Duration(seconds: 12));

      if (_isCancelled) throw Exception('Conversion cancelled.');

      final StreamInfo? chosen = manifest.muxed.isNotEmpty
          ? manifest.muxed.sortByVideoQuality().last
          : (manifest.audioOnly.isNotEmpty
              ? manifest.audioOnly.withHighestBitrate()
              : null);

      if (chosen == null) {
        throw Exception(
          'No downloadable stream found for this YouTube video.',
        );
      }

      final ext = chosen.container.name;
      final outPath = '${ytDir.path}${Platform.pathSeparator}yt_raw_$ts.$ext';
      final outFile = File(outPath);
      final sink = outFile.openWrite();
      final totalBytes = chosen.size.totalBytes;
      int downloaded = 0;

      try {
        onProgress?.call(0.18, 'Downloading audio...');
        await for (final chunk in yt.videos.streamsClient
            .get(chosen)
            .timeout(const Duration(seconds: 20))) {
          if (_isCancelled) throw Exception('Conversion cancelled.');
          sink.add(chunk);
          downloaded += chunk.length;
          _reportDownloadProgress(downloaded, totalBytes, onProgress);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (!await outFile.exists() || await outFile.length() == 0) {
        throw Exception('Downloaded stream was empty.');
      }

      return _DownloadedMedia(
        filePath: outPath,
        title: video?.title ?? 'YouTube_Audio_$videoIdStr',
        author: video?.author ?? 'YouTube',
        duration: video?.duration,
      );
    } finally {
      if (identical(_activeYt, yt)) {
        _activeYt = null;
      }
      try {
        yt.close();
      } catch (_) {}
    }
  }

  static void _reportDownloadProgress(
    int downloaded,
    int totalBytes,
    YoutubeConvertProgress? onProgress,
  ) {
    final mbDone = (downloaded / (1024 * 1024)).toStringAsFixed(1);
    if (totalBytes > 0) {
      final ratio = (downloaded / totalBytes).clamp(0.0, 1.0);
      final progress = 0.18 + ratio * 0.46;
      final mbTotal = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      onProgress?.call(progress, 'Downloading ($mbDone / $mbTotal MB)...');
    } else {
      onProgress?.call(0.40, 'Downloading ($mbDone MB)...');
    }
  }

  static Future<void> _transcodeToMp3({
    required String inputPath,
    required String outputPath,
    required int durationMs,
    YoutubeConvertProgress? onProgress,
  }) async {
    final codecs = [
      '-vn -map 0:a:0 -c:a libmp3lame -q:a 4 -threads 0',
      '-vn -c:a libmp3lame -q:a 4 -threads 0',
      '-vn -c:a libshine -b:a 192k -threads 0',
      '-vn -c:a mp3 -b:a 192k -threads 0',
    ];

    String lastLogs = '';
    for (final codecFlags in codecs) {
      if (_isCancelled) throw Exception('Conversion cancelled.');
      final cmd = '-y -i "$inputPath" $codecFlags "$outputPath"';
      final completer = Completer<int>();

      final session = await FFmpegKit.executeAsync(
        cmd,
        (completedSession) async {
          final rc = await completedSession.getReturnCode();
          if (ReturnCode.isSuccess(rc)) {
            if (!completer.isCompleted) completer.complete(0);
          } else if (ReturnCode.isCancel(rc)) {
            if (!completer.isCompleted) completer.complete(-2);
          } else {
            lastLogs = (await completedSession.getAllLogsAsString()) ?? '';
            if (!completer.isCompleted) completer.complete(-1);
          }
        },
        (Log log) {
          final msg = log.getMessage();
          final timeMatch =
              RegExp(r'time=(\d+):(\d+):(\d+\.\d+)').firstMatch(msg);
          if (timeMatch != null && durationMs > 0) {
            final h = int.tryParse(timeMatch.group(1) ?? '0') ?? 0;
            final m = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
            final s = double.tryParse(timeMatch.group(3) ?? '0.0') ?? 0.0;
            final curMs = (h * 3600000) + (m * 60000) + (s * 1000).toInt();
            if (curMs > 0) {
              final ratio = (curMs / durationMs).clamp(0.0, 1.0);
              final p = 0.66 + ratio * 0.32;
              onProgress?.call(
                p,
                'Converting to MP3 (${(ratio * 100).toInt()}%)...',
              );
            }
          }
        },
        (Statistics stats) {
          final curMs = stats.getTime();
          if (curMs > 0 && durationMs > 0) {
            final ratio = (curMs / durationMs).clamp(0.0, 1.0);
            final p = 0.66 + ratio * 0.32;
            onProgress?.call(
              p,
              'Converting to MP3 (${(ratio * 100).toInt()}%)...',
            );
          }
        },
      );

      _activeFfmpegSessionId = session.getSessionId();
      final code = await completer.future;
      _activeFfmpegSessionId = null;

      if (code == 0) {
        return;
      } else if (code == -2) {
        throw Exception('Conversion cancelled.');
      }
    }

    final tail = lastLogs.trim().split('\n');
    final snippet = tail.length > 5
        ? tail.sublist(tail.length - 5).join('\n')
        : lastLogs;
    throw Exception('FFmpeg MP3 conversion failed:\n$snippet');
  }
}
