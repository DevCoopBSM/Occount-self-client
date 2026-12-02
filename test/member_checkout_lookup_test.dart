import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:occount_self/models/user_info.dart';
import 'package:occount_self/models/cart_item.dart';
import 'package:occount_self/provider/auth_provider.dart';
import 'package:occount_self/provider/payment_provider.dart';
import 'package:occount_self/ui/_constant/component/button.dart';
import 'package:occount_self/ui/payments/widgets/payment_action_buttons.dart';

class _Member extends ChangeNotifier implements AuthProvider {
  @override
  UserInfo userInfo =
      UserInfo(userCode: 'A', userName: '', userNumber: '', userPoint: 0);
  @override
  bool get isGuestMode => false;
  @override
  bool memberLookupFailed = false;
  void failLookup() {
    memberLookupFailed = true;
    notifyListeners();
  }

  @override
  Future<void> retryMemberLookup() async {
    memberLookupFailed = false;
    finishLookup();
  }

  @override
  List<CartItem> get cartItems => [];
  void finishLookup() {
    userInfo = UserInfo(
        userCode: 'A', userName: '김아리', userNumber: '', userPoint: 2500);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Payment extends ChangeNotifier implements PaymentProvider {
  @override
  PaymentCalculation calculatePayment(
          List<CartItem> items, int currentPoints) =>
      PaymentCalculation(
          totalPrice: 3300,
          chargeAmount: 0,
          expectedPoints: currentPoints,
          expectedCardAmount: 3300 - currentPoints,
          isChargeOnly: false,
          hasCharge: false);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'open checkout waits for member lookup and shows the updated split',
      (tester) async {
    final member = _Member();
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => member),
      ChangeNotifierProvider<PaymentProvider>(create: (_) => _Payment()),
    ], child: const MaterialApp(home: Scaffold(body: PaymentActionButtons()))));
    tester
        .widget<MainTextButton>(find.widgetWithText(MainTextButton, '결제'))
        .onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('결제하기'), findsNothing);
    member.failLookup();
    await tester.pumpAndSettle();
    expect(find.text('결제하기'), findsNothing);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('김아리'), findsOneWidget);
    expect(find.text('800원'), findsOneWidget);
    expect(find.text('결제하기'), findsOneWidget);
  });
}
