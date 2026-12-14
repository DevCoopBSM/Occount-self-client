import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_client.dart';
import '../api/api_endpoints.dart';
import '../exception/api_exception.dart';
import '../models/auth_response.dart';
import '../models/qr_login_session.dart';
import '../models/user_info.dart';

class AuthService {
  final ApiClient _apiClient;
  final Logger _logger = Logger('AuthService');

  AuthService(this._apiClient);

  /// 명세서 로그인 흐름 (3단계):
  /// 1. POST /auth/kiosk/login → 201 응답 헤더에서 KIOSK_TOKEN 추출
  /// 2. GET /users/pre-order-info → 사용자 이름 조회
  /// 3. GET /wallet/point → 현재 포인트 조회
  ///
  /// 요청 필드명 변경: userCode → userBarcode

  Future<String> requestLoginToken(String userBarcode, String userPin) async {
    try {
      return await _apiClient.postForHeader(
        ApiEndpoints.login,
        {
          'user_barcode': userBarcode,
          'user_pin': userPin,
        },
      );
    } catch (e) {
      _logger.severe('❌ 로그인 토큰 요청 실패: ${e.runtimeType}');
      if (e is ApiException) {
        rethrow;
      }
      throw ApiException.fromErrorCode(ApiErrorCode.serverError);
    }
  }

  /// QR 로그인 세션 발급 — 키오스크 화면에 띄울 QR 정보를 받는다.
  Future<QrLoginSession> createQrLoginSession() async {
    return _apiClient.post(
      ApiEndpoints.createQrLoginSession,
      null,
      (json) => QrLoginSession.fromJson(json as Map<String, dynamic>),
      requiresAuth: false,
      includeKioskId: true,
      successStatusCodes: const [200, 201],
    );
  }

  /// QR 로그인 세션 상태 조회.
  /// 승인되면 일반 로그인과 같이 Authorization 헤더로 토큰이 내려온다.
  Future<QrLoginPollResult> pollQrLoginSession(QrLoginSession session) async {
    final request = http.Request(
      'GET',
      Uri.parse(
        '${_apiClient.apiConfig.API_HOST}'
        '${ApiEndpoints.getQrLoginSession(session.sessionId)}',
      ),
    );
    request.headers['X-Kiosk-Redemption-Secret'] = session.redemptionSecret;
    final streamed = await _apiClient.send(
      request,
      requiresAuth: false,
      includeKioskId: true,
    );
    final response = await http.Response.fromStream(streamed);

    // 세션이 사라졌거나 만료된 경우 — 새 QR을 발급받도록 expired로 취급
    if (response.statusCode == 404 || response.statusCode == 410) {
      return const QrLoginPollResult(status: QrLoginStatus.expired);
    }

    if (response.statusCode != 200) {
      _logger.warning('❌ QR 로그인 상태 조회 실패: ${response.statusCode}');
      throw ApiException.fromErrorCode(ApiErrorCode.serverError);
    }

    final body = json.decode(utf8.decode(response.bodyBytes));
    final status = (body['status'] as String?)?.toUpperCase();

    switch (status) {
      case 'APPROVED':
        final authHeader = response.headers['authorization'];
        if (authHeader == null || !authHeader.startsWith('Bearer ')) {
          _logger.severe('❌ QR 승인 응답에 Authorization 헤더 없음');
          throw ApiException.fromErrorCode(ApiErrorCode.invalidToken);
        }
        return QrLoginPollResult(
          status: QrLoginStatus.approved,
          token: authHeader.substring('Bearer '.length),
        );
      case 'EXPIRED':
        return const QrLoginPollResult(status: QrLoginStatus.expired);
      default:
        return const QrLoginPollResult(status: QrLoginStatus.pending);
    }
  }

  Future<void> persistAccessToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accessToken', token);
    _logger.info('🔑 토큰 저장 완료');
  }

  /// Step 1만 수행 — 토큰 획득 후 즉시 반환
  /// UI에서 빠른 화면 전환을 위해 사용자 정보 조회를 분리
  Future<String> loginForToken(String userBarcode, String userPin) async {
    try {
      final token = await requestLoginToken(userBarcode, userPin);
      await persistAccessToken(token);
      return token;
    } catch (e) {
      _logger.severe('❌ 로그인(토큰 획득) 실패: ${e.runtimeType}');
      if (e is ApiException) {
        rethrow;
      }
      throw ApiException.fromErrorCode(ApiErrorCode.serverError);
    }
  }

  /// Step 2 & 3 — 토큰 획득 후 백그라운드에서 사용자 정보 조회
  Future<UserInfo> fetchUserInfo(String userBarcode) async {
    try {
      _logger.info('📋 사용자 정보 조회 시작');

      // Step 2: 사용자 이름 조회
      final username = await _apiClient.get(
        ApiEndpoints.preOrderInfo,
        (json) => json['username'] as String,
        requiresAuth: true,
      );

      // Step 3: 현재 포인트 조회
      final point = await _apiClient.get(
        ApiEndpoints.getPoint,
        (json) => json['point'] as int,
        requiresAuth: true,
      );

      _logger.info('✅ 사용자 정보 조회 완료: $username, $point points');

      return UserInfo(
        userCode: userBarcode,
        userName: username,
        userNumber: '',
        userPoint: point,
      );
    } catch (e) {
      _logger.severe('❌ 사용자 정보 조회 실패 (타입: ${e.runtimeType}): $e');
      if (e is ApiException) {
        rethrow;
      }
      throw ApiException.fromErrorCode(ApiErrorCode.serverError);
    }
  }

  /// 전체 로그인 (토큰 + 사용자 정보) — 하위 호환용
  Future<AuthResponse> login(String userBarcode, String userPin) async {
    final token = await loginForToken(userBarcode, userPin);
    final userInfo = await fetchUserInfo(userBarcode);

    final response = AuthResponse(
      token: token,
      userInfo: userInfo,
    );

    _logger.info(
        '✅ 로그인 전체 성공: ${response.userInfo.userName} (포인트: ${response.userInfo.userPoint})');
    return response;
  }

  /// 현재 로그인된 사용자의 포인트 조회
  /// GET /wallet/point (path param 없음, 토큰 기반)
  Future<int?> getPoint() async {
    try {
      _logger.info('💰 포인트 조회 시작');
      final point = await _apiClient.get(
        ApiEndpoints.getPoint,
        (json) => json['point'] as int,
        requiresAuth: true,
      );
      return point;
    } catch (e) {
      _logger.severe('❌ 포인트 조회 실패: $e');
      throw ApiException(
        code: ApiErrorCode.fetchPointFailed,
        message: '포인트 조회에 실패했습니다',
        status: '500',
      );
    }
  }
}
