import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../engines/audio/youtube_audio_engine.dart';
import '../../services/audio_folder_prefs.dart';
import '../../services/gallery_bridge.dart';

typedef UseConvertedAudioCallback =
    void Function(String mp3Path, String displayName);

/// Persistent state controller for the YouTube-to-MP3 converter so links,
/// progress, converted MP3 preview, and saved folder status survive tab changes.
class YoutubeMp3Controller extends GetxController {
  final TextEditingController urlController = TextEditingController();
  final TextEditingController renameController = TextEditingController();
  final AudioPlayer previewPlayer = AudioPlayer();

  final RxString urlText = ''.obs;
  final RxBool isConverting = false.obs;
  final RxDouble progress = 0.0.obs;
  final RxString statusText = ''.obs;
  final RxBool isSaving = false.obs;
  final RxBool isPreviewPlaying = false.obs;

  final Rxn<YoutubeAudioResult> result = Rxn<YoutubeAudioResult>();
  final Rxn<SavedAudioResult> lastSaved = Rxn<SavedAudioResult>();
  final Rxn<AudioFolderInfo> permanentFolder = Rxn<AudioFolderInfo>();
  final RxBool autoSaveEnabled = AudioFolderPrefs.autoSaveEnabled.obs;

  @override
  void onInit() {
    super.onInit();
    refreshFolderPrefs();
    urlController.addListener(_onUrlChanged);
    previewPlayer.onPlayerComplete.listen((_) {
      isPreviewPlaying.value = false;
    });
  }

  void _onUrlChanged() {
    urlText.value = urlController.text;
  }

  @override
  void onClose() {
    urlController.removeListener(_onUrlChanged);
    urlController.dispose();
    renameController.dispose();
    previewPlayer.dispose();
    super.onClose();
  }

  Future<void> refreshFolderPrefs() async {
    autoSaveEnabled.value = AudioFolderPrefs.autoSaveEnabled;
    final folder = await AudioFolderPrefs.getPermanentFolder();
    permanentFolder.value = folder;
  }

  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      urlController.text = text;
    }
  }

  Future<void> pickPermanentFolder() async {
    try {
      final info = await AudioFolderPrefs.selectPermanentFolder();
      if (info != null) {
        permanentFolder.value = info;
        Get.snackbar(
          'Permanent Folder Saved',
          info.displayName,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      Get.snackbar('Folder Error', e.toString());
    }
  }

  Future<void> setAutoSaveEnabled(bool val) async {
    autoSaveEnabled.value = val;
    await AudioFolderPrefs.setAutoSaveEnabled(val);
  }

  Future<void> startConversion() async {
    if (isConverting.value) return;
    final url = urlController.text.trim();
    if (url.isEmpty) {
      Get.snackbar('Missing Link', 'Paste a YouTube video link first.');
      return;
    }

    await stopPreview();
    isConverting.value = true;
    progress.value = 0.02;
    statusText.value = 'Starting fast YouTube extractor...';
    result.value = null;
    lastSaved.value = null;

    try {
      final converted = await YoutubeAudioEngine.convertYoutubeLinkToMp3(
        url: url,
        onProgress: (p, msg) {
          progress.value = p;
          statusText.value = msg;
        },
      );

      renameController.text = converted.suggestedFileName;
      result.value = converted;
      isConverting.value = false;
      progress.value = 1.0;
      statusText.value = 'MP3 ready!';

      // Auto-save into permanent folder if enabled & folder is set
      if (autoSaveEnabled.value && permanentFolder.value != null) {
        await saveToFolder(folderUri: permanentFolder.value!.uri);
      }
    } catch (e) {
      isConverting.value = false;
      progress.value = 0.0;
      statusText.value = '';
      Get.snackbar(
        'Conversion Failed',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> saveToFolder({
    String? folderUri,
    bool pickCustom = false,
  }) async {
    final res = result.value;
    if (res == null) return;

    String? targetUri = folderUri;
    if (pickCustom || targetUri == null) {
      final picked = await GalleryBridge.selectAudioFolder(
        saveAsPermanent: targetUri == null,
      );
      if (picked == null) return;
      targetUri = picked.uri;
      if (permanentFolder.value == null) {
        permanentFolder.value = picked;
      }
    }

    final customName = renameController.text.trim().isEmpty
        ? res.suggestedFileName
        : renameController.text.trim();

    isSaving.value = true;
    try {
      final saved = await GalleryBridge.saveAudioToFolder(
        filePath: res.localMp3Path,
        fileName: customName,
        folderUri: targetUri,
      );
      lastSaved.value = saved;
      Get.snackbar(
        'MP3 Saved',
        '${saved.savedName}\nSaved to ${saved.folderName}',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 3),
      );
    } catch (e) {
      Get.snackbar(
        'Save Failed',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isSaving.value = false;
    }
  }

  Future<void> togglePreview() async {
    final res = result.value;
    if (res == null) return;
    if (isPreviewPlaying.value) {
      await stopPreview();
    } else {
      await previewPlayer.play(DeviceFileSource(res.localMp3Path));
      isPreviewPlaying.value = true;
    }
  }

  Future<void> stopPreview() async {
    try {
      await previewPlayer.stop();
    } catch (_) {}
    isPreviewPlaying.value = false;
  }
}

class YoutubeMp3Sheet extends StatefulWidget {
  final UseConvertedAudioCallback? onUseInVideo;
  final bool isEmbedded;

  const YoutubeMp3Sheet({
    super.key,
    this.onUseInVideo,
    this.isEmbedded = false,
  });

  static Future<void> show(
    BuildContext context, {
    UseConvertedAudioCallback? onUseInVideo,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => YoutubeMp3Sheet(onUseInVideo: onUseInVideo),
    );
  }

  @override
  State<YoutubeMp3Sheet> createState() => _YoutubeMp3SheetState();
}

class _YoutubeMp3SheetState extends State<YoutubeMp3Sheet> {
  late final YoutubeMp3Controller _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = Get.isRegistered<YoutubeMp3Controller>()
        ? Get.find<YoutubeMp3Controller>()
        : Get.put(YoutubeMp3Controller(), permanent: true);
    _ctrl.refreshFolderPrefs();
  }

  String _formatDuration(Duration? d) {
    if (d == null) return '';
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final scrollContent = SingleChildScrollView(
      padding: widget.isEmbedded
          ? EdgeInsets.fromLTRB(16, 14, 16, 24 + bottomInset)
          : EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
      child: Obx(() {
        final isConverting = _ctrl.isConverting.value;
        final isSaving = _ctrl.isSaving.value;
        final permanentFolder = _ctrl.permanentFolder.value;
        final autoSaveEnabled = _ctrl.autoSaveEnabled.value;
        final result = _ctrl.result.value;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!widget.isEmbedded)
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            _buildHeader(context),
            const SizedBox(height: 14),
            _buildPermanentFolderCard(
              permanentFolder: permanentFolder,
              autoSaveEnabled: autoSaveEnabled,
              busy: isConverting || isSaving,
            ),
            const SizedBox(height: 12),
            _buildUrlInput(isConverting: isConverting),
            const SizedBox(height: 12),
            _buildConvertSection(isConverting: isConverting),
            if (result != null) ...[
              const SizedBox(height: 16),
              _buildResultCard(
                context,
                res: result,
                permanentFolder: permanentFolder,
                isSaving: isSaving,
              ),
            ],
          ],
        );
      }),
    );

    if (widget.isEmbedded) {
      return Container(color: AppColors.surfaceElevated, child: scrollContent);
    }
    return scrollContent;
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.accentRed.withAlpha(35),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.music_video,
            color: AppColors.accentRed,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'YouTube Video to MP3',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Paste YouTube link, convert to MP3, rename & save or use in video',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        if (!widget.isEmbedded)
          IconButton(
            onPressed: () {
              _ctrl.stopPreview();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
          ),
      ],
    );
  }

  Widget _buildPermanentFolderCard({
    required AudioFolderInfo? permanentFolder,
    required bool autoSaveEnabled,
    required bool busy,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.folder_special,
                size: 18,
                color: AppColors.accentYellow,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Permanent Audio Folder',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      permanentFolder?.displayName ??
                          'Not set yet (tap Set Folder)',
                      style: TextStyle(
                        fontSize: 11,
                        color: permanentFolder != null
                            ? AppColors.accentGreen
                            : AppColors.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: busy ? null : _ctrl.pickPermanentFolder,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  permanentFolder == null ? 'Set Folder' : 'Change',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Auto-save MP3 to permanent folder after convert',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Switch(
                value: autoSaveEnabled,
                activeThumbColor: AppColors.accentGreen,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: _ctrl.setAutoSaveEnabled,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUrlInput({required bool isConverting}) {
    final hasUrl = _ctrl.urlText.value.isNotEmpty;
    return TextField(
      controller: _ctrl.urlController,
      enabled: !isConverting,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        hintText: 'https://youtube.com/watch?v=... or youtu.be/...',
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withAlpha(25)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withAlpha(25)),
        ),
        prefixIcon: const Icon(Icons.link, color: AppColors.primaryLight),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasUrl && !isConverting)
              IconButton(
                icon: const Icon(
                  Icons.clear,
                  size: 18,
                  color: AppColors.textMuted,
                ),
                onPressed: _ctrl.urlController.clear,
              ),
            TextButton(
              onPressed: isConverting ? null : _ctrl.pasteFromClipboard,
              child: const Text(
                'Paste',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConvertSection({required bool isConverting}) {
    if (!isConverting) {
      return SizedBox(
        width: double.infinity,
        height: 46,
        child: ElevatedButton.icon(
          onPressed: _ctrl.startConversion,
          icon: const Icon(Icons.audiotrack, size: 18),
          label: const Text(
            'Convert YouTube Link to MP3',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }

    final progress = _ctrl.progress.value;
    final statusText = _ctrl.statusText.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withAlpha(90)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  statusText,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).toInt()}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.white.withAlpha(20),
            color: AppColors.primary,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: YoutubeAudioEngine.cancel,
            icon: const Icon(
              Icons.cancel_outlined,
              size: 16,
              color: AppColors.accentRed,
            ),
            label: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.accentRed),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(
    BuildContext context, {
    required YoutubeAudioResult res,
    required AudioFolderInfo? permanentFolder,
    required bool isSaving,
  }) {
    final isPreviewPlaying = _ctrl.isPreviewPlaying.value;
    final lastSaved = _ctrl.lastSaved.value;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentGreen.withAlpha(90)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Preview Player & Title Row
          Row(
            children: [
              GestureDetector(
                onTap: _ctrl.togglePreview,
                child: Icon(
                  isPreviewPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_filled,
                  color: AppColors.accentGreen,
                  size: 36,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      res.title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${res.author} ${_formatDuration(res.duration)}'.trim(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Rename Audio Input
          const Text(
            'Rename Audio File',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _ctrl.renameController,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Audio file name',
              suffixText: '.mp3',
              suffixStyle: const TextStyle(
                color: AppColors.accentYellow,
                fontWeight: FontWeight.bold,
              ),
              filled: true,
              fillColor: AppColors.surfaceElevated,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withAlpha(25)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
          ),

          if (lastSaved != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.accentGreen.withAlpha(25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 16,
                    color: AppColors.accentGreen,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Saved: ${lastSaved.savedName} (${lastSaved.folderName})',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.accentGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Action Buttons: Download to Folder & Pick Custom Folder
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () => _ctrl.saveToFolder(
                          folderUri: permanentFolder?.uri,
                        ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.download, size: 17),
                  label: Text(
                    permanentFolder != null
                        ? (lastSaved != null ? 'Save Renamed MP3' : 'Download MP3')
                        : 'Save to Folder',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentYellow,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              if (permanentFolder != null) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () => _ctrl.saveToFolder(pickCustom: true),
                  icon: const Icon(Icons.drive_file_move, size: 16),
                  label: const Text(
                    'Other Folder',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (widget.onUseInVideo != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () {
                  _ctrl.stopPreview();
                  final rawName = _ctrl.renameController.text.trim();
                  final base = rawName.isEmpty ? res.suggestedFileName : rawName;
                  final displayName = base.toLowerCase().endsWith('.mp3')
                      ? base
                      : '$base.mp3';
                  widget.onUseInVideo!(res.localMp3Path, displayName);
                  if (!widget.isEmbedded) {
                    Navigator.of(context).pop();
                  }
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text(
                  'Use in Video Now',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentGreen,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
