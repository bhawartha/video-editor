import 'video_clip.dart';
import 'caption_sentence.dart';
import 'caption_style.dart';
import 'watermark_region.dart';
import 'editor_effects.dart';

enum ProjectAspectRatio {
  vertical9x16, // 9:16 TikTok / Reels / Shorts
  square1x1,    // 1:1 Instagram Post
  landscape16x9 // 16:9 YouTube / Standard
}

class ProjectModel {
  final String id;
  String name;
  final DateTime createdAt;
  DateTime updatedAt;
  ProjectAspectRatio aspectRatio;
  List<VideoClip> clips;
  List<CaptionSentence> captions;
  CaptionStyle captionStyle;
  List<WatermarkRegion> watermarkRegions;
  List<WatermarkBrushStroke> watermarkBrushStrokes;
  WatermarkRemovalMode brushRemovalMode;
  double brushStrength;
  int brushPatchColorValue;
  String? cleanedVideoPath;
  double originalAudioVolume;
  bool isOriginalAudioMuted;
  TransitionSettings transitions;
  VideoEnhanceSettings enhance;
  AudioTrackSettings audio;
  List<VideoEffectItem> videoEffects;

  ProjectModel({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.aspectRatio = ProjectAspectRatio.vertical9x16,
    List<VideoClip>? clips,
    List<CaptionSentence>? captions,
    CaptionStyle? captionStyle,
    List<WatermarkRegion>? watermarkRegions,
    List<WatermarkBrushStroke>? watermarkBrushStrokes,
    this.brushRemovalMode = WatermarkRemovalMode.delogo,
    this.brushStrength = 14.0,
    this.brushPatchColorValue = 0xFF000000,
    this.cleanedVideoPath,
    this.originalAudioVolume = 1.0,
    this.isOriginalAudioMuted = false,
    TransitionSettings? transitions,
    VideoEnhanceSettings? enhance,
    AudioTrackSettings? audio,
    List<VideoEffectItem>? videoEffects,
  })  : clips = clips ?? [],
        captions = captions ?? [],
        captionStyle = captionStyle ?? CaptionStyle(),
        watermarkRegions = watermarkRegions ?? [],
        watermarkBrushStrokes = watermarkBrushStrokes ?? [],
        transitions = transitions ?? TransitionSettings(),
        enhance = enhance ?? VideoEnhanceSettings(),
        audio = audio ?? AudioTrackSettings(),
        videoEffects = videoEffects ?? [];

  int get totalDurationMs {
    return clips.fold(0, (sum, clip) => sum + clip.effectiveDurationMs);
  }

  double get aspectRatioValue {
    switch (aspectRatio) {
      case ProjectAspectRatio.vertical9x16:
        return 9 / 16;
      case ProjectAspectRatio.square1x1:
        return 1 / 1;
      case ProjectAspectRatio.landscape16x9:
        return 16 / 9;
    }
  }

  String get aspectRatioLabel {
    switch (aspectRatio) {
      case ProjectAspectRatio.vertical9x16:
        return '9:16';
      case ProjectAspectRatio.square1x1:
        return '1:1';
      case ProjectAspectRatio.landscape16x9:
        return '16:9';
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'aspectRatio': aspectRatio.index,
    'clips': clips.map((c) => c.toJson()).toList(),
    'captions': captions.map((c) => c.toJson()).toList(),
    'captionStyle': captionStyle.toJson(),
    'watermarkRegions': watermarkRegions.map((w) => w.toJson()).toList(),
    'watermarkBrushStrokes':
        watermarkBrushStrokes.map((s) => s.toJson()).toList(),
    'brushRemovalMode': brushRemovalMode.index,
    'brushStrength': brushStrength,
    'brushPatchColorValue': brushPatchColorValue,
    'cleanedVideoPath': cleanedVideoPath,
    'originalAudioVolume': originalAudioVolume,
    'isOriginalAudioMuted': isOriginalAudioMuted,
    'transitions': transitions.toJson(),
    'enhance': enhance.toJson(),
    'audio': audio.toJson(),
    'videoEffects': videoEffects.map((e) => e.toJson()).toList(),
  };

  factory ProjectModel.fromJson(Map<String, dynamic> json) => ProjectModel(
    id: json['id'] as String,
    name: json['name'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    aspectRatio: ProjectAspectRatio.values[json['aspectRatio'] as int? ?? 0],
    clips: (json['clips'] as List<dynamic>?)
            ?.map((c) => VideoClip.fromJson(c as Map<String, dynamic>))
            .toList() ??
        [],
    captions: (json['captions'] as List<dynamic>?)
            ?.map((c) => CaptionSentence.fromJson(c as Map<String, dynamic>))
            .toList() ??
        [],
    captionStyle: json['captionStyle'] != null
        ? CaptionStyle.fromJson(json['captionStyle'] as Map<String, dynamic>)
        : CaptionStyle(),
    watermarkRegions: (json['watermarkRegions'] as List<dynamic>?)
            ?.map((w) => WatermarkRegion.fromJson(w as Map<String, dynamic>))
            .toList() ??
        [],
    watermarkBrushStrokes: (json['watermarkBrushStrokes'] as List<dynamic>?)
            ?.map(
              (s) => WatermarkBrushStroke.fromJson(s as Map<String, dynamic>),
            )
            .toList() ??
        [],
    brushRemovalMode: WatermarkRemovalMode.values[
        (json['brushRemovalMode'] as int? ?? 0).clamp(
          0,
          WatermarkRemovalMode.values.length - 1,
        )],
    brushStrength: (json['brushStrength'] as num?)?.toDouble() ?? 14.0,
    brushPatchColorValue: json['brushPatchColorValue'] as int? ?? 0xFF000000,
    cleanedVideoPath: json['cleanedVideoPath'] as String?,
    originalAudioVolume: (json['originalAudioVolume'] as num?)?.toDouble() ?? 1.0,
    isOriginalAudioMuted: json['isOriginalAudioMuted'] as bool? ?? false,
    transitions: json['transitions'] != null
        ? TransitionSettings.fromJson(json['transitions'] as Map<String, dynamic>)
        : TransitionSettings(),
    enhance: json['enhance'] != null
        ? VideoEnhanceSettings.fromJson(json['enhance'] as Map<String, dynamic>)
        : VideoEnhanceSettings(),
    audio: json['audio'] != null
        ? AudioTrackSettings.fromJson(json['audio'] as Map<String, dynamic>)
        : AudioTrackSettings(),
    videoEffects: (json['videoEffects'] as List<dynamic>?)
            ?.map((e) => VideoEffectItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
  );
}
