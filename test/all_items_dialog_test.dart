import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:occount_self/api/api_client.dart';
import 'package:occount_self/api/api_config.dart';
import 'package:occount_self/provider/auth_provider.dart';
import 'package:occount_self/provider/payment_provider.dart';
import 'package:occount_self/services/auth_service.dart';
import 'package:occount_self/services/charge_service.dart';
import 'package:occount_self/services/item_service.dart';
import 'package:occount_self/services/kiosk_config_service.dart';
import 'package:occount_self/services/payment_service.dart';
import 'package:occount_self/ui/payments/widgets/barcode_input.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('search combines with categories and preserves cart selection', (
    tester,
  ) async {
    final cart = await _openCatalog(tester, [
      _item(1, '초코 우유', '음료'),
      _item(2, '초코 쿠키', '과자'),
      _item(3, 'Apple Juice', '음료'),
    ]);
    await _submitSearch(tester, ' 초코 ');
    expect(find.text('초코 우유'), findsOneWidget);
    expect(find.text('초코 쿠키'), findsOneWidget);
    expect(find.text('Apple Juice'), findsNothing);

    await tester.tap(find.widgetWithText(FilterChip, '음료'));
    await tester.pumpAndSettle();
    expect(find.text('초코 우유'), findsOneWidget);
    expect(find.text('초코 쿠키'), findsNothing);

    await _submitSearch(tester, '<b>초코</b>');
    expect(find.text('검색 결과가 없습니다.'), findsOneWidget);
    expect(cart.cartItems, isEmpty);

    await _submitSearch(tester, ' APPLE ');
    await tester.tap(find.text('Apple Juice'));
    expect(cart.cartItems.single.itemId, 3);
    expect(cart.cartItems.single.quantity, 1);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await _submitSearch(tester, '   ');
    expect(find.text('초코 우유'), findsOneWidget);
    expect(find.text('Apple Juice'), findsOneWidget);
    expect(find.text('초코 쿠키'), findsNothing);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    final barcodeField = tester.widget<EditableText>(find.byType(EditableText));
    expect(barcodeField.focusNode.hasFocus, isTrue);
  });

  testWidgets('touch keyboard composes Hangul and searches without an IME', (tester) async {
    final cart = await _openCatalog(tester, [
      _item(1, '초코 우유', '음료'),
      _item(2, 'Apple Juice', '음료'),
    ]);
    expect(find.text('ㅊ'), findsNothing);
    await tester.tap(find.widgetWithText(TextField, '상품명 검색'));
    await tester.pumpAndSettle();
    final key = find.widgetWithText(OutlinedButton, 'ㅊ');
    expect(tester.getSize(key).width, greaterThanOrEqualTo(60));
    expect(tester.getSize(key).height, greaterThanOrEqualTo(60));
    expect(find.text('Apple Juice').hitTestable(), findsNothing);
    for (final key in ['ㅊ', 'ㅗ', 'ㅋ', 'ㅗ', '1', '지우기']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('초코 우유').hitTestable(), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, '엔터'));
    await tester.pumpAndSettle();
    expect(find.text('초코 우유'), findsOneWidget);
    expect(find.text('Apple Juice'), findsNothing);

    await tester.tap(find.text('초코 우유').hitTestable());
    expect(cart.cartItems.single.itemId, 1);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('ㅊ'), findsNothing);
    expect(find.text('Apple Juice'), findsNothing);
  });

  testWidgets('touch input preserves a trailing space added in the field', (tester) async {
    await _openCatalog(tester, [
      _item(1, '초코 우유', '음료'),
      _item(2, '초코우유 과자', '과자'),
    ]);
    final search = find.widgetWithText(TextField, '상품명 검색');
    await tester.tap(search);
    await tester.pumpAndSettle();
    for (final key in ['ㅊ', 'ㅗ', 'ㅋ', 'ㅗ']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    await tester.enterText(find.widgetWithText(TextField, '상품명 입력'), '초코 ');
    await tester.pump();
    for (final key in ['ㅇ', 'ㅜ']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    await tester.tapAt(const Offset(10, 700));
    await tester.pumpAndSettle();
    expect(find.text('엔터'), findsNothing);
    expect(find.text('초코 우유'), findsOneWidget);
    expect(find.text('초코우유 과자'), findsNothing);
  });

  testWidgets(
    'large catalog remains scrollable after closing the touch keyboard',
    (tester) async {
      await _openCatalog(
        tester,
        List.generate(5000, (i) {
          final name = i == 4999 ? '한정 상품' : '과자 $i';
          return _item(i, name, '과자');
        }),
      );
      final search = find.widgetWithText(TextField, '상품명 검색');
      await tester.tap(search);
      await tester.pumpAndSettle();

      // The offscreen item should not be built until it matches the query.
      expect(find.text('한정 상품'), findsNothing);
      final keyboardField = find.widgetWithText(TextField, '상품명 입력');
      await tester.enterText(keyboardField, '한정');
      await tester.tap(find.widgetWithText(FilledButton, '엔터'));
      await tester.pumpAndSettle();
      expect(find.text('한정 상품').hitTestable(), findsOneWidget);

      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(keyboardField, '과자');
      await tester.tap(find.widgetWithText(FilledButton, '엔터'));
      await tester.pumpAndSettle();
      final list = find.byWidgetPredicate(
        (widget) =>
            widget is ListView && widget.scrollDirection == Axis.vertical,
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      await tester.drag(list, const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(find.text('ㅊ'), findsNothing);
      expect(scroll.position.pixels, greaterThan(0));
      final offset = scroll.position.pixels;
      final visibleName = find.textContaining(RegExp(r'^과자 \d+$')).hitTestable().first;
      final row = find.text(tester.widget<Text>(visibleName).data!);
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      expect(row.hitTestable(), findsNothing);
      await tester.tapAt(const Offset(10, 700));
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsOneWidget);
      expect(tester.state<ScrollableState>(find.descendant(
        of: list, matching: find.byType(Scrollable),
      )).position.pixels, offset);
    },
  );
}

Future<void> _submitSearch(WidgetTester tester, String query) async {
  await tester.tap(find.widgetWithText(TextField, '상품명 검색'));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, '상품명 입력'), query);
  await tester.tap(find.widgetWithText(FilledButton, '엔터'));
  await tester.pumpAndSettle();
}

Map<String, Object> _item(int id, String name, String category) => {
  'item_id': id,
  'name': name,
  'price': 1000,
  'category': category,
};

Future<AuthProvider> _openCatalog(
  WidgetTester tester,
  List<Map<String, Object>> items,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1366, 768);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});

  var catalogRequests = 0;
  final client = MockClient((request) async {
    catalogRequests++;
    expect(request.method, 'GET');
    expect(request.url.path, endsWith('/items'));
    expect(request.url.hasQuery, isFalse);
    expect(request.body, isEmpty);
    return http.Response(
      jsonEncode({'items': items}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
  final config = KioskConfigService();
  final api = ApiClient(
    client: client,
    apiConfig: ApiConfig(),
    kioskConfigService: config,
  );
  final itemService = ItemService(api);
  final auth = AuthProvider(AuthService(api), config, itemService);
  final payment = PaymentProvider(
    PaymentService(api, config),
    itemService,
    ChargeService(),
  );
  addTearDown(() {
    expect(catalogRequests, 1);
    client.close();
    payment.dispose();
    auth.dispose();
  });

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<PaymentProvider>.value(value: payment),
      ],
      child: const MaterialApp(home: Scaffold(body: BarcodeInput())),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('전체 상품'));
  await tester.pumpAndSettle();
  return auth;
}
