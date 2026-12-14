/// 키오스크 화면에 띄우는 QR 로그인 세션 (POST /auth/kiosk/qr-sessions 응답).
/// 사용자가 폰으로 [qrUrl]에 접속해 로그인·승인하면 키오스크가 토큰을 받는다.
class QrLoginSession {
  /// QR이 가리키는 폰 웹 주소. 필요하면 --dart-define=QR_LOGIN_URL=... 로 바꾼다.
  static const String webLoginUrl = String.fromEnvironment(
    'QR_LOGIN_URL',
    defaultValue: 'https://app.devcoop.kr/kiosk-login',
  );

  final String sessionId;

  /// 상태 조회 시 X-Kiosk-Redemption-Secret 헤더로만 보낸다. QR·URL·로그에 넣지 않는다.
  final String redemptionSecret;

  /// 서버가 내려준 승인 페이지 주소. QR에는 [webLoginUrl] 기반의 [qrData]를 그린다.
  final String qrUrl;

  final DateTime expiresAt;

  QrLoginSession({
    required this.sessionId,
    required this.redemptionSecret,
    required this.qrUrl,
    required this.expiresAt,
  });

  factory QrLoginSession.fromJson(Map<String, dynamic> json) {
    return QrLoginSession(
      sessionId: json['session_id'] as String,
      redemptionSecret: json['redemption_secret'] as String,
      qrUrl: json['qr_url'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'session_id': sessionId,
      'redemption_secret': redemptionSecret,
      'qr_url': qrUrl,
      'expires_at': expiresAt.toUtc().toIso8601String(),
    };
  }

  /// QR에 그릴 주소. 예: https://app.devcoop.kr/kiosk-login?session=<sessionId>
  String get qrData => Uri.parse(webLoginUrl)
      .replace(queryParameters: {'session': sessionId}).toString();

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

enum QrLoginStatus { pending, approved, expired }

class QrLoginPollResult {
  final QrLoginStatus status;

  /// [status]가 approved일 때만 채워진다.
  final String? token;

  const QrLoginPollResult({required this.status, this.token});
}
