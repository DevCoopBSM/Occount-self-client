/// 키오스크 화면에 띄우는 QR 로그인 세션.
/// 사용자가 폰으로 [qrUrl]에 접속해 로그인·승인하면 키오스크가 토큰을 받는다.
class QrLoginSession {
  /// QR이 가리키는 웹 주소. 필요하면 --dart-define=QR_LOGIN_URL=... 로 바꾼다.
  static const String webLoginUrl = String.fromEnvironment(
    'QR_LOGIN_URL',
    defaultValue: 'https://app.devcoop.kr/',
  );

  final String sessionId;
  final DateTime expiresAt;

  QrLoginSession({
    required this.sessionId,
    required this.expiresAt,
  });

  factory QrLoginSession.fromJson(Map<String, dynamic> json) {
    return QrLoginSession(
      sessionId: json['sessionId'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'sessionId': sessionId,
      'expiresAt': expiresAt.toUtc().toIso8601String(),
    };
  }

  /// 예: https://app.devcoop.kr/?session=<sessionId>
  String get qrUrl => Uri.parse(webLoginUrl)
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
