import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../provider/payment_provider.dart';
import '../../../provider/auth_provider.dart';
import '../../_constant/component/button.dart';
import 'point_account_dialog.dart';

class PaymentActionButtons extends StatelessWidget {
  const PaymentActionButtons({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    return Consumer<PaymentProvider>(
      builder: (context, paymentProvider, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            mainTextButton(
              text: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_forever, weight: 20),
                  Text("전체 삭제",
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold))
                ],
              ),
              onTap: () => authProvider.clearCart(),
            ),
            const SizedBox(width: 20),
            if (!authProvider.isGuestMode)
              mainTextButton(
                text: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.logout, weight: 20),
                    Text("홈으로",
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold))
                  ],
                ),
                onTap: () async {
                  await authProvider.returnToLanding();
                  if (!context.mounted) {
                    return;
                  }
                  Navigator.of(context, rootNavigator: true)
                      .pushNamedAndRemoveUntil(
                    '/',
                    (route) => false,
                  );
                },
              ),
            const SizedBox(width: 20),
            mainTextButton(
              text: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.payment, weight: 20),
                  Text("결제",
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold))
                ],
              ),
              onTap: () async {
                if (authProvider.userInfo.userCode.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('사용자 정보가 없습니다.')),
                  );
                  return;
                }

                if (!authProvider.isGuestMode) {
                  final memberCode = authProvider.userInfo.userCode;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (_) => ListenableBuilder(
                      listenable: authProvider,
                      builder: (dialogContext, _) {
                        final member = authProvider.userInfo;
                        if (member.userCode != memberCode ||
                            authProvider.isGuestMode ||
                            member.userName.trim().isEmpty) {
                          final failed = member.userCode == memberCode &&
                              !authProvider.isGuestMode &&
                              authProvider.memberLookupFailed;
                          return AlertDialog(
                            title: Text(failed ? '회원 정보 조회 실패' : '회원 정보 확인 필요'),
                            actions: [
                              if (failed)
                                TextButton(
                                    onPressed: authProvider.retryMemberLookup,
                                    child: const Text('다시 시도')),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dialogContext, false),
                                child: const Text('취소'),
                              )
                            ],
                          );
                        }
                        return PointAccountDialog(
                          memberName: member.userName,
                          balance: member.userPoint,
                          amounts: paymentProvider.calculatePayment(
                            authProvider.cartItems,
                            member.userPoint,
                          ),
                        );
                      },
                    ),
                  );
                  if (!context.mounted ||
                      confirmed != true ||
                      authProvider.isGuestMode ||
                      authProvider.userInfo.userCode != memberCode ||
                      authProvider.cartItems.isEmpty) return;
                }
                await paymentProvider.processPayment(
                  context: context,
                );
              },
            ),
          ],
        );
      },
    );
  }
}
