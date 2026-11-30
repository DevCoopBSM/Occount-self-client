import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import '../api/api_client.dart';
import '../api/api_endpoints.dart';
import '../models/item_response.dart';
import '../models/order_status_response.dart';
import '../models/payment_response.dart';
import '../exception/payment_exception.dart';
import '../exception/api_exception.dart';
import '../models/order_request.dart';
import '../models/cart_item.dart';
import 'kiosk_config_service.dart';

class PaymentService {
  static const Duration orderStatusStreamTimeout = Duration(seconds: 35);

  final ApiClient _apiClient;
  final KioskConfigService _kioskConfigService;
  final Logger _logger = Logger('PaymentService');
  List<ItemResponse>? _cachedItems;

  PaymentService(this._apiClient, this._kioskConfigService);

  Future<ItemResponse> getItemByCode(String itemCode) async {
    try {
      // 명세서 변경: path param 방식, /items/{barcode}
      final response = await _apiClient.get(
        '${ApiEndpoints.getItems}/$itemCode',
        (json) {
          final item = ItemResponse.fromJson(json as Map<String, dynamic>);
          return item;
        },
        // 명세서: /items/** 인증 불필요
        requiresAuth: false,
      );

      return response;
    } catch (e) {
      _logger.severe('❌ 상품 조회 실패: $e');
      throw PaymentException(
        code: 'ITEM_NOT_FOUND',
        message: '상품을 찾을 수 없습니다.',
        status: 404,
      );
    }
  }

  Future<List<ItemResponse>> getNonBarcodeItems() async {
    if (_cachedItems != null) {
      return _cachedItems!;
    }

    try {
      // 명세서 변경: 응답이 { "items": [...] } 래핑 구조
      final response = await _apiClient.get(
        ApiEndpoints.getNonBarcodeItems,
        (json) => (json['items'] as List)
            .map((item) => ItemResponse.fromJson(item as Map<String, dynamic>))
            .toList(),
        requiresAuth: false,
      );
      _cachedItems = response;
      return response;
    } catch (e) {
      _logger.severe('바코드 없는 상품 목록 조회 실패: $e');
      throw PaymentException(
        code: 'FETCH_ITEMS_FAILED',
        message: '상품 목록을 가져오는데 실패했습니다.',
        status: 500,
      );
    }
  }

  Future<OrderStatusResponse> createOrder({
    required List<CartItem> items,
    bool isGuestMode = false,
  }) async {
    try {
      _logger.info('💰 주문 생성 API 요청 시작');
      final kioskId = await _kioskConfigService.getKioskId();
      if (kioskId == null || kioskId.isEmpty) {
        throw PaymentException(
          code: 'KIOSK_ID_MISSING',
          message: '키오스크 ID가 설정되지 않았습니다.',
          status: 400,
        );
      }

      // 주문 생성
      final orderRequest = OrderRequest(
        items: items
            .map((item) => OrderItem(
                  itemId: item.itemId,
                  quantity: item.quantity,
                ))
            .toList(),
      );

      _logger.info('📤 [ORDER API] 게스트 모드: $isGuestMode, 상품 개수: ${items.length}');

      final response = await _apiClient.post<OrderStatusResponse>(
        ApiEndpoints.createOrder,
        orderRequest.toJson(),
        (json) => OrderStatusResponse.fromJson(json as Map<String, dynamic>),
        requiresAuth: !isGuestMode,
        includeKioskId: true,
        successStatusCodes: const [202],
      );

      _logger.info(
          '✅ [ORDER API] 생성 완료 - orderId: ${response.orderId}, status: ${response.status}');
      return response;
    } catch (e) {
      _logger.severe('❌ 주문 생성 실패: ${e.runtimeType}');
      if (e is ApiException) {
        _logger.severe('❌ [ApiException] 코드: ${e.code.code}');
      }

      if (e is ApiException) rethrow;
      if (e is PaymentException) rethrow;

      throw ApiException.fromErrorCode(
        ApiErrorCode.serverError,
        '주문 처리 중 오류가 발생했습니다',
      );
    }
  }

  Future<OrderStatusResponse> getOrderStatus(
    String orderId, {
    required bool isGuestMode,
    String? guestOrderToken,
  }) async {
    try {
      return await _apiClient.get<OrderStatusResponse>(
        ApiEndpoints.getOrderStatus(orderId),
        (json) => OrderStatusResponse.fromJson(json as Map<String, dynamic>),
        requiresAuth: !isGuestMode,
        extraHeaders: {
          if (isGuestMode && guestOrderToken != null)
            'X-Order-Token': guestOrderToken,
        },
      );
    } catch (e) {
      _logger.severe('❌ 주문 상태 조회 실패: $e');
      rethrow;
    }
  }

  /// config에 따라 SSE 또는 폴링으로 주문 상태를 구독한다.
  Stream<OrderStatusResponse> watchOrderStatus(
    String orderId, {
    required bool isGuestMode,
    String? guestOrderToken,
    bool pollingOnly = false,
    Duration timeout = orderStatusStreamTimeout,
  }) async* {
    final isSse = !pollingOnly && await _kioskConfigService.isSseModeEnabled();
    if (isSse) {
      try {
        await for (final status in _watchOrderStatusViaSse(
          orderId,
          isGuestMode: isGuestMode,
          guestOrderToken: guestOrderToken,
          timeout: timeout,
        )) {
          yield status;
        }
        return;
      } catch (e) {
        _logger.warning('SSE stopped; polling order $orderId (${e.runtimeType})');
      }
    }
    yield* _watchOrderStatusViaPolling(
      orderId,
      isGuestMode: isGuestMode,
      guestOrderToken: guestOrderToken,
      timeout: timeout,
    );
  }

  Stream<OrderStatusResponse> _watchOrderStatusViaPolling(
    String orderId, {
    required bool isGuestMode,
    required String? guestOrderToken,
    required Duration timeout,
  }) async* {
    const pollInterval = Duration(milliseconds: 500);
    final deadline = DateTime.now().add(timeout);
    final pollStopwatch = Stopwatch()..start();

    while (true) {
      final status = await getOrderStatus(
        orderId,
        isGuestMode: isGuestMode,
        guestOrderToken: guestOrderToken,
      );
      pollStopwatch.stop();
      _logger.info(
        '⏱️ [POLL] 상태 수신 - orderId: $orderId, status: ${status.status}, '
        '${pollStopwatch.elapsedMilliseconds}ms',
      );
      yield status;
      pollStopwatch.reset();

      if (status.isTerminal) {
        _logger.info('✅ 폴링 완료 - orderId: $orderId, status: ${status.status}');
        return;
      }

      if (DateTime.now().isAfter(deadline)) {
        throw ApiException.fromErrorCode(
          ApiErrorCode.paymentTimeout,
          '주문 상태 확인 시간이 초과되었습니다.',
        );
      }

      await Future.delayed(pollInterval);
      pollStopwatch.start();
    }
  }

  Stream<OrderStatusResponse> _watchOrderStatusViaSse(
    String orderId, {
    required bool isGuestMode,
    required String? guestOrderToken,
    required Duration timeout,
  }) async* {
    final uri = Uri.parse(
      '${_apiClient.apiConfig.API_HOST}${ApiEndpoints.getOrderStatusStream(orderId)}',
    );

    final request = http.Request('GET', uri);
    request.headers['Accept'] = 'text/event-stream';
    request.headers['Cache-Control'] = 'no-cache';
    if (isGuestMode && guestOrderToken != null) {
      request.headers['X-Order-Token'] = guestOrderToken;
    }

    _logger.info('📡 SSE 연결 시작 - orderId: $orderId, url: $uri');

    final sseStopwatch = Stopwatch();
    http.StreamedResponse response;
    try {
      sseStopwatch.start();
      response = await _apiClient.send(request, requiresAuth: !isGuestMode);
      sseStopwatch.stop();
      _logger.info(
        '⏱️ [SSE] 연결 수립 - ${sseStopwatch.elapsedMilliseconds}ms',
      );
    } catch (e) {
      sseStopwatch.stop();
      _logger.severe('❌ SSE 연결 실패 (${sseStopwatch.elapsedMilliseconds}ms): $e');
      throw ApiException.fromErrorCode(ApiErrorCode.serverError, 'SSE 연결 실패');
    }

    if (response.statusCode != 200) {
      _logger.severe('❌ SSE 응답 오류: ${response.statusCode}');
      throw ApiException.fromErrorCode(ApiErrorCode.serverError, 'SSE 응답 오류: ${response.statusCode}');
    }

    String leftover = '';
    String? eventType;
    String? eventData;
    final eventStopwatch = Stopwatch();

    await for (final chunk in response.stream
        .transform(utf8.decoder)
        .timeout(timeout, onTimeout: (sink) => sink.close())) {
      final text = leftover + chunk;
      final lines = text.split('\n');
      leftover = lines.removeLast();

      for (final rawLine in lines) {
        final line = rawLine.endsWith('\r')
            ? rawLine.substring(0, rawLine.length - 1)
            : rawLine;

        if (line.isEmpty) {
          final data = eventData;
          final type = eventType;
          eventType = null;
          eventData = null;

          // 명세서: event 필드가 필수, data는 옵션
          if (type != null) {
            eventStopwatch.stop();

            final Map<String, dynamic> json;
            if (data != null && data.isNotEmpty) {
              try {
                json = jsonDecode(data) as Map<String, dynamic>;
              } catch (e) {
                _logger.warning('Invalid SSE data: ${e.runtimeType}');
                continue;
              }
            } else {
              json = {};
            }

            final status = OrderStatusResponse.fromSseEvent(
              orderId: orderId,
              eventType: type,
              data: json,
            );
            if (status.status.isEmpty) continue;
            _logger.info(
              '⏱️ [SSE] 이벤트 수신 - event: $type, status: ${status.status}, '
              '${eventStopwatch.elapsedMilliseconds}ms',
            );
            yield status;

            if (status.isTerminal) {
              _logger.info('✅ 주문 최종 상태 - orderId: $orderId, status: ${status.status}');
              return;
            }

            eventStopwatch.reset();
            eventStopwatch.start();
          }
        } else if (line.startsWith('event:')) {
          eventType = line.substring('event:'.length).trim();
        } else if (line.startsWith('data:')) {
          eventData = line.substring('data:'.length).trim();
        }
      }
    }

    throw ApiException.fromErrorCode(
      ApiErrorCode.paymentTimeout,
      '주문 상태 확인 시간이 초과되었습니다.',
    );
  }

  Future<OrderStatusResponse> cancelOrder({
    required String orderId,
    bool isGuestMode = false,
    String? guestOrderToken,
  }) async {
    _logger.info('🚫 주문 취소 요청 - orderId: $orderId, guestMode: $isGuestMode');
    try {
      final result = await _apiClient.post<OrderStatusResponse>(
        ApiEndpoints.cancelOrder(orderId),
        null,
        (json) => OrderStatusResponse.fromJson(json as Map<String, dynamic>),
        requiresAuth: !isGuestMode,
        includeKioskId: true,
        extraHeaders: {
          if (isGuestMode && guestOrderToken != null)
            'X-Order-Token': guestOrderToken,
        },
      );
      _logger.info('✅ 주문 취소 완료 - orderId: $orderId, status: ${result.status}');
      return result;
    } catch (e) {
      _logger.severe('❌ 주문 취소 요청 실패: $e');
      rethrow;
    }
  }

  Future<PaymentResponse> executePayment({
    required List<CartItem> items,
    required int userPoint,
    bool isGuestMode = false,
  }) async {
    final createdOrder = await createOrder(
      items: items,
      isGuestMode: isGuestMode,
    );
    final finalStatus = await watchOrderStatus(
      createdOrder.orderId,
      isGuestMode: isGuestMode,
      guestOrderToken: createdOrder.guestOrderToken,
    ).last;

    if (finalStatus.status != OrderStatus.completed) {
      throw ApiException.fromErrorCode(
        ApiErrorCode.paymentFailed,
        '결제 처리에 실패했습니다',
      );
    }

    return PaymentResponse(
      success: true,
      message: '주문이 정상처리되었습니다',
      totalAmount: items.fold<int>(0, (sum, item) => sum + item.totalPrice),
      remainingPoints: userPoint,
    );
  }
}
