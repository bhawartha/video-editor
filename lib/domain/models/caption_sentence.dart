import 'caption_word.dart';

class CaptionSentence {
  final String id;
  List<CaptionWord> words;

  CaptionSentence({
    required this.id,
    required this.words,
  });

  int get startMs => words.isNotEmpty ? words.first.startMs : 0;
  int get endMs => words.isNotEmpty ? words.last.endMs : 0;
  int get durationMs => endMs - startMs;

  String get fullText => words.map((w) => w.text).join(' ');

  Map<String, dynamic> toJson() => {
    'id': id,
    'words': words.map((w) => w.toJson()).toList(),
  };

  factory CaptionSentence.fromJson(Map<String, dynamic> json) => CaptionSentence(
    id: json['id'] as String,
    words: (json['words'] as List<dynamic>)
        .map((w) => CaptionWord.fromJson(w as Map<String, dynamic>))
        .toList(),
  );

  CaptionSentence copyWith({
    String? id,
    List<CaptionWord>? words,
  }) {
    return CaptionSentence(
      id: id ?? this.id,
      words: words != null ? List<CaptionWord>.from(words) : this.words,
    );
  }
}
