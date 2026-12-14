/// 키오스크 화면에 띄우는 QR 로그인 세션.
/// 사용자가 폰으로 [qrUrl]에 접속해 로그인·승인하면 키오스크가 토큰을 받는다.
class QrLoginSession {
  final String sessionId;
  final String redemptionSecret;
  final String qrUrl;
  final DateTime expiresAt;

  QrLoginSession({
    required this.sessionId,
    required this.redemptionSecret,
    required this.qrUrl,
    required this.expiresAt,
  });

  /// The redemption secret is kept only in memory, never in the displayed QR.
  factory QrLoginSession.fromJson(Map<String, dynamic> json) {
    final secret = json['redemption_secret'];
    if (secret is! String || secret.isEmpty) {
      throw const FormatException('Missing QR redemption secret');
    }
    return QrLoginSession(
      sessionId: json['session_id'] as String,
      redemptionSecret: secret,
      qrUrl: json['qr_url'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String).toLocal(),
    );
  }

  /// Public session metadata only; the polling credential must not be serialized.
  Map<String, dynamic> toJson() => {
        'session_id': sessionId,
        'qr_url': qrUrl,
        'expires_at': expiresAt.toUtc().toIso8601String(),
      };

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

enum QrLoginStatus { pending, approved, expired }

class QrLoginPollResult {
  final QrLoginStatus status;

  /// [status]가 approved일 때만 채워진다.
  final String? token;

  const QrLoginPollResult({required this.status, this.token});
}
