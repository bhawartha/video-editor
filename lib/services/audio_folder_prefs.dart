import 'package:get_storage/get_storage.dart';
import 'gallery_bridge.dart';

class AudioFolderPrefs {
  static const String _keyAutoSave = 'yt_auto_save_permanent_folder';
  static final GetStorage _box = GetStorage();

  static bool get autoSaveEnabled => _box.read<bool>(_keyAutoSave) ?? true;

  static Future<void> setAutoSaveEnabled(bool value) async {
    await _box.write(_keyAutoSave, value);
  }

  static Future<AudioFolderInfo?> getPermanentFolder() async {
    return GalleryBridge.getPermanentAudioFolder();
  }

  static Future<AudioFolderInfo?> selectPermanentFolder() async {
    return GalleryBridge.selectAudioFolder(saveAsPermanent: true);
  }

  static Future<void> clearPermanentFolder() async {
    await GalleryBridge.clearPermanentAudioFolder();
  }
}
