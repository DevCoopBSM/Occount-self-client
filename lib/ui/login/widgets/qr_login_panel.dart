import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../models/qr_login_session.dart';
import '../../../services/auth_service.dart';
import '../../_constant/theme/devcoop_colors.dart';
import '../../_constant/theme/devcoop_text_style.dart';

/// 학생증이 없는 사용자를 위한 QR 로그인 패널.
///
/// 키오스크가 발급받은 일회용 QR을 항상 띄워 두고, 사용자가 폰으로 찍어
/// 로그인·승인하면 [onApproved]로 토큰을 넘긴다. 만료되면 새 QR로 교체한다.
class QrLoginPanel extends StatefulWidget {
  const QrLoginPanel({Key? key, required this.onApproved}) : super(key: key);

  final Future<void> Function(String token) onApproved;

  @override
  State<QrLoginPanel> createState() => _QrLoginPanelState();
}

class _QrLoginPanelState extends State<QrLoginPanel> {
  static const Duration _pollInterval = Duration(seconds: 1);
  static const Duration _retryDelay = Duration(seconds: 5);
  static const double _qrSize = 260;

  final Logger _logger = Logger('QrLoginPanel');

  QrLoginSession? _session;
  bool _hasError = false;
  bool _isBusy = false;
  bool _isDisposed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _issueSession();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _issueSession() async {
    _timer?.cancel();
    try {
      final session = await context.read<AuthService>().createQrLoginSession();
      if (_isDisposed) return;
      setState(() {
        _session = session;
        _hasError = false;
      });
      _timer = Timer.periodic(_pollInterval, (_) => _poll());
    } catch (e) {
      _logger.warning('❌ QR 로그인 세션 발급 실패: $e');
      if (_isDisposed) return;
      setState(() {
        _session = null;
        _hasError = true;
      });
      _timer = Timer(_retryDelay, _issueSession);
    }
  }

  Future<void> _poll() async {
    final session = _session;
    if (_isBusy || session == null || _isDisposed) return;

    // PIN 화면 등이 위에 올라와 있을 때는 조회하지 않는다.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    _isBusy = true;
    try {
      if (session.isExpired) {
        await _issueSession();
        return;
      }

      final result = await context
          .read<AuthService>()
          .pollQrLoginSession(session.sessionId);
      if (_isDisposed || !identical(session, _session)) return;

      switch (result.status) {
        case QrLoginStatus.approved:
          _timer?.cancel();
          await widget.onApproved(result.token!);
          break;
        case QrLoginStatus.expired:
          await _issueSession();
          break;
        case QrLoginStatus.pending:
          break;
      }
    } catch (e) {
      // 일시적인 네트워크 오류는 다음 주기에 다시 시도한다.
      _logger.warning('⚠️ QR 로그인 상태 조회 실패: $e');
    } finally {
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'QR로 로그인',
          style: DevCoopTextStyle.medium_30.copyWith(
            color: DevCoopColors.black,
            fontSize: 24,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: _qrSize + 40,
          height: _qrSize + 40,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: DevCoopColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFECECEC), width: 2),
          ),
          child: _buildQrContent(),
        ),
      ],
    );
  }

  Widget _buildQrContent() {
    final session = _session;
    if (session != null) {
      return QrImageView(
        data: session.qrUrl,
        version: QrVersions.auto,
        size: _qrSize,
        padding: EdgeInsets.zero,
      );
    }

    if (_hasError) {
      return Center(
        child: Text(
          'QR을 불러오지 못했습니다.\n잠시 후 다시 시도합니다.',
          textAlign: TextAlign.center,
          style: DevCoopTextStyle.medium_20.copyWith(
            color: Colors.grey[700],
            fontSize: 16,
          ),
        ),
      );
    }

    return const Center(child: CircularProgressIndicator());
  }
}
