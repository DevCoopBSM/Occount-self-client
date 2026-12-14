import 'package:flutter_test/flutter_test.dart';

import 'package:occount_self/models/qr_login_session.dart';

void main() {
  test('QR 세션 발급 응답의 snake_case 필드를 읽는다', () {
    final session = QrLoginSession.fromJson({
      'session_id': 'abc123',
      'qr_url': 'https://occount.bsm-aripay.kr/kiosk-login?session=abc123',
      'expires_at': '2026-12-13T14:28:40Z',
    });

    expect(session.sessionId, 'abc123');
    expect(session.qrUrl, 'https://occount.bsm-aripay.kr/kiosk-login?session=abc123');
    expect(session.expiresAt.toUtc(), DateTime.utc(2026, 12, 13, 14, 28, 40));
  });

  test('toJson은 fromJson과 같은 키를 쓴다', () {
    final session = QrLoginSession(
      sessionId: 'abc123',
      qrUrl: 'https://example.com/kiosk-login?session=abc123',
      expiresAt: DateTime.utc(2026, 12, 13, 14, 28, 40),
    );

    final restored = QrLoginSession.fromJson(session.toJson());

    expect(restored.sessionId, session.sessionId);
    expect(restored.qrUrl, session.qrUrl);
    expect(restored.expiresAt.toUtc(), session.expiresAt);
  });
}
