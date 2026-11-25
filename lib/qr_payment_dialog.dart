import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart' as qr;

import 'api.dart';
import 'state.dart';
import 'ui.dart';

class QrPaymentDialog extends StatefulWidget {
  const QrPaymentDialog({super.key, required this.state, required this.request});
  final AppState state;
  final Json request;

  @override
  State<QrPaymentDialog> createState() => _QrPaymentDialogState();
}

class _QrPaymentDialogState extends State<QrPaymentDialog> {
  Json? payment;
  Timer? timer;
  bool busy = true, checking = false, finished = false;
  String? error, feedback;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(onDataChanged);
    start();
  }

  @override
  void dispose() {
    timer?.cancel();
    widget.state.removeListener(onDataChanged);
    super.dispose();
  }

  void onDataChanged() {
    if (!busy && !checking && !finished && payment?['status'] == 'pending') {
      unawaited(refreshPayment());
    }
  }

  Future<void> accept(Json next) async {
    if (!mounted || finished) {
      return;
    }
    setState(() {
      payment = next;
      error = null;
    });
    if (next['status'] == 'paid' && next['invoice'] is Map) {
      finished = true;
      timer?.cancel();
      await widget.state.refresh();
      if (mounted) {
        Navigator.pop(context, Map<String, dynamic>.from(next['invoice'] as Map));
      }
    }
  }

  Future<void> start() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Nếu đóng hộp thoại rồi mở lại, tiếp tục phiên cũ thay vì sinh QR thứ hai.
      final current = await widget.state.api.request('/api/payments/order/${widget.request['orderId']}/current');
      final next = current['payment'] is Map ? Map<String, dynamic>.from(current['payment'] as Map) : await widget.state.api.postOnce('/api/payments', widget.request);
      await accept(next);
      if (mounted && !finished) {
        timer?.cancel();
        timer = Timer.periodic(const Duration(seconds: 3), (_) => refreshPayment());
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> refreshPayment() async {
    if (payment == null || busy || checking || finished || !mounted) {
      return;
    }
    checking = true;
    try {
      final next = await widget.state.api.request('/api/payments/${payment!['id']}');
      await accept(Map<String, dynamic>.from(next as Map));
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      checking = false;
    }
  }

  Future<void> simulate(String scenario) async {
    if (payment == null || busy) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.state.api.postOnce('/api/payments/${payment!['id']}/simulate', {'scenario': scenario});
      if (mounted) {
        setState(() => feedback = result['event']['message'].toString());
      }
      await accept(Map<String, dynamic>.from(result['payment'] as Map));
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> cancel() async {
    setState(() => busy = true);
    try {
      await widget.state.api.request('/api/payments/${payment!['id']}/cancel', body: {});
      await widget.state.refresh();
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = payment?['status'] == 'pending';
    final real = payment?['mode'] == 'sepay_live';
    return AlertDialog(
      title: Text(payment == null ? 'Chuẩn bị thanh toán' : '${payment!['number']} · ${payment!['tableName']}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (payment != null) ...[
                Tag(real ? 'CHỜ NGÂN HÀNG XÁC NHẬN' : 'THANH TOÁN THỬ NGHIỆM', color: real ? blue : Colors.orange),
                Text('Kênh: ${payment!['gateway'] ?? 'qr'}', style: const TextStyle(color: muted)),
                const SizedBox(height: 12),
                Text(
                  money(payment!['amount']),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: blue),
                ),
                const SizedBox(height: 12),
                if (real && payment!['qrImageUrl'] is String)
                  Image.network(
                    payment!['qrImageUrl'] as String,
                    width: 230,
                    height: 230,
                    errorBuilder: (context, error, stackTrace) => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Không tải được ảnh QR. Kiểm tra Internet hoặc dùng thông tin chuyển khoản bên dưới.', textAlign: TextAlign.center),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (_, constraints) {
                      final size = constraints.maxWidth < 230 ? constraints.maxWidth : 230.0;
                      return CustomPaint(size: Size.square(size), painter: _DemoQrPainter(payment!['qrText'] as String));
                    },
                  ),
                if (real) ...[
                  const SizedBox(height: 10),
                  Text('${payment!['bankCode']} · ${payment!['accountNumber']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(payment!['accountName']?.toString() ?? '', style: const TextStyle(color: muted)),
                ],
                const SizedBox(height: 10),
                SelectableText(payment!['memo'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  pending ? 'Đang chờ xác nhận · hiệu lực 15 phút' : 'Phiên đã hết hạn hoặc đã hủy',
                  style: const TextStyle(color: muted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  real
                      ? 'Chỉ hoàn tất khi SePay gửi giao dịch đã xác thực, khớp đúng tài khoản, số tiền và nội dung. Đừng giao hàng theo ảnh chụp chuyển khoản.'
                      : 'QR này chứa dữ liệu demo, không chuyển tiền ngân hàng. Số tiền lấy từ phiên đã tạo và được giữ cố định.',
                  style: TextStyle(color: muted, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
                if (payment!['canSimulate'] == true && pending) ...[
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: busy ? null : () => simulate('matched'),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Giả lập nhận đủ tiền'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton(onPressed: busy ? null : () => simulate('underpaid'), child: const Text('Thử chuyển thiếu')),
                      OutlinedButton(onPressed: busy ? null : () => simulate('wrong_memo'), child: const Text('Thử sai nội dung')),
                    ],
                  ),
                ] else if (pending) ...[
                  const SizedBox(height: 12),
                  Text(
                    real ? 'Đang đợi ngân hàng gửi xác nhận tới gian hàng.' : 'Dùng mã đối soát và số tiền trên để tạo giao dịch ở SePay Test mode.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
              if (busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
              if (feedback != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(feedback!, textAlign: TextAlign.center),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!, style: const TextStyle(color: Colors.red)),
                ),
              if (payment == null && !busy) TextButton(onPressed: start, child: const Text('Thử lại')),
            ],
          ),
        ),
      ),
      actions: [
        if (payment != null) TextButton(onPressed: busy ? null : cancel, child: const Text('Hủy phiên QR')),
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Đóng')),
      ],
    );
  }
}

// Vẽ QR từ dữ liệu ngay trên thiết bị, không cần gọi dịch vụ ảnh bên ngoài.
class _DemoQrPainter extends CustomPainter {
  _DemoQrPainter(this.data) : image = qr.QrImage(qr.QrCode(6, qr.QrErrorCorrectLevel.M)..addData(data));
  final String data;
  final qr.QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final cell = size.width / (image.moduleCount + 8);
    final paint = Paint()
      ..color = const Color(0xFF163B32)
      ..isAntiAlias = false;
    for (var y = 0; y < image.moduleCount; y++) {
      for (var x = 0; x < image.moduleCount; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(Rect.fromLTWH((x + 4) * cell, (y + 4) * cell, cell, cell), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DemoQrPainter oldDelegate) => oldDelegate.data != data;
}
