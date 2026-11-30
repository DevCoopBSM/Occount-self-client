class OrderStatus {
  static const String orderAccepted = 'ORDER_ACCEPTED';
  static const String paymentRequested = 'PAYMENT_REQUESTED';
  static const String processing = 'PROCESSING';
  static const String completed = 'COMPLETED';
  static const String failed = 'FAILED';
  static const String cancelRequested = 'CANCEL_REQUESTED';
  static const String compensating = 'COMPENSATING';
  static const String cancelled = 'CANCELLED';
  static const String compensationFailed = 'COMPENSATION_FAILED';
  static const String timedOut = 'TIMED_OUT';

  static const Set<String> values = {
    orderAccepted,
    paymentRequested,
    processing,
    completed,
    failed,
    cancelRequested,
    compensating,
    cancelled,
    compensationFailed,
    timedOut,
  };

  static const Set<String> terminalStatuses = {
    completed,
    failed,
    cancelled,
    compensationFailed,
    timedOut,
  };

  /// Unknown SSE events are not confirmed order states.
  static String? fromSseEventType(String eventType) {
    switch (eventType) {
      case 'order_accepted':
        return orderAccepted;
      case 'stock_confirmed':
        return processing;
      case 'payment_requested':
        return paymentRequested;
      case 'completed':
        return completed;
      case 'failed':
        return failed;
      case 'cancel_requested':
        return cancelRequested;
      case 'compensating':
        return compensating;
      case 'cancelled':
        return cancelled;
      case 'compensation_failed':
        return compensationFailed;
      case 'timed_out':
        return timedOut;
      default:
        return null;
    }
  }
}

class OrderStatusResponse {
  final String orderId;
  final String status;
  final String? failureReason;
  final String? guestOrderToken;

  const OrderStatusResponse({
    required this.orderId,
    required this.status,
    this.failureReason,
    this.guestOrderToken,
  });

  bool get isTerminal => OrderStatus.terminalStatuses.contains(status);

  factory OrderStatusResponse.fromJson(Map<String, dynamic> json) {
    return OrderStatusResponse(
      orderId: (json['order_id'] ?? '').toString(),
      status: json['status'] as String? ?? '',
      failureReason: json['failure_reason'] as String?,
      guestOrderToken: json['guest_order_token'] as String?,
    );
  }

  /// SSE 이벤트에서 OrderStatusResponse를 생성한다.
  /// 명세서: event 필드가 상태를 결정하고, data는 {} 또는
  /// {"failure_reason": "..."} 형식이다.
  factory OrderStatusResponse.fromSseEvent({
    required String orderId,
    required String eventType,
    required Map<String, dynamic> data,
  }) {
    final status = OrderStatus.fromSseEventType(eventType);
    return OrderStatusResponse(
      orderId: orderId,
      status: status ?? '',
      failureReason: data['failure_reason'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'order_id': orderId,
        'status': status,
        'failure_reason': failureReason,
      };
}
