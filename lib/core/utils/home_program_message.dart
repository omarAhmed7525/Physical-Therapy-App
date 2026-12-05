import 'package:physical_therapy/core/utils/message_signature.dart';
import 'package:physical_therapy/models/home_exercise_model.dart';

/// Builds the Arabic WhatsApp message for a session's home program.
///
/// Skips exercises whose [HomeExerciseModel.text] and
/// [HomeExerciseModel.videoUrl] are both empty after trimming, and numbers
/// the remaining exercises sequentially (`تمرين 1`, `تمرين 2`, ...).
String buildHomeProgramMessage({
  required String patientName,
  required String weekdayText,
  required String dateText,
  required List<HomeExerciseModel> exercises,
  required String doctorName,
}) {
  final buffer = StringBuffer();
  buffer.writeln('السلام عليكم $patientName،');
  buffer.writeln(
    'البرنامج المنزلي المطلوب منك بعد جلسة يوم $weekdayText $dateText:',
  );

  int index = 1;
  for (final exercise in exercises) {
    final text = exercise.text.trim();
    final url = exercise.videoUrl?.trim() ?? '';
    if (text.isEmpty && url.isEmpty) {
      continue;
    }

    buffer.writeln();
    buffer.writeln('تمرين $index:');
    if (text.isNotEmpty) {
      buffer.writeln(text);
    }
    if (url.isNotEmpty) {
      buffer.writeln(url);
    }
    index++;
  }

  buffer.writeln();
  buffer.write(buildMessageSignature(doctorName));

  return buffer.toString().trimRight();
}
