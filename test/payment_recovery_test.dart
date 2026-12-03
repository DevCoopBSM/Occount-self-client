import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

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

class _LoggedInMember extends AuthProvider {
  _LoggedInMember(super.authService, super.kioskConfigService, super.itemService);

  @override
  bool get isLoggedIn => true;
}

class _FailingRemoveStore extends InMemorySharedPreferencesStore {
  _FailingRemoveStore(this.onRemove) : super.withData({});

  final Future<bool> Function() onRemove;

  @override
  Future<bool> remove(String key) => onRemove();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('startup reconciles only the saved guest order', (tester) async {
    const prefsKey = 'pending_payment_order_id';
    const secureKey = 'pending_guest_payment';
    SharedPreferences.setMockInitialValues({prefsKey: '42', 'kiosk_id': '1'});
    FlutterSecureStorage.setMockInitialValues({
      secureKey: '{"orderId":"42","token":"guest-secret"}',
    });
    var result = 'TIMED_OUT';
    final config = KioskConfigService();
    final client = ApiClient(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/orders/42');
        expect(request.headers['X-Order-Token'], 'guest-secret');
        return http.Response('{"order_id":42,"status":"$result"}', 200);
      }),
      apiConfig: _TestApiConfig(),
      kioskConfigService: config,
    );
    final items = ItemService(client);
    PaymentProvider provider() =>
        PaymentProvider(PaymentService(client, config), items, ChargeService());
    final first = provider();
    await first.recoverGuestOrderOnStartup(() => null);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(prefsKey), '42');
    first.dispose();

    result = 'COMPLETED';
    final restarted = provider();
    await restarted.recoverGuestOrderOnStartup(() => null);
    expect(prefs.getString(prefsKey), isNull);
    expect(await const FlutterSecureStorage().read(key: secureKey), isNull);
    expect(prefs.getString('kiosk_id'), '1');
    restarted.dispose();
  });

  for (final scenario in [
    'wrong order', 'offline', 'TIMED_OUT', 'COMPENSATION_FAILED',
  ]) {
    final offline = scenario == 'offline';
    final wrongOrder = scenario == 'wrong order';
    final blocked = !offline && !wrongOrder;
    testWidgets(
      'guest restart handles $scenario without creating another order',
      (tester) async {
        const prefsKey = 'pending_payment_order_id';
        const secureKey = 'pending_guest_payment';
        const record = '{"orderId":"42","token":"guest-secret"}';
        SharedPreferences.setMockInitialValues({
          prefsKey: '42',
          'guest_mode_enabled': true,
          'kiosk_id': '1',
        });
        FlutterSecureStorage.setMockInitialValues({secureKey: record});
        final requests = <http.Request>[];
        var backOnline = false;
        final config = KioskConfigService();
        final client = ApiClient(
          client: MockClient((request) async {
            requests.add(request);
            if (offline && !backOnline) throw http.ClientException('offline');
            final id = wrongOrder ? 99 : 42;
            final status = blocked && !backOnline ? scenario : 'COMPLETED';
            return http.Response('{"order_id":$id,"status":"$status"}', 200);
          }),
          apiConfig: _TestApiConfig(),
          kioskConfigService: config,
        );
        final items = ItemService(client);
        final auth = AuthProvider(AuthService(client), config, items);
        final payment = PaymentProvider(
          PaymentService(client, config), items, ChargeService(),
        );
        late BuildContext pageContext;
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(home: Builder(builder: (context) {
            pageContext = context;
            return const Scaffold();
          })),
        ));
        final prefs = await SharedPreferences.getInstance();
        const storage = FlutterSecureStorage();
        await payment.recoverGuestOrderOnStartup(
          () => ScaffoldMessenger.of(pageContext),
        );
        await tester.pumpAndSettle();
        expect(requests, hasLength(1));
        expect(find.byType(SnackBar), findsNothing);
        expect(prefs.getString(prefsKey), '42');
        expect(await storage.read(key: secureKey), record);

        final attempt = payment.processPayment(context: pageContext);
        await tester.pumpAndSettle();
        expect(find.textContaining('주문 ID: 42'), findsOneWidget);
        expect(find.textContaining('마지막 확인 상태:'),
            blocked ? findsOneWidget : findsNothing);
        if (blocked) expect(find.textContaining(scenario), findsOneWidget);
        expect(requests, hasLength(2));
        expect(prefs.getString(prefsKey), '42');
        expect(await storage.read(key: secureKey), record);
        if (!wrongOrder) {
          backOnline = true;
          await tester.tap(find.text('주문 상태 다시 확인'));
        } else {
          await tester.tap(find.text('닫기'));
        }
        await tester.pumpAndSettle();
        await attempt;
        expect(requests, hasLength(wrongOrder ? 2 : 3));
        for (final request in requests) {
          expect(request.method, 'GET');
          expect(request.url.path, '/orders/42');
          expect(request.headers['X-Order-Token'], 'guest-secret');
        }
        expect(find.textContaining('이미 결제되었습니다'),
            wrongOrder ? findsNothing : findsOneWidget);
        expect(prefs.getString(prefsKey), wrongOrder ? '42' : isNull);
        expect(await storage.read(key: secureKey), wrongOrder ? record : isNull);
        expect(prefs.getString('kiosk_id'), '1');
        await tester.pumpWidget(const SizedBox.shrink());
        payment.dispose();
        auth.dispose();
      },
    );
  }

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
      expect(await const FlutterSecureStorage().read(key: 'pending_guest_payment'),
          isNotNull);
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
      expect(await const FlutterSecureStorage().read(key: 'pending_guest_payment'),
          isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      payment.dispose();
      auth.dispose();
    });
  }

  for (final outcome in ['success', 'false', 'exception', 'replaced']) {
    testWidgets('manual unlock after 403: $outcome', (tester) async {
    const key = 'pending_payment_order_id';
    SharedPreferences.setMockInitialValues({
      key: '17013', 'member_only': true, 'accessToken': 'member', 'kiosk_id': '2',
    });
    final calls = <String>[];
    final config = KioskConfigService();
    final client = ApiClient(
      client: MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        return http.Response('{"message":"ORDER_ACCESS_DENIED"}', 403);
      }),
      apiConfig: _TestApiConfig(), kioskConfigService: config,
    );
    final items = ItemService(client);
    final auth = _LoggedInMember(AuthService(client), config, items);
    final payment = PaymentProvider(PaymentService(client, config), items, ChargeService());
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: auth, child: const MaterialApp(home: Scaffold()),
    ));
    final prefs = await SharedPreferences.getInstance();
    if (outcome != 'success') {
      final original = SharedPreferencesStorePlatform.instance;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      SharedPreferencesStorePlatform.instance = _FailingRemoveStore(() async {
        if (outcome == 'replaced') await prefs.setString(key, '17014');
        if (outcome == 'exception') throw StateError('remove failed');
        return false;
      });
    }
    final attempt = payment.processPayment(context: tester.element(find.byType(Scaffold)));
    await tester.pumpAndSettle();
    expect(prefs.getString(key), '17013');
    expect(find.text('닫기'), findsNothing);
    await tester.tap(find.text('잠금 해제'));
    await tester.pumpAndSettle();
    await attempt;
    final expected = outcome == 'success' ? null : outcome == 'replaced' ? '17014' : '17013';
    expect(prefs.getString(key), expected);
    expect(calls, ['GET /orders/17013']);
    expect(prefs.getString('kiosk_id'), '2');
    expect(prefs.getString('accessToken'), 'member');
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
