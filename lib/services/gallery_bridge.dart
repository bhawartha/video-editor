import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AudioFolderInfo {
  final String uri;
  final String displayName;

  const AudioFolderInfo({required this.uri, required this.displayName});
}

class PickedAudioResult {
  final String filePath;
  final String fileName;

  const PickedAudioResult({required this.filePath, required this.fileName});
}

class SavedAudioResult {
  final String savedName;
  final String folderName;
  final String docUri;
  final String localPath;

  const SavedAudioResult({
    required this.savedName,
    required this.folderName,
    required this.docUri,
    required this.localPath,
  });
}

class GalleryBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.vidio.editor/gallery',
  );

  /// Saves a rendered video into Android MediaStore so it appears immediately in the device Gallery
  static Future<String> saveVideoToGallery(String filePath) async {
    if (!Platform.isAndroid) return filePath;

    try {
      final String? galleryPath = await _channel.invokeMethod<String>(
        'saveVideoToGallery',
        {'filePath': filePath},
      );
      return galleryPath ?? filePath;
    } catch (e) {
      if (kDebugMode) debugPrint('GalleryBridge saveVideoToGallery error: $e');
      // Fallback: request media scan
      await scanFile(filePath);
      return filePath;
    }
  }

  /// Triggers Android MediaScannerConnection to index a file
  static Future<void> scanFile(String filePath) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('scanFile', {'filePath': filePath});
    } catch (e) {
      if (kDebugMode) debugPrint('GalleryBridge scanFile error: $e');
    }
  }

  /// Opens the video in the default system player/gallery app
  static Future<void> openVideo(String filePath) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('openVideo', {'filePath': filePath});
    } catch (e) {
      if (kDebugMode) debugPrint('GalleryBridge openVideo error: $e');
    }
  }

  /// Opens native Android folder picker (SAF) to select an audio folder.
  /// If [saveAsPermanent] is true, persists URI permission across app restarts.
  static Future<AudioFolderInfo?> selectAudioFolder({
    bool saveAsPermanent = true,
  }) async {
    if (!Platform.isAndroid) return null;
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'selectAudioFolder',
      {'saveAsPermanent': saveAsPermanent},
    );
    if (res == null || res['uri'] == null) return null;
    return AudioFolderInfo(
      uri: res['uri'] as String,
      displayName: (res['displayName'] as String?) ?? 'Selected Folder',
    );
  }

  /// Returns the currently persisted permanent audio folder, if permission is still valid.
  static Future<AudioFolderInfo?> getPermanentAudioFolder() async {
    if (!Platform.isAndroid) return null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getPermanentAudioFolder',
      );
      if (res == null || res['uri'] == null) return null;
      return AudioFolderInfo(
        uri: res['uri'] as String,
        displayName: (res['displayName'] as String?) ?? 'Selected Folder',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearPermanentAudioFolder() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('clearPermanentAudioFolder');
  }

  /// Writes an MP3 file directly into the target (or permanent) SAF folder with [fileName].
  static Future<SavedAudioResult> saveAudioToFolder({
    required String filePath,
    required String fileName,
    String? folderUri,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('SAF folder save is only supported on Android.');
    }
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'saveAudioToFolder',
      {
        'filePath': filePath,
        'fileName': fileName,
        'folderUri': ?folderUri,
      },
    );
    if (res == null) {
      throw Exception('Failed to save audio file to folder.');
    }
    return SavedAudioResult(
      savedName: (res['savedName'] as String?) ?? fileName,
      folderName: (res['folderName'] as String?) ?? 'Selected Folder',
      docUri: (res['docUri'] as String?) ?? '',
      localPath: (res['localPath'] as String?) ?? '',
    );
  }

  /// Opens the Android Device File Manager directly inside the permanent selected folder
  /// so the user can pick an audio file for the timeline.
  static Future<PickedAudioResult?> pickAudioFromPermanentFolder({
    String? folderUri,
  }) async {
    if (!Platform.isAndroid) return null;
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'pickAudioFromPermanentFolder',
      {'folderUri': ?folderUri},
    );
    if (res == null || res['filePath'] == null) return null;
    return PickedAudioResult(
      filePath: res['filePath'] as String,
      fileName: (res['fileName'] as String?) ?? 'audio.mp3',
    );
  }
}
