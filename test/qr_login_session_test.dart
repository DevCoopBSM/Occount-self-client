import 'package:flutter_test/flutter_test.dart';

import 'package:occount_self/models/qr_login_session.dart';

void main() {
  test('QR 세션 발급 응답의 snake_case 필드를 읽는다', () {
    final session = QrLoginSession.fromJson({
      'session_id': 'abc123',
      'redemption_secret': 'poll-only',
      'qr_url': 'https://occount.bsm-aripay.kr/kiosk-login?session=abc123',
      'expires_at': '2026-12-13T14:28:40Z',
    });

    expect(session.sessionId, 'abc123');
    expect(session.redemptionSecret, 'poll-only');
    expect(session.qrUrl, 'https://occount.bsm-aripay.kr/kiosk-login?session=abc123');
    expect(session.expiresAt.toUtc(), DateTime.utc(2026, 12, 13, 14, 28, 40));
    expect(session.toJson(), {
      'session_id': 'abc123',
      'qr_url': session.qrUrl,
      'expires_at': '2026-12-13T14:28:40.000Z',
    });
  });

  test('비밀값 없는 이전 응답으로 폴링을 시작하지 않는다', () {
    expect(() => QrLoginSession.fromJson({
      'session_id': 'abc123',
      'qr_url': 'https://example.com/kiosk-login?session=abc123',
      'expires_at': '2026-12-13T14:28:40Z',
    }), throwsFormatException);
  });
}
