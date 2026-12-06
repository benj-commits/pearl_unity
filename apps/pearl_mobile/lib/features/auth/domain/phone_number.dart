/// E.164 normalisation helper. Country calling code is required; local trunk
/// prefixes must be removed by the user before submission.
class PhoneNumber {
  static String? normalise(String input) {
    final value = input.trim().replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(value)) return null;
    return value;
  }
}
