import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:occount_self/api/api_client.dart';
import 'package:occount_self/api/api_config.dart';
import 'package:occount_self/models/cart_item.dart';
import 'package:occount_self/provider/auth_provider.dart';
import 'package:occount_self/provider/payment_provider.dart';
import 'package:occount_self/services/auth_service.dart';
import 'package:occount_self/services/charge_service.dart';
import 'package:occount_self/services/item_service.dart';
import 'package:occount_self/services/kiosk_config_service.dart';
import 'package:occount_self/services/payment_service.dart';

class _TestApiConfig extends ApiConfig {
  @override
  // ignore: non_constant_identifier_names
  String get API_HOST => 'http://localhost';
}

void main() {
  for (final scenario in ['watch', 'conflict', 'retry', 'already accepted']) {
    final cancel = scenario != 'watch';
    final uncertain = scenario == 'retry' || scenario == 'already accepted';
    testWidgets('recovers the existing guest order after $scenario failure',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'guest_mode_enabled': true,
        'kiosk_id': 'KIOSK-001',
      });
      var creates = 0;
      var cancellations = 0;
      var polls = 0;
      final orderTokens = <String?>[];
      const orderId = '42';
      const token = 'test-order-token';
      final config = KioskConfigService();
      final client = ApiClient(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/orders':
              creates++;
              return http.Response(jsonEncode({
                'order_id': orderId,
                'status': 'PROCESSING',
                'guest_order_token': token,
              }), 202);
            case '/orders/42/stream':
              if (!cancel) return http.Response('', 503);
              return http.Response('event: stock_confirmed\ndata: {}\n\n', 200);
            case '/orders/42/cancel':
              cancellations++;
              orderTokens.add(request.headers['X-Order-Token']);
              if (!uncertain) return http.Response('', 409);
              if (cancellations == 1) throw http.ClientException('offline');
              return http.Response('{"order_id":"42","status":"CANCEL_REQUESTED"}', 200);
            case '/orders/42':
              orderTokens.add(request.headers['X-Order-Token']);
              if (cancel && cancellations == 0) {
                return http.Response('{"status":"PROCESSING"}', 200);
              }
              if (uncertain) {
                polls++;
                if (polls == 1) {
                  final status = scenario == 'retry' ? 'PROCESSING' : 'CANCEL_REQUESTED';
                  return http.Response('{"order_id":"42","status":"$status"}', 200);
                }
                return http.Response('{"order_id":"42","status":"CANCELLED"}', 200);
              }
              if (++polls == 1) return http.Response('', 503);
              return http.Response('{"order_id":"42","status":"CANCELLED"}', 200);
            default:
              fail('Unexpected request: ${request.url.path}');
          }
        }),
        apiConfig: _TestApiConfig(),
        kioskConfigService: config,
      );
      final items = ItemService(client);
      final auth = AuthProvider(AuthService(client), config, items);
      final payment = PaymentProvider(PaymentService(client, config), items, ChargeService());
      late BuildContext pageContext;
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(home: Builder(builder: (context) {
          pageContext = context;
          return const Scaffold();
        })),
      ));
      await tester.pump();
      auth.cartItems.add(CartItem(
        itemId: 1,
        itemCode: '1',
        itemName: 'Test item',
        itemPrice: 1,
        quantity: 1,
        itemCategory: 'FOOD',
      ));

      final flow = payment.processPayment(context: pageContext);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      if (cancel) {
        await tester.tap(find.text('결제 취소'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 350));
      }
      expect(find.text('결제 결과 확인 필요'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('pending_payment_order_id'), orderId);
      expect(prefs.getKeys().map(prefs.get), isNot(contains(token)));
      expect(payment.isPaymentInProgress, isTrue);
      await payment.processPayment(context: pageContext);
      expect(creates, 1);

      await tester.tap(find.text(uncertain ? '취소 다시 확인' : '주문 상태 다시 확인'));
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('결제 결과 확인 필요'), findsNothing);
      expect(polls, 2);
      expect(creates, 1);
      expect(cancellations, scenario == 'retry' ? 2 : (cancel ? 1 : 0));
      expect(orderTokens, everyElement(token));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await flow;
      expect(payment.isPaymentInProgress, isFalse);
      expect(prefs.getString('pending_payment_order_id'), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      payment.dispose();
      auth.dispose();
    });
  }

  testWidgets('dismissing restart recovery does not allow another payment',
      (tester) async {
    SharedPreferences.setMockInitialValues({'pending_payment_order_id': '42'});
    final config = KioskConfigService();
    final client = ApiClient(
      client: MockClient((request) async => fail('Unexpected request: ${request.url.path}')),
      apiConfig: _TestApiConfig(),
      kioskConfigService: config,
    );
    final items = ItemService(client);
    final auth = AuthProvider(AuthService(client), config, items);
    final payment = PaymentProvider(PaymentService(client, config), items, ChargeService());
    late BuildContext pageContext;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp(home: Builder(builder: (context) {
        pageContext = context;
        return const Scaffold();
      })),
    ));
    auth.cartItems.add(CartItem(
      itemId: 1,
      itemCode: '1',
      itemName: 'Test item',
      itemPrice: 1,
      quantity: 1,
      itemCategory: 'FOOD',
    ));
    final attempt = payment.processPayment(context: pageContext);
    await tester.pumpAndSettle();
    expect(find.textContaining('주문 ID: 42'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    await attempt;

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_payment_order_id'), '42');
    final secondAttempt = payment.processPayment(context: pageContext);
    await tester.pumpAndSettle();
    expect(find.textContaining('주문 ID: 42'), findsOneWidget);
    expect(find.text('최종 상태 확인 완료'), findsNothing);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    await secondAttempt;
    expect(prefs.getString('pending_payment_order_id'), '42');
    await tester.pumpWidget(const SizedBox.shrink());
    payment.dispose();
    auth.dispose();
  });
}
