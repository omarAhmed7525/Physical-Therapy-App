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
