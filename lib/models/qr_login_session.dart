/// 키오스크 화면에 띄우는 QR 로그인 세션.
/// 사용자가 폰으로 [qrUrl]에 접속해 로그인·승인하면 키오스크가 토큰을 받는다.
class QrLoginSession {
  final String sessionId;
  final String qrUrl;
  final DateTime expiresAt;

  QrLoginSession({
    required this.sessionId,
    required this.qrUrl,
    required this.expiresAt,
  });

  /// 서버 응답은 snake_case다: { "session_id", "qr_url", "expires_at" }
  factory QrLoginSession.fromJson(Map<String, dynamic> json) {
    return QrLoginSession(
      sessionId: json['session_id'] as String,
      qrUrl: json['qr_url'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'session_id': sessionId,
      'qr_url': qrUrl,
      'expires_at': expiresAt.toUtc().toIso8601String(),
    };
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

enum QrLoginStatus { pending, approved, expired }

class QrLoginPollResult {
  final QrLoginStatus status;

  /// [status]가 approved일 때만 채워진다.
  final String? token;

  const QrLoginPollResult({required this.status, this.token});
}
