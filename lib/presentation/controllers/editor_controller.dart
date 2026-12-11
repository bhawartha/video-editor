import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:whisper_flutter_new/whisper_flutter_new.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/project_model.dart';
import '../../domain/models/video_clip.dart';
import '../../domain/models/caption_sentence.dart';
import '../../domain/models/caption_word.dart';
import '../../domain/models/caption_style.dart';
import '../../domain/models/watermark_region.dart';
import '../../domain/models/editor_effects.dart';
import '../../data/repositories/project_repository.dart';
import '../../engines/transcription/transcription_engine.dart';
import '../../engines/alignment/word_alignment_engine.dart';
import '../../engines/export/video_export_engine.dart';
import '../../engines/video/video_import_engine.dart';
import '../../engines/video/thumbnail_strip_engine.dart';
import '../../engines/watermark/watermark_removal_engine.dart';
import '../../services/audio_folder_prefs.dart';
import '../../services/gallery_bridge.dart';
import 'home_controller.dart';

class EditorController extends GetxController {
  final ProjectModel initialProject;
  final ProjectRepository _projectRepository = ProjectRepository();

  late Rx<ProjectModel> project;
  late Rx<CaptionStyle> captionStyle;
  VideoPlayerController? videoPlayerController;

  final RxBool isVideoInitialized = false.obs;
  final RxBool isPlaying = false.obs;
  final RxInt currentPositionMs = 0.obs;
  final RxInt totalDurationMs = 0.obs;
  final RxInt activeTabIndex = 0.obs;
  final RxBool isSaving = false.obs;
  final RxBool isEditingCaptionStyle = false.obs;

  // AI Transcription state
  final RxBool isTranscribing = false.obs;
  final RxDouble transcriptionProgress = 0.0.obs;
  final RxString transcriptionStatus = ''.obs;

  // Watermark Removal state
  final RxList<WatermarkRegion> watermarkRegions = <WatermarkRegion>[].obs;
  final Rx<String?> selectedWatermarkId = Rx<String?>(null);
  final RxBool isWatermarkBrushMode = false.obs;
  final RxBool isBrushPanZoomMode = false.obs;
  final RxDouble watermarkZoomScale = 1.0.obs;
  final TransformationController watermarkZoomController =
      TransformationController();
  final RxDouble watermarkBrushRadius = 0.035.obs;
  final RxList<WatermarkBrushStroke> watermarkBrushStrokes =
      <WatermarkBrushStroke>[].obs;
  final Rx<WatermarkRemovalMode> brushRemovalMode =
      WatermarkRemovalMode.delogo.obs;
  final RxDouble brushStrength = 14.0.obs;
  final RxInt brushPatchColorValue = 0xFF000000.obs;
  final RxBool isProcessingWatermark = false.obs;
  final RxDouble watermarkProgress = 0.0.obs;
  final RxString watermarkStatus = ''.obs;
  final RxBool isUsingCleanedPreview = false.obs;

  // Timeline, Transitions, Enhance & Audio state
  final RxInt selectedClipIndex = 0.obs;
  final RxList<String> timelineThumbnails = <String>[].obs;
  final RxList<VideoEffectItem> videoEffects = <VideoEffectItem>[].obs;
  final Rx<String?> selectedEffectId = Rx<String?>(null);
  late Rx<TransitionSettings> transitionSettings;
  late Rx<VideoEnhanceSettings> enhanceSettings;
  late Rx<AudioTrackSettings> audioSettings;
  final RxDouble originalAudioVolume = 1.0.obs;
  final RxBool isOriginalAudioMuted = false.obs;
  final RxBool isBgMusicPlaying = false.obs;
  final Rx<String?> permanentAudioFolderName = Rx<String?>(null);
  AudioPlayer? _bgAudioPlayer;

  // Video Export state (Module J)
  final RxBool isExporting = false.obs;
  final RxDouble exportProgress = 0.0.obs;
  final RxString exportStatus = ''.obs;
  final Rx<String?> exportedVideoPath = Rx<String?>(null);
  final Rx<ExportResolution> selectedResolution = ExportResolution.p1080.obs;
  final Rx<ExportQuality> selectedQuality = ExportQuality.high.obs;
  final RxInt selectedFps = 30.obs;

  EditorController({required this.initialProject});

  @override
  void onInit() {
    super.onInit();
    project = initialProject.obs;
    captionStyle = initialProject.captionStyle.obs;
    watermarkRegions.assignAll(initialProject.watermarkRegions);
    if (watermarkRegions.isNotEmpty) {
      selectedWatermarkId.value = watermarkRegions.first.id;
    }
    watermarkBrushStrokes.assignAll(initialProject.watermarkBrushStrokes);
    brushRemovalMode.value = initialProject.brushRemovalMode;
    brushStrength.value = initialProject.brushStrength;
    brushPatchColorValue.value = initialProject.brushPatchColorValue;
    transitionSettings = initialProject.transitions.obs;
    enhanceSettings = initialProject.enhance.obs;
    audioSettings = initialProject.audio.obs;
    videoEffects.assignAll(initialProject.videoEffects);
    originalAudioVolume.value = initialProject.originalAudioVolume;
    isOriginalAudioMuted.value = initialProject.isOriginalAudioMuted;
    watermarkZoomController.addListener(_onWatermarkZoomChanged);
    ever<bool>(isWatermarkBrushMode, (enabled) {
      if (!enabled) resetWatermarkZoom();
    });
    ever<int>(activeTabIndex, (tabIdx) {
      if (tabIdx != 2) resetWatermarkZoom();
    });
    refreshPermanentAudioFolder();
    _initializeVideoPlayer();
  }

  Future<void> refreshPermanentAudioFolder() async {
    final info = await AudioFolderPrefs.getPermanentFolder();
    permanentAudioFolderName.value = info?.displayName;
  }

  void _onWatermarkZoomChanged() {
    watermarkZoomScale.value = watermarkZoomController.value
        .getMaxScaleOnAxis();
  }

  void resetWatermarkZoom() {
    watermarkZoomController.value = Matrix4.identity();
    watermarkZoomScale.value = 1.0;
    isBrushPanZoomMode.value = false;
  }

  @override
  void onClose() {
    _stopPositionSyncTimer();
    _bgAudioPlayer?.dispose();
    watermarkZoomController.removeListener(_onWatermarkZoomChanged);
    watermarkZoomController.dispose();
    videoPlayerController?.removeListener(_videoListener);
    videoPlayerController?.dispose();
    super.onClose();
  }

  VideoClip? get primaryClip =>
      project.value.clips.isNotEmpty ? project.value.clips.first : null;

  Future<void> _initializeVideoPlayer({int? restorePositionMs}) async {
    final clip = primaryClip;
    if (clip == null) return;

    String targetPath = clip.filePath;
    bool usingCleaned = false;
    final cleanedPath = project.value.cleanedVideoPath;
    if (cleanedPath != null && await File(cleanedPath).exists()) {
      targetPath = cleanedPath;
      usingCleaned = true;
    }

    final file = File(targetPath);
    if (!await file.exists()) {
      Get.snackbar(
        'Video Not Found',
        'Video file at $targetPath does not exist.',
      );
      return;
    }

    try {
      isVideoInitialized.value = false;
      videoPlayerController?.removeListener(_videoListener);
      await videoPlayerController?.dispose();

      videoPlayerController = VideoPlayerController.file(file);
      await videoPlayerController!.initialize();

      if (restorePositionMs != null && restorePositionMs > 0) {
        await videoPlayerController!.seekTo(
          Duration(milliseconds: restorePositionMs),
        );
      }

      isUsingCleanedPreview.value = usingCleaned;
      totalDurationMs.value = clip.effectiveDurationMs;
      videoPlayerController!.addListener(_videoListener);
      isVideoInitialized.value = true;
      _loadTimelineThumbnails(clip);
    } catch (e) {
      Get.snackbar('Playback Error', 'Failed to initialize player: $e');
    }
  }

  bool _isStartingBgAudio = false;
  Timer? _positionSyncTimer;

  void _startPositionSyncTimer() {
    if (_positionSyncTimer != null) return;
    _positionSyncTimer = Timer.periodic(const Duration(milliseconds: 40), (_) async {
      final vpc = videoPlayerController;
      if (vpc == null || !vpc.value.isInitialized || !vpc.value.isPlaying) {
        return;
      }
      final pos = await vpc.position;
      if (pos == null) return;
      final ms = pos.inMilliseconds;
      currentPositionMs.value = ms;
      if (ms >= totalDurationMs.value && totalDurationMs.value > 0) {
        await vpc.pause();
        isPlaying.value = false;
        _stopPositionSyncTimer();
        _pauseBgAudio();
      }
    });
  }

  void _stopPositionSyncTimer() {
    _positionSyncTimer?.cancel();
    _positionSyncTimer = null;
  }

  void _videoListener() {
    if (videoPlayerController == null ||
        !videoPlayerController!.value.isInitialized) {
      return;
    }

    final pos = videoPlayerController!.value.position.inMilliseconds;
    final playing = videoPlayerController!.value.isPlaying;
    currentPositionMs.value = pos;
    isPlaying.value = playing;

    if (playing) {
      _startPositionSyncTimer();
    } else {
      _stopPositionSyncTimer();
    }

    if (pos >= totalDurationMs.value && totalDurationMs.value > 0) {
      videoPlayerController!.pause();
      isPlaying.value = false;
      _stopPositionSyncTimer();
      _pauseBgAudio();
      return;
    }

    _syncBgAudioAtPosition(pos, playing);
  }

  void togglePlayPause() {
    if (videoPlayerController == null ||
        !videoPlayerController!.value.isInitialized) {
      return;
    }

    if (videoPlayerController!.value.isPlaying) {
      videoPlayerController!.pause();
      _pauseBgAudio();
    } else {
      if (currentPositionMs.value >= totalDurationMs.value) {
        seekTo(0);
      }
      videoPlayerController!.play();
      _syncBgAudioAtPosition(currentPositionMs.value, true);
    }
  }

  void seekTo(int positionMs) {
    if (videoPlayerController == null ||
        !videoPlayerController!.value.isInitialized) {
      return;
    }
    videoPlayerController!.seekTo(Duration(milliseconds: positionMs));
    currentPositionMs.value = positionMs;
    if (isPlaying.value) {
      _syncBgAudioAtPosition(positionMs, true, forceSeek: true);
    }
  }

  Future<void> _ensureBgAudioConfigured() async {
    if (_bgAudioPlayer != null) return;
    _bgAudioPlayer = AudioPlayer();
    try {
      await _bgAudioPlayer!.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      await _bgAudioPlayer!.setReleaseMode(ReleaseMode.loop);
    } catch (_) {}
  }

  Future<void> _syncBgAudioAtPosition(
    int videoPosMs,
    bool playing, {
    bool forceSeek = false,
  }) async {
    final audio = audioSettings.value;
    final path = audio.bgMusicPath;
    if (path == null || path.isEmpty || !playing) {
      if (!playing && isBgMusicPlaying.value) {
        await _pauseBgAudio();
      }
      return;
    }

    final startMs = audio.bgMusicStartMs;
    final endMs =
        audio.bgMusicEndMs ??
        (totalDurationMs.value > 0 ? totalDurationMs.value : 9999999);
    final inRange = videoPosMs >= startMs && videoPosMs <= endMs;

    if (!inRange) {
      if (isBgMusicPlaying.value) {
        await _pauseBgAudio();
      }
      return;
    }

    if (_isStartingBgAudio) return;
    final offsetMs = (videoPosMs - startMs).clamp(0, 36000000);

    if (!isBgMusicPlaying.value) {
      _isStartingBgAudio = true;
      try {
        if (!await File(path).exists()) return;
        await _ensureBgAudioConfigured();
        await _bgAudioPlayer!.setVolume(audio.bgMusicVolume.clamp(0.0, 1.0));
        await _bgAudioPlayer!.play(
          DeviceFileSource(path),
          position: Duration(milliseconds: offsetMs),
        );
        isBgMusicPlaying.value = true;
      } catch (_) {
      } finally {
        _isStartingBgAudio = false;
      }
    } else if (forceSeek && _bgAudioPlayer != null) {
      await _bgAudioPlayer!.seek(Duration(milliseconds: offsetMs));
    }
  }

  Future<void> _pauseBgAudio() async {
    if (_bgAudioPlayer != null && isBgMusicPlaying.value) {
      await _bgAudioPlayer!.pause();
    }
    isBgMusicPlaying.value = false;
  }

  void openCaptionStyle() {
    isEditingCaptionStyle.value = true;
  }

  void closeCaptionStyle() {
    isEditingCaptionStyle.value = false;
  }

  void setAspectRatio(ProjectAspectRatio newRatio) {
    project.update((p) {
      if (p != null) {
        p.aspectRatio = newRatio;
      }
    });
    saveProject();
  }

  Future<void> renameProject(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    project.update((p) {
      if (p != null) {
        p.name = trimmed;
      }
    });
    await saveProject(showFeedback: false);
    if (Get.isRegistered<HomeController>()) {
      await Get.find<HomeController>().loadProjects();
    }
  }

  Future<void> saveProject({bool showFeedback = false}) async {
    isSaving.value = true;
    try {
      await _projectRepository.saveProject(project.value);
      if (showFeedback) {
        Get.snackbar(
          'Project Saved',
          '${project.value.name} saved successfully.',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
        );
      }
    } finally {
      isSaving.value = false;
    }
  }

  // ==========================================
  // MODULE B: AI CAPTION GENERATION
  // ==========================================

  Future<void> generateCaptions({
    WhisperModel model = WhisperModel.base,
    String language = 'auto',
    bool splitOnWord = true,
    int? linesMode,
  }) async {
    final clip = primaryClip;
    if (clip == null) {
      Get.snackbar('No Video', 'Please import a video first.');
      return;
    }

    final effectiveLinesMode = linesMode ?? captionStyle.value.linesMode;

    isTranscribing.value = true;
    transcriptionProgress.value = 0.05;
    transcriptionStatus.value = 'Preparing audio...';

    try {
      final sentences = await TranscriptionEngine.transcribeVideo(
        videoPath: clip.filePath,
        model: model,
        language: language,
        splitOnWord: splitOnWord,
        linesMode: effectiveLinesMode,
        onProgress: (progress, status) {
          transcriptionProgress.value = progress;
          transcriptionStatus.value = status;
        },
      );

      project.update((p) {
        if (p != null) {
          p.captions = sentences;
        }
      });

      await saveProject();
      if (sentences.isEmpty) {
        Get.snackbar(
          'No Captions Detected',
          'Whisper did not detect spoken words in this audio. Try selecting a specific language or switching to the Base/Tiny model.',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 6),
        );
      } else {
        Get.snackbar(
          'Captions Generated',
          'Successfully generated ${sentences.length} caption lines with word-level timings.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } catch (e) {
      Get.snackbar(
        'Transcription Error',
        e.toString(),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 7),
      );
    } finally {
      isTranscribing.value = false;
      transcriptionProgress.value = 0.0;
      transcriptionStatus.value = '';
    }
  }

  // ==========================================
  // MODULE D: CAPTION STYLES & POSITIONING
  // ==========================================

  void updateCaptionPosition(
    double posX,
    double posY, {
    bool saveImmediately = true,
  }) {
    captionStyle.update((s) {
      if (s != null) {
        s.positionX = posX.clamp(0.05, 0.95);
        s.positionY = posY.clamp(0.05, 0.95);
      }
    });
    project.update((p) {
      if (p != null) {
        p.captionStyle = captionStyle.value;
      }
    });
    if (saveImmediately) {
      saveProject(showFeedback: false);
    }
  }

  void updateCaptionStyle(CaptionStyle newStyle) {
    captionStyle.value = newStyle;
    project.update((p) {
      if (p != null) {
        p.captionStyle = newStyle;
      }
    });
    saveProject();
  }

  /// Sets the subtitle lines mode (1 = 1-line punchy, 2 = 2-line standard, 3 = 3-line narrative)
  /// and immediately regroups the project captions without losing any word edits or timing data.
  void setLinesMode(int newLinesMode) {
    if (newLinesMode < 1 || newLinesMode > 3) return;

    captionStyle.update((s) {
      if (s != null) {
        s.linesMode = newLinesMode;
      }
    });

    if (project.value.captions.isNotEmpty) {
      final regrouped = WordAlignmentEngine.regroupSentencesByLines(
        project.value.captions,
        newLinesMode,
      );
      project.update((p) {
        if (p != null) {
          p.captions = regrouped;
          p.captionStyle = captionStyle.value;
        }
      });
      saveProject();
    }
  }

  void applyCaptionPreset(CaptionPreset preset) {
    CaptionStyle newStyle;
    switch (preset) {
      case CaptionPreset.hormozi:
        newStyle = CaptionStyle.hormozi();
        break;
      case CaptionPreset.editorialSerif:
        newStyle = CaptionStyle.editorialSerif();
        break;
      case CaptionPreset.tiktokBold:
        newStyle = CaptionStyle.tiktokBold();
        break;
      case CaptionPreset.minimalWhite:
        newStyle = CaptionStyle.minimalWhite();
        break;
      case CaptionPreset.karaokeYellow:
        newStyle = CaptionStyle.karaokeYellow();
        break;
      case CaptionPreset.cyberNeon:
        newStyle = CaptionStyle.cyberNeon();
        break;
      case CaptionPreset.boxedDark:
        newStyle = CaptionStyle.boxedDark();
        break;
    }
    // Retain user's custom position if already moved
    newStyle.positionX = captionStyle.value.positionX;
    newStyle.positionY = captionStyle.value.positionY;
    updateCaptionStyle(newStyle);
  }

  // ==========================================
  // MODULE C: WORD-LEVEL CAPTION EDITING
  // ==========================================

  /// Replay a single word
  void replayWord(CaptionWord word) {
    seekTo(word.startMs);
    videoPlayerController?.play();
    Future.delayed(Duration(milliseconds: word.durationMs), () {
      if (currentPositionMs.value >= word.endMs) {
        videoPlayerController?.pause();
      }
    });
  }

  /// Replay a full sentence
  void replaySentence(CaptionSentence sentence) {
    seekTo(sentence.startMs);
    videoPlayerController?.play();
  }

  /// Update the text of a specific word (preserves timing)
  void updateWordText(String sentenceId, String wordId, String newText) {
    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id == sentenceId) {
          for (final w in s.words) {
            if (w.id == wordId) {
              w.text = newText;
              w.isEdited = true;
              break;
            }
          }
          break;
        }
      }
    });
    saveProject();
  }

  /// Fine-tune millisecond timestamps of a word
  void updateWordTimings(
    String sentenceId,
    String wordId,
    int startMs,
    int endMs,
  ) {
    if (endMs <= startMs) return;

    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id == sentenceId) {
          for (final w in s.words) {
            if (w.id == wordId) {
              w.startMs = startMs;
              w.endMs = endMs;
              w.isEdited = true;
              break;
            }
          }
          // Keep words ordered chronologically
          s.words.sort((a, b) => a.startMs.compareTo(b.startMs));
          break;
        }
      }
    });
    saveProject();
  }

  /// Delete an individual word
  void deleteWord(String sentenceId, String wordId) {
    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id == sentenceId) {
          s.words.removeWhere((w) => w.id == wordId);
          break;
        }
      }
      // Remove sentence if now empty
      p.captions.removeWhere((s) => s.words.isEmpty);
    });
    saveProject();
  }

  /// Add a new word to a sentence
  void addWord(
    String sentenceId,
    int afterIndex,
    String text,
    int startMs,
    int endMs,
  ) {
    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id == sentenceId) {
          final newWord = CaptionWord(
            id: 'w_${DateTime.now().millisecondsSinceEpoch}',
            text: text,
            startMs: startMs,
            endMs: endMs,
            isEdited: true,
          );
          if (afterIndex < 0) {
            s.words.insert(0, newWord);
          } else if (afterIndex < s.words.length) {
            s.words.insert(afterIndex + 1, newWord);
          } else {
            s.words.add(newWord);
          }
          s.words.sort((a, b) => a.startMs.compareTo(b.startMs));
          break;
        }
      }
    });
    saveProject();
  }

  /// Split sentence into two at a specific word
  void splitSentenceAtWord(String sentenceId, String wordId) {
    project.update((p) {
      if (p == null) return;
      final sIndex = p.captions.indexWhere((s) => s.id == sentenceId);
      if (sIndex == -1) return;

      final s = p.captions[sIndex];
      final wIndex = s.words.indexWhere((w) => w.id == wordId);
      if (wIndex <= 0 || wIndex >= s.words.length) return;

      final firstHalfWords = s.words.sublist(0, wIndex);
      final secondHalfWords = s.words.sublist(wIndex);

      s.words = firstHalfWords;
      final newSentence = CaptionSentence(
        id: 'sent_${DateTime.now().millisecondsSinceEpoch}',
        words: secondHalfWords,
      );

      p.captions.insert(sIndex + 1, newSentence);
    });
    saveProject();
  }

  /// Merge sentence with the following sentence
  void mergeWithNextSentence(String sentenceId) {
    project.update((p) {
      if (p == null) return;
      final sIndex = p.captions.indexWhere((s) => s.id == sentenceId);
      if (sIndex == -1 || sIndex >= p.captions.length - 1) return;

      final current = p.captions[sIndex];
      final next = p.captions[sIndex + 1];

      current.words.addAll(next.words);
      current.words.sort((a, b) => a.startMs.compareTo(b.startMs));
      p.captions.removeAt(sIndex + 1);
    });
    saveProject();
  }

  /// Adjusts an entire sentence's start and stop timestamps manually,
  /// scaling all contained words proportionally inside [newStartMs, newEndMs].
  void updateSentenceTimings(
    String sentenceId,
    int newStartMs,
    int newEndMs,
  ) {
    final safeStart = newStartMs < 0 ? 0 : newStartMs;
    final safeEnd = newEndMs <= safeStart + 100 ? safeStart + 100 : newEndMs;

    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id != sentenceId || s.words.isEmpty) continue;

        if (s.words.length == 1) {
          s.words.first.startMs = safeStart;
          s.words.first.endMs = safeEnd;
          s.words.first.isEdited = true;
        } else {
          final oldStart = s.startMs;
          final oldEnd = s.endMs;
          final oldSpan = oldEnd - oldStart;
          final newSpan = safeEnd - safeStart;

          if (oldSpan <= 0) {
            final step = newSpan ~/ s.words.length;
            for (int i = 0; i < s.words.length; i++) {
              final w = s.words[i];
              w.startMs = safeStart + i * step;
              w.endMs = (i == s.words.length - 1) ? safeEnd : safeStart + (i + 1) * step;
              w.isEdited = true;
            }
          } else {
            for (int i = 0; i < s.words.length; i++) {
              final w = s.words[i];
              int mappedStart = i == 0
                  ? safeStart
                  : safeStart + (((w.startMs - oldStart) * newSpan) / oldSpan).round();
              int mappedEnd = i == s.words.length - 1
                  ? safeEnd
                  : safeStart + (((w.endMs - oldStart) * newSpan) / oldSpan).round();

              if (mappedStart < safeStart) mappedStart = safeStart;
              if (mappedEnd <= mappedStart + 40) {
                mappedEnd = (mappedStart + 40).clamp(safeStart, safeEnd);
              }
              w.startMs = mappedStart;
              w.endMs = mappedEnd;
              w.isEdited = true;
            }
          }
        }
        break;
      }
      p.captions.sort((a, b) => a.startMs.compareTo(b.startMs));
    });
    saveProject();
  }

  /// Shifts all words in a sentence by [deltaMs] while keeping relative word sync intact.
  void shiftSentenceTimings(String sentenceId, int deltaMs) {
    if (deltaMs == 0) return;
    project.update((p) {
      if (p == null) return;
      for (final s in p.captions) {
        if (s.id != sentenceId || s.words.isEmpty) continue;
        final minDelta = -s.startMs;
        final clampedDelta = deltaMs < minDelta ? minDelta : deltaMs;
        for (final w in s.words) {
          w.startMs += clampedDelta;
          w.endMs += clampedDelta;
          w.isEdited = true;
        }
        break;
      }
      p.captions.sort((a, b) => a.startMs.compareTo(b.startMs));
    });
    saveProject();
  }

  /// Delete entire sentence
  void deleteSentence(String sentenceId) {
    project.update((p) {
      p?.captions.removeWhere((s) => s.id == sentenceId);
    });
    saveProject();
  }

  /// Find currently active sentence at position, hiding during silent dialog gaps (> 320ms).
  CaptionSentence? getCurrentSentence(int positionMs) {
    final captions = project.value.captions;
    for (final s in captions) {
      if (positionMs >= s.startMs && positionMs <= s.endMs) {
        for (int i = 0; i < s.words.length - 1; i++) {
          final gapStart = s.words[i].endMs;
          final gapEnd = s.words[i + 1].startMs;
          if (gapEnd - gapStart > 320 &&
              positionMs > gapStart &&
              positionMs < gapEnd) {
            return null;
          }
        }
        return s;
      }
    }
    return null;
  }

  /// Find currently active word at position (for karaoke animation)
  CaptionWord? getCurrentWord(int positionMs) {
    final currentSentence = getCurrentSentence(positionMs);
    if (currentSentence == null) return null;

    for (final w in currentSentence.words) {
      if (positionMs >= w.startMs && positionMs <= w.endMs) {
        return w;
      }
    }
    return null;
  }

  // ==========================================
  // MODULE J: VIDEO EXPORT ENGINE
  // ==========================================

  Future<void> startExport() async {
    final clip = primaryClip;
    if (clip == null) {
      Get.snackbar('Cannot Export', 'No video clip loaded in project.');
      return;
    }

    // Ensure the project's captionStyle, watermarkRegions, brush strokes, and captions match the user's latest in-app edits
    project.update((p) {
      if (p != null) {
        p.captionStyle = captionStyle.value;
        p.watermarkRegions = watermarkRegions.toList();
        p.watermarkBrushStrokes = watermarkBrushStrokes.toList();
        p.brushRemovalMode = brushRemovalMode.value;
        p.brushStrength = brushStrength.value;
        p.brushPatchColorValue = brushPatchColorValue.value;
        p.videoEffects = videoEffects.toList();
      }
    });
    await saveProject(showFeedback: false);

    isExporting.value = true;
    exportProgress.value = 0.02;
    exportStatus.value = 'Preparing video render...';
    exportedVideoPath.value = null;

    try {
      final outPath = await VideoExportEngine.exportVideo(
        project: project.value,
        resolution: selectedResolution.value,
        quality: selectedQuality.value,
        fps: selectedFps.value,
        onProgress: (progress, status) {
          exportProgress.value = progress;
          exportStatus.value = status;
        },
      );

      exportedVideoPath.value = outPath;
      Get.snackbar(
        'Export Successful! 🎉',
        'Video saved to device Gallery (Movies/VidioEditor):\n$outPath',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 6),
        mainButton: TextButton(
          onPressed: () => GalleryBridge.openVideo(outPath),
          child: const Text(
            'OPEN',
            style: TextStyle(
              color: AppColors.accentGreen,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    } catch (e) {
      Get.snackbar(
        'Export Failed',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
    } finally {
      isExporting.value = false;
      exportProgress.value = 0.0;
      exportStatus.value = '';
    }
  }

  Future<void> cancelExport() async {
    await VideoExportEngine.cancelExport();
    isExporting.value = false;
    exportProgress.value = 0.0;
    exportStatus.value = '';
  }

  // ==========================================
  // MODULE K: WATERMARK REMOVAL SYSTEM
  // ==========================================

  WatermarkRegion? get selectedWatermark {
    final id = selectedWatermarkId.value;
    if (id == null) return null;
    for (final w in watermarkRegions) {
      if (w.id == id) return w;
    }
    return watermarkRegions.isNotEmpty ? watermarkRegions.first : null;
  }

  void selectWatermark(String id) {
    selectedWatermarkId.value = id;
  }

  Future<void> _invalidateCleanedPreviewIfNeeded() async {
    if (project.value.cleanedVideoPath != null) {
      final oldPath = project.value.cleanedVideoPath;
      project.update((p) {
        if (p != null) p.cleanedVideoPath = null;
      });
      if (oldPath != null) {
        try {
          final f = File(oldPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      final pos = currentPositionMs.value;
      await _initializeVideoPlayer(restorePositionMs: pos);
    }
  }

  void addWatermarkRegion({
    double x = 0.74,
    double y = 0.84,
    double width = 0.20,
    double height = 0.10,
  }) {
    final region = WatermarkRegion(
      id: 'wm_${DateTime.now().millisecondsSinceEpoch}',
      x: x,
      y: y,
      width: width,
      height: height,
      mode: WatermarkRemovalMode.delogo,
    );
    watermarkRegions.add(region);
    selectedWatermarkId.value = region.id;
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
  }

  void updateWatermarkRegion(
    WatermarkRegion updated, {
    bool saveImmediately = true,
  }) {
    final idx = watermarkRegions.indexWhere((w) => w.id == updated.id);
    if (idx == -1) return;
    watermarkRegions[idx] = updated;
    watermarkRegions.refresh();
    _syncWatermarksToProject();
    if (saveImmediately) {
      _invalidateCleanedPreviewIfNeeded();
      saveProject(showFeedback: false);
    }
  }

  void removeWatermarkRegion(String id) {
    watermarkRegions.removeWhere((w) => w.id == id);
    if (selectedWatermarkId.value == id) {
      selectedWatermarkId.value = watermarkRegions.isNotEmpty
          ? watermarkRegions.first.id
          : null;
    }
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
    saveProject(showFeedback: false);
  }

  void applyWatermarkCornerPreset(String id, String corner) {
    final idx = watermarkRegions.indexWhere((w) => w.id == id);
    if (idx == -1) return;
    final current = watermarkRegions[idx];
    double nx = current.x;
    double ny = current.y;
    const margin = 0.03;

    switch (corner) {
      case 'top_left':
        nx = margin;
        ny = margin;
        break;
      case 'top_right':
        nx = (1.0 - current.width - margin).clamp(0.0, 1.0 - current.width);
        ny = margin;
        break;
      case 'bottom_left':
        nx = margin;
        ny = (1.0 - current.height - margin).clamp(0.0, 1.0 - current.height);
        break;
      case 'bottom_right':
        nx = (1.0 - current.width - margin).clamp(0.0, 1.0 - current.width);
        ny = (1.0 - current.height - margin).clamp(0.0, 1.0 - current.height);
        break;
    }

    updateWatermarkRegion(current.copyWith(x: nx, y: ny));
  }

  void _syncWatermarksToProject() {
    project.update((p) {
      if (p != null) {
        p.watermarkRegions = watermarkRegions.toList();
        p.watermarkBrushStrokes = watermarkBrushStrokes.toList();
        p.brushRemovalMode = brushRemovalMode.value;
        p.brushStrength = brushStrength.value;
        p.brushPatchColorValue = brushPatchColorValue.value;
        p.videoEffects = videoEffects.toList();
      }
    });
  }

  void startBrushStroke(double nx, double ny) {
    _invalidateCleanedPreviewIfNeeded();
    final stroke = WatermarkBrushStroke(
      id: 'stroke_${DateTime.now().millisecondsSinceEpoch}',
      points: [WatermarkBrushPoint(nx.clamp(0.0, 1.0), ny.clamp(0.0, 1.0))],
      radius: watermarkBrushRadius.value,
    );
    watermarkBrushStrokes.add(stroke);
  }

  void appendBrushPoint(double nx, double ny) {
    if (watermarkBrushStrokes.isEmpty) return;
    final last = watermarkBrushStrokes.last;
    last.points.add(
      WatermarkBrushPoint(nx.clamp(0.0, 1.0), ny.clamp(0.0, 1.0)),
    );
    watermarkBrushStrokes.refresh();
  }

  void endBrushStroke() {
    _syncWatermarksToProject();
    saveProject(showFeedback: false);
  }

  void undoBrushStroke() {
    if (watermarkBrushStrokes.isEmpty) return;
    watermarkBrushStrokes.removeLast();
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
    saveProject(showFeedback: false);
  }

  void clearBrushStrokes() {
    if (watermarkBrushStrokes.isEmpty) return;
    watermarkBrushStrokes.clear();
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
    saveProject(showFeedback: false);
  }

  void setBrushRemovalMode(WatermarkRemovalMode mode) {
    brushRemovalMode.value = mode;
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
    saveProject(showFeedback: false);
  }

  void setBrushStrength(double val, {bool saveImmediately = true}) {
    brushStrength.value = val;
    _syncWatermarksToProject();
    if (saveImmediately) {
      _invalidateCleanedPreviewIfNeeded();
      saveProject(showFeedback: false);
    }
  }

  void setBrushPatchColor(int colorVal) {
    brushPatchColorValue.value = colorVal;
    _syncWatermarksToProject();
    _invalidateCleanedPreviewIfNeeded();
    saveProject(showFeedback: false);
  }

  Future<void> processWatermarkRemoval() async {
    final clip = primaryClip;
    if (clip == null) {
      Get.snackbar('No Video', 'No video clip loaded.');
      return;
    }

    final enabled = watermarkRegions.where((r) => r.isEnabled).toList();
    if (enabled.isEmpty && watermarkBrushStrokes.isEmpty) {
      Get.snackbar(
        'No Selection',
        'Add a box or paint over the watermark logo first.',
      );
      return;
    }

    isProcessingWatermark.value = true;
    watermarkProgress.value = 0.02;
    watermarkStatus.value = 'Initializing watermark remover...';

    try {
      final oldCleaned = project.value.cleanedVideoPath;
      final cleanedPath = await WatermarkRemovalEngine.processVideoWatermark(
        sourceVideoPath: clip.filePath,
        projectId: project.value.id,
        regions: enabled,
        brushStrokes: watermarkBrushStrokes.toList(),
        brushMode: brushRemovalMode.value,
        brushStrength: brushStrength.value,
        brushPatchColorValue: brushPatchColorValue.value,
        videoWidth: clip.width,
        videoHeight: clip.height,
        totalDurationMs: clip.effectiveDurationMs,
        onProgress: (progress, status) {
          watermarkProgress.value = progress;
          watermarkStatus.value = status;
        },
      );

      // Clear brush paint marks and auto-close brush tool after successful removal
      watermarkBrushStrokes.clear();
      isWatermarkBrushMode.value = false;
      resetWatermarkZoom();

      project.update((p) {
        if (p != null) {
          p.cleanedVideoPath = cleanedPath;
          p.watermarkRegions = watermarkRegions.toList();
          p.watermarkBrushStrokes = [];
          p.brushRemovalMode = brushRemovalMode.value;
          p.brushStrength = brushStrength.value;
          p.brushPatchColorValue = brushPatchColorValue.value;
        }
      });
      await saveProject(showFeedback: false);

      if (oldCleaned != null && oldCleaned != cleanedPath) {
        try {
          final oldFile = File(oldCleaned);
          if (await oldFile.exists()) await oldFile.delete();
        } catch (_) {}
      }

      final pos = currentPositionMs.value;
      await _initializeVideoPlayer(restorePositionMs: pos);

      Get.snackbar(
        'Watermark Removed! ✨',
        'Preview updated with clean video. Ready to export!',
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 3),
      );
    } catch (e) {
      Get.snackbar(
        'Watermark Removal Failed',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 4),
      );
    } finally {
      isProcessingWatermark.value = false;
      watermarkProgress.value = 0.0;
      watermarkStatus.value = '';
    }
  }

  Future<void> revertToOriginalVideo() async {
    await _invalidateCleanedPreviewIfNeeded();
    await saveProject(showFeedback: false);
    Get.snackbar(
      'Original Restored',
      'Showing original video so you can adjust watermark boxes.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> cancelWatermarkProcessing() async {
    await WatermarkRemovalEngine.cancelProcessing();
    isProcessingWatermark.value = false;
    watermarkProgress.value = 0.0;
    watermarkStatus.value = '';
  }

  // ==========================================
  // TIMELINE SYSTEM (Trim, Split, Speed, Multi-Clip)
  // ==========================================

  VideoClip? get selectedClip {
    if (project.value.clips.isEmpty) return null;
    final idx = selectedClipIndex.value.clamp(
      0,
      project.value.clips.length - 1,
    );
    return project.value.clips[idx];
  }

  void selectClip(int index) {
    if (index >= 0 && index < project.value.clips.length) {
      selectedClipIndex.value = index;
    }
  }

  void updateClipTrim(
    int index,
    int startMs,
    int endMs, {
    bool saveImmediately = true,
  }) {
    project.update((p) {
      if (p == null || index < 0 || index >= p.clips.length) return;
      final c = p.clips[index];
      final safeStart = startMs.clamp(0, c.sourceDurationMs - 500);
      final safeEnd = endMs.clamp(safeStart + 500, c.sourceDurationMs);
      p.clips[index] = c.copyWith(trimStartMs: safeStart, trimEndMs: safeEnd);
    });
    if (index == 0) {
      totalDurationMs.value = primaryClip?.effectiveDurationMs ?? 0;
    }
    if (saveImmediately) {
      saveProject(showFeedback: false);
    }
  }

  void updateClipSpeed(int index, double speed) {
    final safeSpeed = speed.clamp(0.5, 2.0);
    project.update((p) {
      if (p == null || index < 0 || index >= p.clips.length) return;
      p.clips[index] = p.clips[index].copyWith(speed: safeSpeed);
    });
    if (index == 0) {
      videoPlayerController?.setPlaybackSpeed(safeSpeed);
      totalDurationMs.value = primaryClip?.effectiveDurationMs ?? 0;
    }
    saveProject(showFeedback: false);
  }

  void splitClipAtPlayhead() {
    final idx = selectedClipIndex.value;
    final clips = project.value.clips;
    if (idx < 0 || idx >= clips.length) return;
    final clip = clips[idx];
    final splitPoint = currentPositionMs.value;
    if (splitPoint <= clip.trimStartMs + 400 ||
        splitPoint >= clip.trimEndMs - 400) {
      Get.snackbar(
        'Move Playhead',
        'Scrub inside the clip (away from edges) to split.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    final firstPart = clip.copyWith(trimEndMs: splitPoint);
    final secondPart = clip.copyWith(
      id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
      trimStartMs: splitPoint,
    );

    project.update((p) {
      if (p == null) return;
      p.clips[idx] = firstPart;
      p.clips.insert(idx + 1, secondPart);
    });
    selectedClipIndex.value = idx + 1;
    saveProject(showFeedback: false);
    Get.snackbar(
      'Clip Split ✂️',
      'Split into 2 segments at ${(splitPoint / 1000).toStringAsFixed(1)}s.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> addClipFromGallery() async {
    final file = await VideoImportEngine.pickVideoFile();
    if (file == null) return;
    final newClip = await VideoImportEngine.extractClipMetadata(file);
    project.update((p) {
      p?.clips.add(newClip);
    });
    selectedClipIndex.value = project.value.clips.length - 1;
    saveProject(showFeedback: false);
    Get.snackbar(
      'Clip Added',
      'Added clip (${(newClip.sourceDurationMs / 1000).toStringAsFixed(1)}s) to timeline.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _loadTimelineThumbnails(VideoClip clip) async {
    if (timelineThumbnails.isNotEmpty) return;
    final thumbs = await ThumbnailStripEngine.extractThumbnails(
      videoPath: clip.filePath,
      projectId: project.value.id,
      durationMs: clip.sourceDurationMs > 0 ? clip.sourceDurationMs : 15000,
    );
    if (thumbs.isNotEmpty) {
      timelineThumbnails.assignAll(thumbs);
    }
  }

  void duplicateSelectedClip() {
    final idx = selectedClipIndex.value;
    final clips = project.value.clips;
    if (idx < 0 || idx >= clips.length) return;
    final copy = clips[idx].copyWith(
      id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
    );
    project.update((p) {
      p?.clips.insert(idx + 1, copy);
    });
    selectedClipIndex.value = idx + 1;
    saveProject(showFeedback: false);
    Get.snackbar(
      'Clip Duplicated',
      'Added duplicate segment to timeline.',
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  void removeClip(int index) {
    if (project.value.clips.length <= 1) {
      Get.snackbar('Cannot Remove', 'Project must keep at least 1 video clip.');
      return;
    }
    project.update((p) {
      if (p != null && index >= 0 && index < p.clips.length) {
        p.clips.removeAt(index);
      }
    });
    if (selectedClipIndex.value >= project.value.clips.length) {
      selectedClipIndex.value = project.value.clips.length - 1;
    }
    saveProject(showFeedback: false);
  }

  void updateClipTransition(
    int clipIndex,
    VideoTransitionType type, {
    double? durationSec,
    bool saveImmediately = true,
  }) {
    project.update((p) {
      if (p == null || clipIndex < 0 || clipIndex >= p.clips.length) return;
      p.clips[clipIndex] = p.clips[clipIndex].copyWith(
        transitionOut: type,
        transitionDurationSec: durationSec,
      );
    });
    if (saveImmediately) {
      saveProject(showFeedback: false);
    }
  }

  void applyTransitionToAllClips(
    VideoTransitionType type, {
    double? durationSec,
  }) {
    project.update((p) {
      if (p == null) return;
      for (int i = 0; i < p.clips.length - 1; i++) {
        p.clips[i] = p.clips[i].copyWith(
          transitionOut: type,
          transitionDurationSec: durationSec,
        );
      }
    });
    saveProject(showFeedback: false);
  }

  // ==========================================
  // TRANSITIONS SYSTEM
  // ==========================================

  void updateTransitionSettings(
    TransitionSettings updated, {
    bool saveImmediately = true,
  }) {
    transitionSettings.value = updated;
    project.update((p) {
      if (p != null) p.transitions = updated;
    });
    if (saveImmediately) {
      saveProject(showFeedback: false);
    }
  }

  // ==========================================
  // VIDEO ENHANCE & COLOR GRADING SYSTEM
  // ==========================================

  void updateEnhanceSettings(
    VideoEnhanceSettings updated, {
    bool saveImmediately = true,
  }) {
    enhanceSettings.value = updated;
    project.update((p) {
      if (p != null) p.enhance = updated;
    });
    if (saveImmediately) {
      saveProject(showFeedback: false);
    }
  }

  void applyEnhancePreset(String presetName) {
    final current = enhanceSettings.value;
    VideoEnhanceSettings next;
    switch (presetName) {
      case 'Vivid':
        next = current.copyWith(
          brightness: 0.04,
          contrast: 1.15,
          saturation: 1.35,
          sharpness: 0.5,
          presetName: 'Vivid',
        );
        break;
      case 'Cinema':
        next = current.copyWith(
          brightness: -0.04,
          contrast: 1.25,
          saturation: 0.85,
          sharpness: 0.4,
          presetName: 'Cinema',
        );
        break;
      case 'Crisp HD':
        next = current.copyWith(
          brightness: 0.02,
          contrast: 1.10,
          saturation: 1.08,
          sharpness: 1.1,
          denoise: true,
          lanczosUpscale: true,
          presetName: 'Crisp HD',
        );
        break;
      case 'B&W':
        next = current.copyWith(
          brightness: 0.0,
          contrast: 1.25,
          saturation: 0.0,
          sharpness: 0.5,
          presetName: 'B&W',
        );
        break;
      default:
        next = VideoEnhanceSettings(
          lanczosUpscale: current.lanczosUpscale,
          presetName: 'Original',
        );
    }
    updateEnhanceSettings(next);
  }

  // ==========================================
  // AUDIO & BACKGROUND MUSIC SYSTEM
  // ==========================================

  void setOriginalVolume(double vol, {bool saveImmediately = true}) {
    originalAudioVolume.value = vol.clamp(0.0, 1.5);
    if (!isOriginalAudioMuted.value) {
      videoPlayerController?.setVolume(vol.clamp(0.0, 1.0));
    }
    project.update((p) {
      if (p != null) p.originalAudioVolume = originalAudioVolume.value;
    });
    if (saveImmediately) saveProject(showFeedback: false);
  }

  void toggleOriginalMute(bool muted) {
    isOriginalAudioMuted.value = muted;
    videoPlayerController?.setVolume(
      muted ? 0.0 : originalAudioVolume.value.clamp(0.0, 1.0),
    );
    project.update((p) {
      if (p != null) p.isOriginalAudioMuted = muted;
    });
    saveProject(showFeedback: false);
  }

  Future<void> applyBackgroundMusic(String path, String name) async {
    await _stopBgMusicPreview();
    updateAudioSettings(
      audioSettings.value.copyWith(
        bgMusicPath: path,
        bgMusicName: name,
        bgMusicStartMs: 0,
        clearBgMusicEnd: true,
      ),
    );
    Get.snackbar(
      'Music Added 🎵',
      name,
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> pickBackgroundMusic() async {
    final platformFile = await FilePicker.pickFile(type: FileType.audio);
    if (platformFile == null || platformFile.path == null) return;
    await applyBackgroundMusic(platformFile.path!, platformFile.name);
  }

  Future<AudioFolderInfo?> setPermanentAudioFolder() async {
    final info = await AudioFolderPrefs.selectPermanentFolder();
    if (info != null) {
      permanentAudioFolderName.value = info.displayName;
      Get.snackbar(
        'Permanent Folder Set',
        info.displayName,
        snackPosition: SnackPosition.BOTTOM,
        duration: const Duration(seconds: 2),
      );
    }
    return info;
  }

  Future<void> pickAudioFromPermanentFolder() async {
    var folder = await AudioFolderPrefs.getPermanentFolder();
    if (folder == null) {
      folder = await setPermanentAudioFolder();
      if (folder == null) return;
    } else {
      permanentAudioFolderName.value = folder.displayName;
    }

    try {
      final picked = await GalleryBridge.pickAudioFromPermanentFolder(
        folderUri: folder.uri,
      );
      if (picked != null) {
        await applyBackgroundMusic(picked.filePath, picked.fileName);
      }
    } catch (e) {
      Get.snackbar(
        'Audio Picker Error',
        e.toString().replaceAll('Exception: ', ''),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> removeBackgroundMusic() async {
    await _stopBgMusicPreview();
    updateAudioSettings(audioSettings.value.copyWith(clearBgMusic: true));
  }

  void updateAudioSettings(
    AudioTrackSettings updated, {
    bool saveImmediately = true,
  }) {
    audioSettings.value = updated;
    _bgAudioPlayer?.setVolume(updated.bgMusicVolume.clamp(0.0, 1.0));
    project.update((p) {
      if (p != null) p.audio = updated;
    });
    if (saveImmediately) saveProject(showFeedback: false);
  }

  Future<void> togglePreviewBgMusic() async {
    final path = audioSettings.value.bgMusicPath;
    if (path == null || !await File(path).exists()) return;

    _bgAudioPlayer ??= AudioPlayer();
    if (isBgMusicPlaying.value) {
      await _stopBgMusicPreview();
    } else {
      await _bgAudioPlayer!.setReleaseMode(ReleaseMode.loop);
      await _bgAudioPlayer!.setVolume(
        audioSettings.value.bgMusicVolume.clamp(0.0, 1.0),
      );
      await _bgAudioPlayer!.play(DeviceFileSource(path));
      isBgMusicPlaying.value = true;
    }
  }

  Future<void> _stopBgMusicPreview() async {
    if (_bgAudioPlayer != null) {
      await _bgAudioPlayer!.stop();
    }
    isBgMusicPlaying.value = false;
  }

  // ==========================================
  // VN EFFECTS SYSTEM
  // ==========================================

  void addOrReplaceVideoEffect(
    String name,
    String category, {
    int durationMs = 500,
    bool forceNew = false,
  }) {
    final totalMs = totalDurationMs.value > 0 ? totalDurationMs.value : 15000;
    final int start =
        currentPositionMs.value.clamp(0, math.max(0, totalMs - 300)).toInt();
    final int end =
        (start + durationMs).clamp(start + 200, totalMs).toInt();

    if (!forceNew) {
      final selId = selectedEffectId.value;
      if (selId != null) {
        final idx = videoEffects.indexWhere((e) => e.id == selId);
        if (idx != -1) {
          final existing = videoEffects[idx];
          // Only replace if playhead is inside the selected effect; otherwise add a new one!
          if (start >= existing.startMs && start <= existing.endMs) {
            videoEffects[idx] = existing.copyWith(
              name: name,
              category: category,
            );
            videoEffects.refresh();
            _syncEffectsToProject();
            saveProject(showFeedback: false);
            return;
          }
        }
      }
    }

    final item = VideoEffectItem(
      id: 'fx_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      category: category,
      startMs: start,
      endMs: end,
    );
    videoEffects.add(item);
    selectedEffectId.value = item.id;
    _syncEffectsToProject();
    saveProject(showFeedback: false);
  }

  void duplicateVideoEffect(String id) {
    final idx = videoEffects.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final src = videoEffects[idx];
    final totalMs = totalDurationMs.value > 0 ? totalDurationMs.value : 15000;
    final dur = math.max(200, src.endMs - src.startMs);

    // Place at playhead if playhead is outside src; otherwise right after src
    final playhead = currentPositionMs.value;
    int newStart = (playhead < src.startMs || playhead > src.endMs)
        ? playhead
        : (src.endMs + 250);
    newStart = newStart.clamp(0, math.max(0, totalMs - 250)).toInt();
    final int newEnd = (newStart + dur).clamp(newStart + 200, totalMs).toInt();

    final copy = VideoEffectItem(
      id: 'fx_${DateTime.now().millisecondsSinceEpoch}',
      name: src.name,
      category: src.category,
      startMs: newStart,
      endMs: newEnd,
    );
    videoEffects.add(copy);
    selectedEffectId.value = copy.id;
    _syncEffectsToProject();
    saveProject(showFeedback: false);
  }

  void updateVideoEffect(
    VideoEffectItem updated, {
    bool saveImmediately = true,
  }) {
    final idx = videoEffects.indexWhere((e) => e.id == updated.id);
    if (idx == -1) return;
    videoEffects[idx] = updated;
    videoEffects.refresh();
    _syncEffectsToProject();
    if (saveImmediately) saveProject(showFeedback: false);
  }

  void removeVideoEffect(String id) {
    videoEffects.removeWhere((e) => e.id == id);
    if (selectedEffectId.value == id) {
      selectedEffectId.value = null;
    }
    _syncEffectsToProject();
    saveProject(showFeedback: false);
  }

  void _syncEffectsToProject() {
    project.update((p) {
      if (p != null) p.videoEffects = videoEffects.toList();
    });
  }
}
