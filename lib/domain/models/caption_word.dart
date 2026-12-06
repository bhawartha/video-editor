class CaptionWord {
  final String id;
  String text;
  int startMs;
  int endMs;
  final double confidence; // 0.0 to 1.0
  bool isEdited;

  CaptionWord({
    required this.id,
    required this.text,
    required this.startMs,
    required this.endMs,
    this.confidence = 1.0,
    this.isEdited = false,
  });

  int get durationMs => endMs - startMs;

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'startMs': startMs,
    'endMs': endMs,
    'confidence': confidence,
    'isEdited': isEdited,
  };

  factory CaptionWord.fromJson(Map<String, dynamic> json) => CaptionWord(
    id: json['id'] as String,
    text: json['text'] as String,
    startMs: json['startMs'] as int,
    endMs: json['endMs'] as int,
    confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
    isEdited: json['isEdited'] as bool? ?? false,
  );

  CaptionWord copyWith({
    String? id,
    String? text,
    int? startMs,
    int? endMs,
    double? confidence,
    bool? isEdited,
  }) {
    return CaptionWord(
      id: id ?? this.id,
      text: text ?? this.text,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      confidence: confidence ?? this.confidence,
      isEdited: isEdited ?? this.isEdited,
    );
  }
}
