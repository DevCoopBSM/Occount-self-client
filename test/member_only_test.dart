import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:occount_self/api/api_client.dart';
import 'package:occount_self/api/api_config.dart';
import 'package:occount_self/provider/auth_provider.dart';
import 'package:occount_self/services/auth_service.dart';
import 'package:occount_self/services/item_service.dart';
import 'package:occount_self/services/kiosk_config_service.dart';
import 'package:occount_self/ui/components/member_mode_toggle.dart';
import 'package:occount_self/ui/settings/kiosk_config_page.dart';

void main() {
  testWidgets('member-only overrides guest startup and removes customer switch', (tester) async {
    SharedPreferences.setMockInitialValues({'guest_mode_enabled': true, 'kiosk_id': '1'});
    final config = KioskConfigService();
    final client = ApiClient(client: MockClient((_) async => fail('Unexpected request')),
        apiConfig: ApiConfig(), kioskConfigService: config);
    AuthProvider boot() => AuthProvider(AuthService(client), config, ItemService(client));
    final auth = boot();
    Widget screen(AuthProvider provider, Widget child) => MultiProvider(providers: [
      Provider.value(value: config), ChangeNotifierProvider.value(value: provider),
    ], child: MaterialApp(home: child));
    await tester.pumpWidget(screen(auth, const KioskConfigPage()));
    await tester.pumpAndSettle();
    expect(auth.isGuestMode, isTrue);
    final policy = find.widgetWithText(SwitchListTile, '회원 전용');
    await tester.ensureVisible(policy);
    await tester.tap(policy);
    await tester.pumpAndSettle();
    expect(auth.isGuestMode, isFalse);
    expect(find.text('비회원 모드로 시작'), findsNothing);
    final restarted = boot();
    await tester.pumpWidget(screen(restarted, const Scaffold(body: MemberModeToggle())));
    await tester.pumpAndSettle();
    restarted.enableGuestMode();
    restarted.resetState();
    expect(restarted.isGuestMode, isFalse);
    expect(find.text('비회원'), findsNothing);
    await tester.pumpWidget(screen(restarted, const KioskConfigPage()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(policy);
    await tester.tap(policy);
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen(restarted, const Scaffold(body: MemberModeToggle())));
    await tester.pumpAndSettle();
    expect(find.text('비회원'), findsOneWidget);
    expect(restarted.isGuestCheckoutOnlyEnabled, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    restarted.dispose();
    auth.dispose();
  });
}
