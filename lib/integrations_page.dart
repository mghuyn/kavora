import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'invoice_receipt.dart' as receipt;
import 'state.dart';
import 'ui.dart';

const _statusNames = {
  'demo': 'Giả lập',
  'configured': 'Đã cấu hình',
  'missing_config': 'Chưa cấu hình',
  'test': 'Test mode',
  'disabled': 'Chưa hỗ trợ',
  'pending': 'Đang chờ',
  'paid': 'Đã thanh toán',
  'expired': 'Hết hạn',
  'cancelled': 'Đã hủy',
  'needs_review': 'Cần đối soát',
  'ignored': 'Bỏ qua',
  'sending': 'Đang gửi',
  'sent': 'Đã gửi',
  'failed': 'Gửi lỗi',
};
const _nextServices = <String, List<String>>{
  'Thanh toán mở rộng': ['Casso', 'MoMo', 'ZaloPay', 'VNPay QR'],
  'Chăm sóc khách hàng': ['Zalo Mini App', 'Zalo ZNS'],
  'Phân tích dữ liệu': ['BigQuery', 'Redshift', 'Power BI', 'Looker Studio'],
  'Giao nhận & tổng đài': ['GrabFood', 'ShopeeFood', 'AhaMove', 'Lalamove', 'Cloud PBX / SIP'],
  'Thiết bị & hạ tầng': ['Cloud Printer', 'Viettel S-Invoice', 'M-Invoice', 'VNPT Invoice', 'Bán hàng hoàn toàn ngoại tuyến'],
};

class IntegrationsPage extends StatefulWidget {
  const IntegrationsPage({super.key, required this.state});
  final AppState state;
  @override
  State<IntegrationsPage> createState() => _IntegrationsPageState();
}

class _IntegrationsPageState extends State<IntegrationsPage> {
  Json? data;
  String? error;
  Timer? timer;
  bool loading = false, busy = false;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (loading || !mounted) {
      return;
    }
    loading = true;
    try {
      final result = await widget.state.api.request('/api/integrations');
      if (mounted) {
        setState(() {
          data = Map<String, dynamic>.from(result as Map);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      loading = false;
    }
  }

  List<Json> rows(String key) => (data?[key] as List? ?? []).map((row) => Map<String, dynamic>.from(row as Map)).toList();
  Widget badge(String status) => Tag(
    _statusNames[status] ?? status,
    color: ['failed', 'needs_review'].contains(status)
        ? Colors.deepOrange
        : ['sent', 'paid', 'configured'].contains(status)
        ? blue
        : muted,
  );

  Future<void> act(String path, Json body, {String message = 'Đã ghi nhận yêu cầu.'}) async {
    if (busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final result = await widget.state.api.postOnce(path, body);
      await load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['event']?['duplicate'] == true ? 'Đã nhận sự kiện lặp; không tạo thêm hóa đơn.' : message)));
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<bool> confirmExternal({bool retry = false}) async {
    if (!retry && (data?['notificationProvider'] ?? 'demo') == 'demo') {
      return true;
    }
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(retry ? 'Thử gửi lại thông báo?' : 'Gửi thông báo ra nhóm?'),
            content: Text(
              retry
                  ? 'Kiểm tra nhóm trước khi thử lại. Nếu lần trước bị mất phản hồi, nhóm có thể đã nhận được tin.'
                  : 'Tin sẽ được gửi tới kênh ${data?['notificationProvider']} đã cấu hình cho gian hàng này.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Quay lại')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Gửi')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> sendTest() async {
    if (!await confirmExternal() || !mounted) {
      return;
    }
    await act('/api/integrations/notifications/test', {}, message: 'Đã xếp tin thử vào hàng đợi. Xem kết quả trong nhật ký.');
  }

  Future<void> sendSummary() async {
    final date = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime.now());
    if (date == null || !mounted) {
      return;
    }
    if (!await confirmExternal() || !mounted) {
      return;
    }
    await act('/api/integrations/summary', {'date': DateFormat('yyyy-MM-dd').format(date)}, message: 'Đã xếp tổng kết doanh thu vào hàng đợi.');
  }

  Future<void> previewQr() async {
    setState(() => busy = true);
    try {
      final result = await widget.state.api.request('/api/integrations/vietqr/preview', body: {});
      final image = base64Decode((result['qrDataUrl'] as String).split(',').last);
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('VietQR đã phản hồi thành công'),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.memory(image, width: 280),
                  const SizedBox(height: 12),
                  const Text('Đây là QR tài khoản ngân hàng đã cấu hình, số tiền 1.000đ. Gọi thử này không tạo hay đóng hóa đơn; không cần chuyển tiền.'),
                ],
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Đóng'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> paymentDetails(Json payment) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${payment['number']} · ${payment['tableName']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              badge(payment['status'] as String),
              const SizedBox(height: 14),
              Text('Số tiền: ${money(payment['amount'])}'),
              SelectableText('Nội dung: ${payment['memo']}'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (payment['invoice'] is Map)
                    FilledButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('Xem hóa đơn'),
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await receipt.showInvoiceReceipt(
                          context,
                          Map<String, dynamic>.from(payment['invoice'] as Map),
                          shopName: widget.state.data?['shop']?['name']?.toString() ?? 'KAVORA',
                        );
                      },
                    ),
                  if (payment['status'] == 'pending' || payment['status'] == 'expired')
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        act('/api/payments/${payment['id']}/cancel', {});
                      },
                      child: const Text('Hủy phiên QR'),
                    ),
                  if (payment['status'] == 'paid' && payment['canSimulate'] == true)
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        act('/api/payments/${payment['id']}/simulate', {'scenario': 'duplicate'});
                      },
                      child: const Text('Thử gửi lặp giao dịch'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget serviceTab() => ListView(
    children: [
      const Panel(child: Text('Vào Bán hàng → Thanh toán → QR tự động để thử toàn bộ luồng. Mã QR demo không chuyển tiền thật.')),
      const SizedBox(height: 14),
      ...rows('services').map(
        (service) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(service['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    badge(service['status'] as String),
                  ],
                ),
                const SizedBox(height: 8),
                Text(service['detail'] as String, style: const TextStyle(color: muted)),
                if (service['name'] == 'VietQR' && data?['canPreviewVietQr'] == true)
                  TextButton.icon(onPressed: busy ? null : previewQr, icon: const Icon(Icons.qr_code_2), label: const Text('Gọi thử API tạo QR')),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      const Text('Các kết nối đối tác còn cần triển khai thật', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      ..._nextServices.entries.map(
        (entry) => Card(
          child: ExpansionTile(
            title: Text(entry.key),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Wrap(spacing: 7, runSpacing: 7, children: entry.value.map((name) => Tag(name, color: muted)).toList()),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      SelectableText('Mã cấu hình gian hàng: ${data?['shopId'] ?? ''}', style: const TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 8),
      const Text('Hướng dẫn cấu hình ở README. Khóa dịch vụ chỉ đặt trong backend/.env.', style: TextStyle(color: muted, fontSize: 12)),
    ],
  );

  Widget transactionTab() => ListView(
    children: [
      const Text('Phiên thanh toán gần nhất', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      if (rows('payments').isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Text('Chưa có phiên QR. Tạo một phiên tại màn hình Bán hàng.')),
      ...rows('payments').map(
        (payment) => Card(
          child: ListTile(
            onTap: () => paymentDetails(payment),
            leading: const Icon(Icons.qr_code_2_rounded, color: blue),
            title: Text('${payment['number']} · ${payment['tableName']}'),
            subtitle: Text('${money(payment['amount'])} · ${_statusNames[payment['status']]}'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Text('Nhật ký đối soát · 20 sự kiện gần nhất', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      ...rows('events').map(
        (event) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [badge(event['status'] as String), const SizedBox(height: 6), Text('${money(event['amount'])} · ${event['message']}')],
            ),
          ),
        ),
      ),
    ],
  );

  Widget notificationTab() => ListView(
    children: [
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kênh: ${data?['notificationProvider'] ?? 'demo'}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(data?['notificationProvider'] == 'demo' ? 'Tin được ghi vào nhật ký giả lập, chưa gửi ra ngoài.' : 'Tin sẽ gửi vào nhóm đã cấu hình riêng cho gian hàng.'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(onPressed: busy || data?['supported'] != true ? null : sendTest, icon: const Icon(Icons.send_outlined), label: const Text('Gửi tin thử')),
                OutlinedButton.icon(
                  onPressed: busy || data?['supported'] != true ? null : sendSummary,
                  icon: const Icon(Icons.summarize_outlined),
                  label: const Text('Tổng kết doanh thu'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (rows('notifications').isEmpty) const Padding(padding: EdgeInsets.all(18), child: Text('Chưa có thông báo. Thử tạo order hoặc gửi tin thử.')),
      ...rows('notifications').map(
        (notice) => Card(
          child: ExpansionTile(
            title: Text((notice['message'] as String).split('\n').first),
            subtitle: Text('${_statusNames[notice['status']]} · ${notice['channel']}'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(notice['message'] as String),
                    if (notice['error'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(notice['error'].toString(), style: const TextStyle(color: Colors.deepOrange)),
                      ),
                    if (notice['status'] == 'failed')
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (await confirmExternal(retry: true) && mounted) {
                                  await act('/api/integrations/notifications/${notice['id']}/retry', {});
                                }
                              },
                        child: const Text('Thử gửi lại'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Column(
      children: [
        PageTitle(
          'Kết nối & đối soát',
          action: IconButton(onPressed: busy ? null : load, tooltip: 'Làm mới', icon: const Icon(Icons.refresh)),
        ),
        if (busy || (data == null && error == null)) const LinearProgressIndicator(minHeight: 2),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        const TabBar(
          tabs: [
            Tab(text: 'Dịch vụ'),
            Tab(text: 'Giao dịch'),
            Tab(text: 'Thông báo'),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(child: TabBarView(children: [serviceTab(), transactionTab(), notificationTab()])),
      ],
    ),
  );
}
