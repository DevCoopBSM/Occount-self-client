import 'package:flutter/material.dart';

import '../../_constant/component/button.dart';
import '../../_constant/theme/devcoop_text_style.dart';

class GroupPointsDialog extends StatelessWidget {
  const GroupPointsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: const Text('팀 기능', style: DevCoopTextStyle.bold_30),
      content: const Text('coming soon', style: DevCoopTextStyle.medium_20),
      actions: [
        mainTextButton(
          text: const Text('닫기', style: DevCoopTextStyle.bold_20),
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
