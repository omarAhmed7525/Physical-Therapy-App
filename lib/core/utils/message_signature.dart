/// Builds the Arabic WhatsApp message signature.
///
/// Returns `دكتور {doctorName}` when [doctorName] is non-empty after trimming,
/// otherwise falls back to `عيادة العلاج الطبيعي`.
String buildMessageSignature(String? doctorName) {
  final trimmed = doctorName?.trim() ?? '';
  if (trimmed.isNotEmpty) {
    return 'دكتور $trimmed';
  }
  return 'عيادة العلاج الطبيعي';
}

/// Builds the WhatsApp reminder message for today's session card.
String buildTodayReminderMessage({
  required String timeText,
  String? doctorName,
}) {
  return 'مرحباً، تذكير بموعد جلستك اليوم الساعة $timeText\n'
      '${buildMessageSignature(doctorName)}';
}

/// Builds the WhatsApp reminder message for a session card.
String buildSessionReminderMessage({
  required String dateText,
  String? doctorName,
}) {
  return 'مرحباً، تذكير بموعد جلستك يوم $dateText\n'
      '${buildMessageSignature(doctorName)}';
}

/// Builds the WhatsApp reminder message for patient details.
String buildPatientReminderMessage({
  required String patientName,
  String? doctorName,
}) {
  return 'مرحباً $patientName، موعدك القادم في العيادة\n'
      '${buildMessageSignature(doctorName)}';
}
