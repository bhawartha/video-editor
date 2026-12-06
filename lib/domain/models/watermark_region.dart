enum WatermarkRemovalMode {
  delogo('Smart Remove', 'Seamless pixel interpolation (best for logos)'),
  blur('Soft Blur', 'Smooth Gaussian-style blur'),
  pixelate('Pixelate', 'Mosaic block censor'),
  patch('Solid Patch', 'Opaque color cover');

  final String label;
  final String description;
  const WatermarkRemovalMode(this.label, this.description);
}

class WatermarkRegion {
  final String id;
  double x; // Normalized 0.0..1.0 (left edge relative to video width)
  double y; // Normalized 0.0..1.0 (top edge relative to video height)
  double width; // Normalized 0.03..1.0
  double height; // Normalized 0.03..1.0
  WatermarkRemovalMode mode;
  double blurStrength; // 2.0..30.0 (used for blur & pixelate)
  int patchColorValue; // ARGB int (used for patch)
  bool isEnabled;

  WatermarkRegion({
    required this.id,
    this.x = 0.74,
    this.y = 0.84,
    this.width = 0.20,
    this.height = 0.10,
    this.mode = WatermarkRemovalMode.delogo,
    this.blurStrength = 14.0,
    this.patchColorValue = 0xFF000000,
    this.isEnabled = true,
  });

  WatermarkRegion copyWith({
    String? id,
    double? x,
    double? y,
    double? width,
    double? height,
    WatermarkRemovalMode? mode,
    double? blurStrength,
    int? patchColorValue,
    bool? isEnabled,
  }) {
    return WatermarkRegion(
      id: id ?? this.id,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      mode: mode ?? this.mode,
      blurStrength: blurStrength ?? this.blurStrength,
      patchColorValue: patchColorValue ?? this.patchColorValue,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'mode': mode.index,
    'blurStrength': blurStrength,
    'patchColorValue': patchColorValue,
    'isEnabled': isEnabled,
  };

  factory WatermarkRegion.fromJson(Map<String, dynamic> json) {
    final modeIdx = (json['mode'] as int? ?? 0).clamp(
      0,
      WatermarkRemovalMode.values.length - 1,
    );
    return WatermarkRegion(
      id: json['id'] as String,
      x: (json['x'] as num?)?.toDouble() ?? 0.74,
      y: (json['y'] as num?)?.toDouble() ?? 0.84,
      width: (json['width'] as num?)?.toDouble() ?? 0.20,
      height: (json['height'] as num?)?.toDouble() ?? 0.10,
      mode: WatermarkRemovalMode.values[modeIdx],
      blurStrength: (json['blurStrength'] as num?)?.toDouble() ?? 14.0,
      patchColorValue: json['patchColorValue'] as int? ?? 0xFF000000,
      isEnabled: json['isEnabled'] as bool? ?? true,
    );
  }
}

class WatermarkBrushPoint {
  final double x; // Normalized 0.0..1.0 relative to video width
  final double y; // Normalized 0.0..1.0 relative to video height

  const WatermarkBrushPoint(this.x, this.y);

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory WatermarkBrushPoint.fromJson(Map<String, dynamic> json) =>
      WatermarkBrushPoint(
        (json['x'] as num).toDouble(),
        (json['y'] as num).toDouble(),
      );
}

class WatermarkBrushStroke {
  final String id;
  final List<WatermarkBrushPoint> points;
  final double radius; // Normalized to video width (e.g., 0.015..0.08)

  WatermarkBrushStroke({
    required this.id,
    required this.points,
    this.radius = 0.035,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'points': points.map((p) => p.toJson()).toList(),
    'radius': radius,
  };

  factory WatermarkBrushStroke.fromJson(Map<String, dynamic> json) =>
      WatermarkBrushStroke(
        id: json['id'] as String,
        points: (json['points'] as List<dynamic>? ?? [])
            .map((p) => WatermarkBrushPoint.fromJson(p as Map<String, dynamic>))
            .toList(),
        radius: (json['radius'] as num?)?.toDouble() ?? 0.035,
      );
}
