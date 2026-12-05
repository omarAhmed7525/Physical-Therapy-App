/// Immutable data model representing a single home exercise in a session.
///
/// Rules:
/// - Plain immutable class with [fromMap], [toMap], and [copyWith] only.
class HomeExerciseModel {
  final String text;
  final String? videoUrl;

  const HomeExerciseModel({
    required this.text,
    this.videoUrl,
  });

  factory HomeExerciseModel.fromMap(Map<String, dynamic> map) {
    final rawUrl = map['videoUrl'];
    final url = rawUrl is String && rawUrl.trim().isNotEmpty ? rawUrl : null;
    return HomeExerciseModel(
      text: map['text'] is String ? map['text'] as String : '',
      videoUrl: url,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'text': text,
      'videoUrl': videoUrl,
    };
  }

  HomeExerciseModel copyWith({
    String? text,
    String? videoUrl,
    bool clearVideoUrl = false,
  }) {
    return HomeExerciseModel(
      text: text ?? this.text,
      videoUrl: clearVideoUrl ? null : (videoUrl ?? this.videoUrl),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeExerciseModel &&
          runtimeType == other.runtimeType &&
          text == other.text &&
          videoUrl == other.videoUrl;

  @override
  int get hashCode => Object.hash(text, videoUrl);
}
