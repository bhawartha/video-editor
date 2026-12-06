import 'editor_effects.dart';

class VideoClip {
  final String id;
  final String filePath;
  final int sourceDurationMs;
  int trimStartMs;
  int trimEndMs;
  final int width;
  final int height;
  final double fps;
  final int fileSize;
  double speed;
  VideoTransitionType transitionOut;
  double transitionDurationSec;

  VideoClip({
    required this.id,
    required this.filePath,
    required this.sourceDurationMs,
    required this.trimStartMs,
    required this.trimEndMs,
    required this.width,
    required this.height,
    this.fps = 30.0,
    this.fileSize = 0,
    this.speed = 1.0,
    this.transitionOut = VideoTransitionType.none,
    this.transitionDurationSec = 0.6,
  });

  int get effectiveDurationMs {
    final raw = (trimEndMs - trimStartMs).clamp(0, sourceDurationMs);
    return speed > 0 ? (raw / speed).round() : raw;
  }

  double get aspectRatio => height > 0 ? width / height : 16 / 9;

  Map<String, dynamic> toJson() => {
    'id': id,
    'filePath': filePath,
    'sourceDurationMs': sourceDurationMs,
    'trimStartMs': trimStartMs,
    'trimEndMs': trimEndMs,
    'width': width,
    'height': height,
    'fps': fps,
    'fileSize': fileSize,
    'speed': speed,
    'transitionOut': transitionOut.index,
    'transitionDurationSec': transitionDurationSec,
  };

  factory VideoClip.fromJson(Map<String, dynamic> json) => VideoClip(
    id: json['id'] as String,
    filePath: json['filePath'] as String,
    sourceDurationMs: json['sourceDurationMs'] as int,
    trimStartMs: json['trimStartMs'] as int,
    trimEndMs: json['trimEndMs'] as int,
    width: json['width'] as int? ?? 1080,
    height: json['height'] as int? ?? 1920,
    fps: (json['fps'] as num?)?.toDouble() ?? 30.0,
    fileSize: json['fileSize'] as int? ?? 0,
    speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
    transitionOut: VideoTransitionType.values[
        (json['transitionOut'] as int? ?? 0).clamp(
          0,
          VideoTransitionType.values.length - 1,
        )],
    transitionDurationSec:
        (json['transitionDurationSec'] as num?)?.toDouble() ?? 0.6,
  );

  VideoClip copyWith({
    String? id,
    String? filePath,
    int? sourceDurationMs,
    int? trimStartMs,
    int? trimEndMs,
    int? width,
    int? height,
    double? fps,
    int? fileSize,
    double? speed,
    VideoTransitionType? transitionOut,
    double? transitionDurationSec,
  }) {
    return VideoClip(
      id: id ?? this.id,
      filePath: filePath ?? this.filePath,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      width: width ?? this.width,
      height: height ?? this.height,
      fps: fps ?? this.fps,
      fileSize: fileSize ?? this.fileSize,
      speed: speed ?? this.speed,
      transitionOut: transitionOut ?? this.transitionOut,
      transitionDurationSec:
          transitionDurationSec ?? this.transitionDurationSec,
    );
  }
}
