import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:occount_self/api/api_client.dart';
import 'package:occount_self/api/api_config.dart';
import 'package:occount_self/models/qr_login_session.dart';
import 'package:occount_self/services/auth_service.dart';
import 'package:occount_self/services/kiosk_config_service.dart';

class _Config extends ApiConfig {
  @override
  String get API_HOST => 'https://example.test/api/v3';
}

class _Kiosk extends KioskConfigService {
  @override
  Future<String?> getKioskId() async => 'test-kiosk';
}

void main() {
  test('exchange a QR session without exposing its poll credential in URLs', () async {
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        return http.Response('{"session_id":"sid","qr_url":"https://example.test/login?session=sid","redemption_secret":"private-value","expires_at":"2030-01-01T00:00:00Z"}', 201);
      }
      expect(request.url.toString(), 'https://example.test/api/v3/auth/kiosk/qr-sessions/sid');
      if (request.headers['X-Kiosk-Id'] != 'test-kiosk' || request.headers['X-Kiosk-Redemption-Secret'] != 'private-value') {
        return http.Response('{}', 400);
      }
      return http.Response('{"status":"APPROVED"}', 200, headers: {'authorization': 'Bearer test-token'});
    });
    final auth = AuthService(ApiClient(client: client, apiConfig: _Config(), kioskConfigService: _Kiosk()));
    final session = await auth.createQrLoginSession();
    expect(session.qrUrl, 'https://example.test/login?session=sid');
    final result = await auth.pollQrLoginSession(session);
    expect(result.status, QrLoginStatus.approved);
    expect(result.token, 'test-token');
  });
}
