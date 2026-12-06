enum VideoTransitionType {
  none('Cut', 'Direct cut'),
  fadeBlack('Fade Black', 'Fade to/from black'),
  fadeWhite('Flash White', 'Fade to/from white'),
  dissolve('Dissolve', 'Smooth cross-dissolve'),
  wipeLeft('Wipe Left', 'Slide wipe left'),
  wipeRight('Wipe Right', 'Slide wipe right'),
  zoomIn('Zoom In', 'Smooth zoom transition');

  final String label;
  final String description;
  const VideoTransitionType(this.label, this.description);

  /// FFmpeg xfade transition name for multi-clip transitions
  String get xfadeName {
    switch (this) {
      case VideoTransitionType.none:
        return 'fade';
      case VideoTransitionType.fadeBlack:
        return 'fadeblack';
      case VideoTransitionType.fadeWhite:
        return 'fadewhite';
      case VideoTransitionType.dissolve:
        return 'dissolve';
      case VideoTransitionType.wipeLeft:
        return 'wipeleft';
      case VideoTransitionType.wipeRight:
        return 'wiperight';
      case VideoTransitionType.zoomIn:
        return 'smoothup';
    }
  }
}

class TransitionSettings {
  VideoTransitionType introType;
  VideoTransitionType outroType;
  VideoTransitionType betweenClipsType;
  double durationSec;

  TransitionSettings({
    this.introType = VideoTransitionType.none,
    this.outroType = VideoTransitionType.none,
    this.betweenClipsType = VideoTransitionType.dissolve,
    this.durationSec = 0.6,
  });

  TransitionSettings copyWith({
    VideoTransitionType? introType,
    VideoTransitionType? outroType,
    VideoTransitionType? betweenClipsType,
    double? durationSec,
  }) {
    return TransitionSettings(
      introType: introType ?? this.introType,
      outroType: outroType ?? this.outroType,
      betweenClipsType: betweenClipsType ?? this.betweenClipsType,
      durationSec: durationSec ?? this.durationSec,
    );
  }

  Map<String, dynamic> toJson() => {
    'introType': introType.index,
    'outroType': outroType.index,
    'betweenClipsType': betweenClipsType.index,
    'durationSec': durationSec,
  };

  factory TransitionSettings.fromJson(Map<String, dynamic> json) {
    final len = VideoTransitionType.values.length;
    return TransitionSettings(
      introType: VideoTransitionType
          .values[(json['introType'] as int? ?? 0).clamp(0, len - 1)],
      outroType: VideoTransitionType
          .values[(json['outroType'] as int? ?? 0).clamp(0, len - 1)],
      betweenClipsType: VideoTransitionType
          .values[(json['betweenClipsType'] as int? ?? 3).clamp(0, len - 1)],
      durationSec: (json['durationSec'] as num?)?.toDouble() ?? 0.6,
    );
  }
}

class VideoEnhanceSettings {
  double brightness; // -0.5 .. 0.5 (default 0.0)
  double contrast; // 0.5 .. 1.8 (default 1.0)
  double saturation; // 0.0 .. 2.0 (default 1.0)
  double sharpness; // 0.0 .. 2.0 (default 0.0)
  bool denoise;
  bool lanczosUpscale;
  String presetName;

  VideoEnhanceSettings({
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.sharpness = 0.0,
    this.denoise = false,
    this.lanczosUpscale = true,
    this.presetName = 'Original',
  });

  bool get hasColorAdjustments =>
      brightness.abs() > 0.01 ||
      (contrast - 1.0).abs() > 0.01 ||
      (saturation - 1.0).abs() > 0.01;

  VideoEnhanceSettings copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? sharpness,
    bool? denoise,
    bool? lanczosUpscale,
    String? presetName,
  }) {
    return VideoEnhanceSettings(
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      sharpness: sharpness ?? this.sharpness,
      denoise: denoise ?? this.denoise,
      lanczosUpscale: lanczosUpscale ?? this.lanczosUpscale,
      presetName: presetName ?? this.presetName,
    );
  }

  Map<String, dynamic> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'sharpness': sharpness,
    'denoise': denoise,
    'lanczosUpscale': lanczosUpscale,
    'presetName': presetName,
  };

  factory VideoEnhanceSettings.fromJson(Map<String, dynamic> json) =>
      VideoEnhanceSettings(
        brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
        contrast: (json['contrast'] as num?)?.toDouble() ?? 1.0,
        saturation: (json['saturation'] as num?)?.toDouble() ?? 1.0,
        sharpness: (json['sharpness'] as num?)?.toDouble() ?? 0.0,
        denoise: json['denoise'] as bool? ?? false,
        lanczosUpscale: json['lanczosUpscale'] as bool? ?? true,
        presetName: json['presetName'] as String? ?? 'Original',
      );
}

class AudioTrackSettings {
  String? bgMusicPath;
  String? bgMusicName;
  double bgMusicVolume; // 0.0 .. 1.5
  int bgMusicStartMs; // Timeline start offset in ms
  int? bgMusicEndMs; // Timeline end offset in ms (null = full video)
  bool fadeInAudio;
  bool fadeOutAudio;
  double fadeDurationSec; // 0.5 .. 3.0

  AudioTrackSettings({
    this.bgMusicPath,
    this.bgMusicName,
    this.bgMusicVolume = 0.45,
    this.bgMusicStartMs = 0,
    this.bgMusicEndMs,
    this.fadeInAudio = false,
    this.fadeOutAudio = false,
    this.fadeDurationSec = 1.0,
  });

  AudioTrackSettings copyWith({
    String? bgMusicPath,
    String? bgMusicName,
    bool clearBgMusic = false,
    double? bgMusicVolume,
    int? bgMusicStartMs,
    int? bgMusicEndMs,
    bool clearBgMusicEnd = false,
    bool? fadeInAudio,
    bool? fadeOutAudio,
    double? fadeDurationSec,
  }) {
    return AudioTrackSettings(
      bgMusicPath: clearBgMusic ? null : (bgMusicPath ?? this.bgMusicPath),
      bgMusicName: clearBgMusic ? null : (bgMusicName ?? this.bgMusicName),
      bgMusicVolume: bgMusicVolume ?? this.bgMusicVolume,
      bgMusicStartMs: clearBgMusic
          ? 0
          : (bgMusicStartMs ?? this.bgMusicStartMs),
      bgMusicEndMs: (clearBgMusic || clearBgMusicEnd)
          ? null
          : (bgMusicEndMs ?? this.bgMusicEndMs),
      fadeInAudio: fadeInAudio ?? this.fadeInAudio,
      fadeOutAudio: fadeOutAudio ?? this.fadeOutAudio,
      fadeDurationSec: fadeDurationSec ?? this.fadeDurationSec,
    );
  }

  Map<String, dynamic> toJson() => {
    'bgMusicPath': bgMusicPath,
    'bgMusicName': bgMusicName,
    'bgMusicVolume': bgMusicVolume,
    'bgMusicStartMs': bgMusicStartMs,
    'bgMusicEndMs': bgMusicEndMs,
    'fadeInAudio': fadeInAudio,
    'fadeOutAudio': fadeOutAudio,
    'fadeDurationSec': fadeDurationSec,
  };

  factory AudioTrackSettings.fromJson(Map<String, dynamic> json) =>
      AudioTrackSettings(
        bgMusicPath: json['bgMusicPath'] as String?,
        bgMusicName: json['bgMusicName'] as String?,
        bgMusicVolume: (json['bgMusicVolume'] as num?)?.toDouble() ?? 0.45,
        bgMusicStartMs: json['bgMusicStartMs'] as int? ?? 0,
        bgMusicEndMs: json['bgMusicEndMs'] as int?,
        fadeInAudio: json['fadeInAudio'] as bool? ?? false,
        fadeOutAudio: json['fadeOutAudio'] as bool? ?? false,
        fadeDurationSec: (json['fadeDurationSec'] as num?)?.toDouble() ?? 1.0,
      );
}

class VideoEffectItem {
  final String id;
  final String name;
  final String category; // Basic, Beats, Glitch, RGB, Blur, Rotation, Split
  int startMs;
  int endMs;

  VideoEffectItem({
    required this.id,
    required this.name,
    required this.category,
    required this.startMs,
    required this.endMs,
  });

  VideoEffectItem copyWith({
    String? id,
    String? name,
    String? category,
    int? startMs,
    int? endMs,
  }) {
    return VideoEffectItem(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'startMs': startMs,
    'endMs': endMs,
  };

  factory VideoEffectItem.fromJson(Map<String, dynamic> json) =>
      VideoEffectItem(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String? ?? 'Basic',
        startMs: json['startMs'] as int? ?? 0,
        endMs: json['endMs'] as int? ?? 1500,
      );
}
