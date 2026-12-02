import 'package:flutter/material.dart';

import '../../../provider/payment_provider.dart';
import '../../_constant/component/button.dart';
import '../../_constant/theme/devcoop_colors.dart';
import '../../_constant/theme/devcoop_text_style.dart';
import '../../_constant/util/number_format_util.dart';

class PointAccountDialog extends StatelessWidget {
  const PointAccountDialog(
      {super.key,
      required this.memberName,
      required this.balance,
      required this.amounts});

  final String memberName;
  final int balance;
  final PaymentCalculation amounts;

  @override
  Widget build(BuildContext context) {
    final format = NumberFormatUtil.convert1000Number;
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: DevCoopTextStyle.medium_20),
            Text(value, style: DevCoopTextStyle.bold_20),
          ]),
        );
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      scrollable: true,
      title: const Text('결제', style: DevCoopTextStyle.bold_30),
      content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: 'personal',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '결제 계정',
                border: OutlineInputBorder(),
              ),
              style: DevCoopTextStyle.medium_20,
              items: [
                DropdownMenuItem(
                    value: 'personal',
                    child: Text(memberName,
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (_) {},
            ),
            const SizedBox(height: 16),
            line('보유 잔액', '${format(balance)} P'),
            line('주문 금액', '${format(amounts.totalPrice)}원'),
            line('사용할 포인트', '${format(amounts.expectedPoints)} P'),
            if (amounts.expectedCardAmount > 0)
              line('카드 결제', '${format(amounts.expectedCardAmount)}원'),
            const Divider(),
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: mainTextButton(
                  text: const Center(
                      child: Text('결제하기', style: DevCoopTextStyle.bold_20)),
                  onTap: () => Navigator.pop(context, true),
                )),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소', style: DevCoopTextStyle.medium_20),
            ),
          ])),
    );
  }
}
