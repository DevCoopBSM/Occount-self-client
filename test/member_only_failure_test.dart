import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:occount_self/api/api_client.dart';
import 'package:occount_self/api/api_config.dart';
import 'package:occount_self/models/cart_item.dart';
import 'package:occount_self/models/order_status_response.dart';
import 'package:occount_self/provider/auth_provider.dart';
import 'package:occount_self/provider/payment_provider.dart';
import 'package:occount_self/services/auth_service.dart';
import 'package:occount_self/services/charge_service.dart';
import 'package:occount_self/services/item_service.dart';
import 'package:occount_self/services/kiosk_config_service.dart';
import 'package:occount_self/services/payment_service.dart';
import 'package:occount_self/ui/settings/kiosk_config_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingPayments extends Fake implements PaymentService {
  int orderAttempts = 0;

  @override
  Future<OrderStatusResponse> createOrder({
    required List<CartItem> items,
    bool isGuestMode = false,
  }) async {
    orderAttempts++;
    throw StateError('Checkout should not reach order creation');
  }
}

class _FailingPolicyStore extends KioskConfigService {
  final attemptedWrites = <bool>[];

  @override
  Future<bool> setMemberOnly(bool enabled) async {
    attemptedWrites.add(enabled);
    return false;
  }
}

ApiClient _localClient(KioskConfigService config) => ApiClient(
      client: MockClient((request) async => fail('Unexpected ${request.url}')),
      apiConfig: ApiConfig(),
      kioskConfigService: config,
    );

void main() {
  testWidgets('member-only checkout requires login before creating an order',
      (tester) async {
    SharedPreferences.setMockInitialValues({'member_only': true});
    final config = KioskConfigService();
    final client = _localClient(config);
    final items = ItemService(client);
    final auth = AuthProvider(AuthService(client), config, items);
    final orders = _RecordingPayments();
    final payment = PaymentProvider(orders, items, ChargeService());
    addTearDown(payment.dispose);
    addTearDown(auth.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: auth,
      child: const MaterialApp(home: Scaffold()),
    ));
    await tester.pumpAndSettle();
    expect(auth.isLoggedIn, isFalse);
    expect(auth.memberOnly, isTrue);
    auth.addToCart(CartItem(
      itemId: 1,
      itemCode: '1',
      itemName: 'Test item',
      itemPrice: 100,
      quantity: 1,
      itemCategory: 'FOOD',
    ));
    expect(auth.cartItems, hasLength(1));

    await payment.processPayment(context: tester.element(find.byType(Scaffold)));
    await tester.pumpAndSettle();

    expect(orders.orderAttempts, 0);
    expect(find.text('회원 로그인 후 결제해주세요.'), findsOneWidget);
    expect(payment.isPaymentInProgress, isFalse);
    expect(auth.cartItems, hasLength(1));
  });

  for (final priorPolicy in [true, false]) {
    testWidgets('failed settings write preserves member_only=$priorPolicy',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'member_only': priorPolicy,
        'guest_mode_enabled': true,
        'kiosk_id': '1',
      });
      final config = _FailingPolicyStore();
      final client = _localClient(config);
      final auth = AuthProvider(AuthService(client), config, ItemService(client));
      addTearDown(auth.dispose);
      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<KioskConfigService>.value(value: config),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: const MaterialApp(home: KioskConfigPage()),
      ));
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(SwitchListTile, '회원 전용');
      expect(tester.widget<SwitchListTile>(toggle).value, priorPolicy);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(config.attemptedWrites, [!priorPolicy]);
      expect(find.text('회원 전용 설정을 저장하지 못했습니다'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(toggle).value, priorPolicy);
      expect(auth.memberOnly, priorPolicy);
      expect(auth.isGuestMode, !priorPolicy);
      expect(await config.isMemberOnly(), priorPolicy);
    });
  }
}
