import 'dart:convert';
import 'package:crypto/crypto.dart';

class OdSecurityService {
  // Institutional department secret key for cryptographic HMAC-SHA256 signature
  static const String _secretKey = 'SRM_CSE_DEPT_HOD_SECURE_KEY_2026_OD_SYNC';

  /// Generates an authentic cryptographically signed QR payload for an approved OD pass.
  /// Format: `SRMOD-V2|<id>|<rollNumber>|<studentName>|<startDate>|<endDate>|SANCTIONED_BY_HOD_CSE|<timestamp>|<signature>`
  static String generateSignedQrPayload({
    required String passId,
    required String rollNumber,
    required String studentName,
    required DateTime startDate,
    required DateTime endDate,
    DateTime? actionTime,
  }) {
    final pid = passId.trim();
    final roll = rollNumber.trim().toUpperCase();
    final name = studentName.trim();
    final startStr = startDate.toIso8601String().substring(0, 10);
    final endStr = endDate.toIso8601String().substring(0, 10);
    final timestamp = (actionTime ?? DateTime.now()).millisecondsSinceEpoch;

    final dataToSign = '$pid|$roll|$name|$startStr|$endStr|SANCTIONED_BY_HOD_CSE|$timestamp';
    final hmac = Hmac(sha256, utf8.encode(_secretKey));
    final digest = hmac.convert(utf8.encode(dataToSign));
    final signature = digest.toString().substring(0, 16);

    return 'SRMOD-V2|$dataToSign|$signature';
  }

  /// Verifies the cryptographic HMAC signature of a V2 payload
  static bool verifySignature(List<String> parts) {
    if (parts.length != 9) return false;
    final signature = parts[8].trim();
    final dataToSign = parts.sublist(1, 8).join('|');

    final hmac = Hmac(sha256, utf8.encode(_secretKey));
    final digest = hmac.convert(utf8.encode(dataToSign));
    final expectedSignature = digest.toString().substring(0, 16);

    return signature.toLowerCase() == expectedSignature.toLowerCase();
  }
}
