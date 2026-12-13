import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:logging/logging.dart';
import '../services/auth_service.dart';
import '../services/kiosk_config_service.dart';
import '../services/item_service.dart';
import '../exception/api_exception.dart';
import '../models/user_info.dart';
import '../models/login_result.dart';
import '../models/cart_item.dart';
import '../main.dart';
import '../ui/components/session_expired_dialog.dart';

class _PrefetchedLoginResult {
  const _PrefetchedLoginResult({
    required this.success,
    this.token,
    this.message,
    this.errorCode,
  });

  final bool success;
  final String? token;
  final String? message;
  final String? errorCode;
}

class AuthProvider with ChangeNotifier {
  final AuthService _authService;
  final KioskConfigService _kioskConfigService;
  final ItemService _itemService;
  final Logger _logger = Logger('AuthProvider');
  bool _isLoading = false;
  bool _memberLookupFailed = false;
  int _memberSession = 0;
  String? _error;
  bool _isLoggedIn = false;
  bool _isGuestMode = false;
  bool _isGuestCheckoutOnlyEnabled = false;
  bool _memberOnly = true;
  final List<CartItem> _cartItems = [];

  final UserInfo _emptyUserInfo = UserInfo(
    userCode: '',
    userName: '',
    userNumber: '',
    userPoint: 0,
  );

  UserInfo _userInfo = UserInfo(
    userCode: '',
    userName: '',
    userNumber: '',
    userPoint: 0,
  );

  final UserInfo _guestUserInfo = UserInfo(
    userCode: 'GUEST',
    userName: '게스트',
    userNumber: '',
    userPoint: 0,
  );

  static const int sessionTimeoutSeconds = 300;
  Timer? _sessionTimer;
  bool _isSessionExpired = false;
  String? _prefetchedLoginKey;
  Future<_PrefetchedLoginResult>? _prefetchedLoginFuture;
  _PrefetchedLoginResult? _prefetchedLoginResult;

  AuthProvider(this._authService, this._kioskConfigService, this._itemService) {
    _initialize();
  }

  bool get isSessionExpired => _isSessionExpired;

  bool get isLoading => _isLoading;
  bool get memberLookupFailed => _memberLookupFailed;
  String? get error => _error;
  UserInfo get userInfo => _userInfo;
  bool get isLoggedIn => _isLoggedIn;
  bool get isGuestMode => _isGuestMode;
  bool get memberOnly => _memberOnly;
  bool get isGuestCheckoutOnlyEnabled =>
      !_memberOnly && _isGuestCheckoutOnlyEnabled;
  List<CartItem> get cartItems => _cartItems;

  Future<void> _initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      _memberOnly = await _kioskConfigService.isMemberOnly();
      final enabled = await _kioskConfigService.isGuestModeEnabled();
      _isGuestCheckoutOnlyEnabled = enabled;

      if (isGuestCheckoutOnlyEnabled) {
        _activateGuestMode(notify: false);
      } else {
        _userInfo = _emptyUserInfo;
      }
    } catch (e) {
      _logger.severe('❌ 초기 게스트 모드 설정 로드 실패: $e');
      _isGuestCheckoutOnlyEnabled = false;
      _userInfo = _emptyUserInfo;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _activateGuestMode({bool notify = true}) {
    if (_memberOnly) return;
    _cancelSessionTimer();
    _isGuestMode = true;
    _isLoggedIn = false;
    _isSessionExpired = false;
    _error = null;
    _userInfo = _guestUserInfo;

    if (notify) {
      notifyListeners();
    }
  }

  Future<LoginResult> login(String codeNumber, String pin) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      final loginKey = _buildPrefetchKey(codeNumber, pin);
      final prefetchedFuture =
          _prefetchedLoginKey == loginKey ? _prefetchedLoginFuture : null;
      final prefetchedResult =
          _prefetchedLoginKey == loginKey ? _prefetchedLoginResult : null;

      final tokenResult = prefetchedResult ??
          (prefetchedFuture != null
              ? await prefetchedFuture
              : await _requestLoginToken(codeNumber, pin));

      _resetPrefetchedLogin();

      if (!tokenResult.success || tokenResult.token == null) {
        _isLoading = false;
        _error = tokenResult.message ?? '로그인에 실패했습니다';

        if (tokenResult.errorCode == 'DEFAULT_PIN_IN_USE') {
          _error = tokenResult.errorCode;
        }

        notifyListeners();
        return LoginResult(
            success: false, message: tokenResult.message ?? _error);
      }

      await _completeLogin(tokenResult.token!, codeNumber);

      return LoginResult(success: true);
    } catch (e) {
      _resetPrefetchedLogin();
      _isLoading = false;
      _logger.severe('❌ 로그인 실패: ${e.runtimeType}');

      if (e is ApiException) {
        _logger.severe('❌ ApiException - code: ${e.code.code}');

        if (e.code.code == 'DEFAULT_PIN_IN_USE') {
          // code.code로 정확한 에러 코드 비교
          _error = e.code.code; // 원본 에러 코드 저장
          notifyListeners();
          return LoginResult(
            success: false,
            message: e.message,
            redirectUrl: null,
          );
        }

        _error = e.message;
        notifyListeners();
        return LoginResult(success: false, message: e.message);
      }

      _error = '네트워크 오류가 발생했습니다';
      notifyListeners();
      return LoginResult(success: false, message: _error);
    }
  }

  /// 토큰 저장 후 로그인 상태로 전환하고, 이름·포인트는 백그라운드에서 불러온다.
  Future<void> _completeLogin(String token, String userCode) async {
    await _authService.persistAccessToken(token);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userCode', userCode);

    _isGuestMode = false;
    _error = null;
    _memberSession++;
    _memberLookupFailed = false;
    _userInfo = UserInfo(
      userCode: userCode,
      userName: '',
      userNumber: '',
      userPoint: 0,
    );
    _isLoggedIn = true;
    _isLoading = false;
    _startSessionTimer();
    notifyListeners();

    _loadUserInfoInBackground(userCode);
  }

  /// QR(폰 승인)로 받은 토큰으로 로그인. 학생증 바코드가 없으므로 식별자로 [qrUserCode]를 쓴다.
  static const String qrUserCode = 'QR';

  Future<void> loginWithToken(String token) async {
    _resetPrefetchedLogin();
    await _completeLogin(token, qrUserCode);
  }

  void prefetchLogin(String codeNumber, String pin) {
    if (pin.length < 4 || pin.length > 6) {
      _resetPrefetchedLogin();
      return;
    }

    final loginKey = _buildPrefetchKey(codeNumber, pin);
    if (_prefetchedLoginKey == loginKey &&
        (_prefetchedLoginFuture != null || _prefetchedLoginResult != null)) {
      return;
    }

    _prefetchedLoginKey = loginKey;
    _prefetchedLoginResult = null;

    final future = _requestLoginToken(codeNumber, pin);
    _prefetchedLoginFuture = future;

    future.then((result) {
      if (_prefetchedLoginKey == loginKey) {
        _prefetchedLoginResult = result;
      }

      if (identical(_prefetchedLoginFuture, future)) {
        _prefetchedLoginFuture = null;
      }
    });
  }

  void clearPrefetchedLogin() {
    _resetPrefetchedLogin();
  }

  String _buildPrefetchKey(String codeNumber, String pin) {
    return '$codeNumber::$pin';
  }

  Future<_PrefetchedLoginResult> _requestLoginToken(
    String codeNumber,
    String pin,
  ) async {
    try {
      final token = await _authService.requestLoginToken(codeNumber, pin);
      return _PrefetchedLoginResult(success: true, token: token);
    } catch (e) {
      _logger.severe('❌ 로그인 토큰 사전 요청 실패: ${e.runtimeType}');

      if (e is ApiException) {
        return _PrefetchedLoginResult(
          success: false,
          message: e.message,
          errorCode: e.code.code,
        );
      }

      return const _PrefetchedLoginResult(
        success: false,
        message: '네트워크 오류가 발생했습니다',
      );
    }
  }

  void _resetPrefetchedLogin() {
    _prefetchedLoginKey = null;
    _prefetchedLoginFuture = null;
    _prefetchedLoginResult = null;
  }

  Future<void> retryMemberLookup() async {
    if (!_memberLookupFailed || !_isLoggedIn || _isGuestMode) return;
    _memberLookupFailed = false;
    notifyListeners();
    await _loadUserInfoInBackground(_userInfo.userCode);
  }

  /// 백그라운드에서 사용자 이름과 포인트를 비동기 로드
  Future<void> _loadUserInfoInBackground(String userBarcode) async {
    final session = _memberSession;
    bool current() => _isLoggedIn && !_isGuestMode && session == _memberSession;
    try {
      final userInfo = await _authService.fetchUserInfo(userBarcode);
      if (!current()) return;
      if (userInfo.userName.trim().isEmpty) throw StateError('회원 이름 누락');

      // SharedPreferences에도 저장
      final prefs = await SharedPreferences.getInstance();
      if (!current()) return;
      await prefs.setString('userName', userInfo.userName);
      if (!current()) return;
      await prefs.setInt('userPoint', userInfo.userPoint);

      if (!current()) return;
      _userInfo = userInfo;
      notifyListeners();

      _logger.info('✅ 백그라운드 사용자 정보 로드 완료: ${userInfo.userName}');
    } catch (e) {
      if (!current()) return;
      _memberLookupFailed = true;
      notifyListeners();
      _logger.severe('❌ 백그라운드 사용자 정보 로드 실패: $e');
    }
  }

  void _startSessionTimer() {
    _cancelSessionTimer();
    _isSessionExpired = false;
    _sessionTimer = Timer(const Duration(seconds: sessionTimeoutSeconds), () {
      _logger.info('[AUTH] 세션 타이머 만료 ($sessionTimeoutSeconds초)');
      _isSessionExpired = true;
      _showSessionExpiredDialog();
    });
  }

  void pauseSessionTimer() {
    _cancelSessionTimer();
  }

  void _cancelSessionTimer() {
    _sessionTimer?.cancel();
    _sessionTimer = null;
  }

  void _showSessionExpiredDialog() {
    final context = globalNavigatorKey.currentContext;
    if (context == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SessionExpiredDialog(
        onConfirm: () async {
          Navigator.of(dialogContext).pop();
          await logout();
          globalNavigatorKey.currentState
              ?.pushNamedAndRemoveUntil('/', (route) => false);
        },
      ),
    );
  }

  void updateUserPoint(int newPoint) {
    _userInfo = UserInfo(
      userCode: _userInfo.userCode,
      userName: _userInfo.userName,
      userNumber: _userInfo.userNumber,
      userPoint: newPoint,
    );
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      _cancelSessionTimer();
      final prefs = await SharedPreferences.getInstance();

      // 키오스크 ID는 보존하고 인증 관련 데이터만 선택적으로 삭제
      final kioskId = prefs.getString('kiosk_id');

      // 인증 관련 키들만 삭제 (키오스크 ID는 보존)
      await prefs.remove('accessToken');
      await prefs.remove('userCode');
      await prefs.remove('userName');
      await prefs.remove('userPoint');
      await prefs.remove('userNumber');

      _logger.info('🏪 [AUTH] 로그아웃 완료 - 키오스크 ID 보존: ${kioskId ?? "NULL"}');
      resetState();
    } catch (e) {
      _logger.severe('Error during logout: $e');
    }
  }

  Future<void> returnToLanding() async {
    try {
      _cancelSessionTimer();
      final prefs = await SharedPreferences.getInstance();

      await prefs.remove('accessToken');
      await prefs.remove('userCode');
      await prefs.remove('userName');
      await prefs.remove('userPoint');
      await prefs.remove('userNumber');

      _isLoading = false;
      _error = null;
      _isLoggedIn = false;
      _isSessionExpired = false;
      _cartItems.clear();

      if (isGuestCheckoutOnlyEnabled) {
        _isGuestMode = true;
        _userInfo = _guestUserInfo;
      } else {
        _isGuestMode = false;
        _userInfo = _emptyUserInfo;
      }
      notifyListeners();
    } catch (e) {
      _logger.severe('Error while returning to landing: $e');
    }
  }

  // validatePin() 제거 — 명세서에서 해당 엔드포인트 삭제됨

  Future<void> updatePoint() async {
    try {
      // 명세서 변경: getPoint()는 path param 없음 (토큰 기반)
      final updatedPoint = await _authService.getPoint();
      if (updatedPoint != null) {
        _userInfo = UserInfo(
          userCode: _userInfo.userCode,
          userName: _userInfo.userName,
          userNumber: _userInfo.userNumber,
          userPoint: updatedPoint,
        );
        notifyListeners();
      }
    } catch (e) {
      _logger.severe('포인트 업데이트 실패: $e');
      rethrow;
    }
  }

  Future<void> fetchUserPoints(String userCode) async {
    // API 호출 등을 통해 포인트 정보를 가져오는 로직
    // _points = await _userService.getUserPoints(userCode);
    notifyListeners();
  }

  void addToCart(CartItem item) {
    _cartItems.add(item);
    notifyListeners();
  }

  void removeFromCart(CartItem item) {
    _cartItems.remove(item);
    _itemService.removeItemFromCache(item.itemCode);
    notifyListeners();
  }

  void clearCart() {
    _cartItems.clear();
    _itemService.clearItemCache();
    notifyListeners();
  }

  void resetState() {
    _cancelSessionTimer();
    _resetPrefetchedLogin();
    _isLoading = false;
    _error = null;
    _isLoggedIn = false;
    _isSessionExpired = false;
    _cartItems.clear();
    _itemService.clearItemCache();

    if (isGuestCheckoutOnlyEnabled) {
      _isGuestMode = true;
      _userInfo = _guestUserInfo;
    } else {
      _isGuestMode = false;
      _userInfo = _emptyUserInfo;
    }

    notifyListeners();
  }

  void enableGuestMode() {
    _activateGuestMode();
  }

  /// 비회원 → 회원(학생증 로그인) 화면으로 전환. 키오스크 기본 모드 설정과 무관하게 동작한다.
  void switchToMemberMode() {
    _cancelSessionTimer();
    _resetPrefetchedLogin();
    _isGuestMode = false;
    _isLoggedIn = false;
    _isSessionExpired = false;
    _error = null;
    _cartItems.clear();
    _itemService.clearItemCache();
    _userInfo = _emptyUserInfo;
    notifyListeners();
  }

  void applyMemberOnly(bool enabled) {
    _memberOnly = enabled;
    if (enabled && _isGuestMode) {
      switchToMemberMode();
    } else {
      notifyListeners();
    }
  }

  void setGuestCheckoutOnlyEnabled(bool enabled) {
    _isGuestCheckoutOnlyEnabled = enabled;

    if (enabled) {
      _activateGuestMode();
      return;
    }

    resetState();
  }

  void increaseQuantity(int itemId) {
    final index = _cartItems.indexWhere((item) => item.itemId == itemId);
    if (index != -1) {
      _cartItems[index].quantity++;
      notifyListeners();
    }
  }

  void decreaseQuantity(int itemId) {
    final index = _cartItems.indexWhere((item) => item.itemId == itemId);
    if (index != -1) {
      if (_cartItems[index].quantity > 1) {
        _cartItems[index].quantity--;
      } else {
        final itemCode = _cartItems[index].itemCode;
        _cartItems.removeAt(index);
        _itemService.removeItemFromCache(itemCode);
      }
      notifyListeners();
    }
  }
}
