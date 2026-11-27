import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'design_widgets.dart';
import 'invoice_receipt.dart' as receipt;
import 'state.dart';
import 'qr_payment_dialog.dart';
import 'ui.dart';

class KitchenPage extends StatefulWidget {
  final AppState state;
  const KitchenPage({super.key, required this.state});
  @override
  State<KitchenPage> createState() => _KitchenPageState();
}

class _KitchenPageState extends State<KitchenPage> {
  String filter = 'all';
  AppState get s => widget.state;

  static const activeStatuses = {'pending', 'preparing', 'ready'};
  static const completedStatuses = {'served', 'cancelled'};

  bool matchesStatus(dynamic status, String selected) {
    if (selected == 'all') return activeStatuses.contains(status);
    if (selected == 'history') return completedStatuses.contains(status);
    return status == selected;
  }

  List<Json> visibleItems(Json order, String selected) {
    return (order['items'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => matchesStatus(item['status'], selected))
        .toList();
  }

  String filterLabel(String selected) => switch (selected) {
    'all' => 'Đang xử lý',
    'pending' => 'Chờ pha chế',
    'preparing' => 'Đang pha chế',
    'ready' => 'Chờ phục vụ',
    'history' => 'Đã xử lý',
    _ => statuses[selected] ?? selected,
  };

  Future<void> editItem(Json order, Json item) async {
    String quantity = '${item['quantity']}';
    String note = item['note']?.toString() ?? '';
    final form = GlobalKey<FormState>();
    final data = await showDialog<Json>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text('Sửa ${item['name']}'),
        content: SizedBox(
          width: 350,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: quantity,
                  onChanged: (value) => quantity = value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Số lượng'),
                  validator: (value) {
                    final n = int.tryParse(value ?? '');
                    return n == null || n < 1 || n > 100
                        ? 'Nhập số nguyên từ 1 đến 100'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: note,
                  onChanged: (value) => note = value,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Ghi chú'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(c, {
                  'quantity': int.parse(quantity),
                  'note': note.trim(),
                });
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (data != null && mounted) {
      await guarded(
        context,
        () => s.mutate('item.edit', {
          'orderId': order['id'],
          'itemId': item['id'],
          'version': order['version'],
          ...data,
        }),
      );
    }
  }

  Future<void> update(Json o, Json item, String next) async {
    String? reason;
    if (next == 'cancelled') {
      reason = await askText(context, 'Lý do hủy món');
      if (reason == null) return;
    }
    if (!mounted) return;
    await guarded(
      context,
      () => s.mutate('item.status', {
        'orderId': o['id'],
        'itemId': item['id'],
        'version': o['version'],
        'status': next,
        'reason': ?reason,
      }),
    );
  }

  Widget card(Json o) {
    final items = visibleItems(o, filter);
    final needsPreparation = items.any(
      (item) => item['status'] == 'pending' || item['status'] == 'preparing',
    );
    final readyToServe = items.any((item) => item['status'] == 'ready');
    final created = DateTime.tryParse(o['createdAt']?.toString() ?? '');
    final minutes = created == null
        ? 0
        : DateTime.now().difference(created).inMinutes;
    final elapsed = minutes < 0 ? 0 : minutes;
    final accent = needsPreparation && created != null && elapsed > 15
        ? gold
        : blue;
    // createdAt is the order timestamp, not the preparation time of each item.
    final badgeText = needsPreparation
        ? (created == null ? 'Đang xử lý' : 'Đơn $elapsed phút')
        : readyToServe
        ? 'Chờ phục vụ'
        : 'Đã xử lý';
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: accent),
          Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        o['tableName'].toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Tag(badgeText, color: accent),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Đơn ${shortCode(o['id']).toUpperCase()} · ${items.length} dòng món',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
                const Divider(height: 25),
                ...items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 31,
                              height: 31,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF3EC),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                '${item['quantity']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: blue,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['name'].toString(),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.35,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    statuses[item['status']] ?? '',
                                    style: TextStyle(
                                      color: statusColor(item['status']),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (item['note']?.toString().isNotEmpty == true)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF5E8),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              item['note'],
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF966128),
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (item['status'] == 'pending' && s.can('order'))
                              OutlinedButton(
                                onPressed: s.busy
                                    ? null
                                    : () => editItem(o, item),
                                child: const Text('Sửa món'),
                              ),
                            if (item['status'] == 'pending' && s.can('prepare'))
                              FilledButton.icon(
                                onPressed: s.busy
                                    ? null
                                    : () => update(o, item, 'preparing'),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 17,
                                ),
                                label: const Text('Bắt đầu'),
                              ),
                            if (item['status'] == 'preparing' &&
                                s.can('prepare'))
                              FilledButton.icon(
                                onPressed: s.busy
                                    ? null
                                    : () => update(o, item, 'ready'),
                                icon: const Icon(Icons.check_rounded, size: 17),
                                label: const Text('Món đã xong'),
                              ),
                            if (item['status'] == 'ready' && s.can('serve'))
                              FilledButton.icon(
                                onPressed: s.busy
                                    ? null
                                    : () => update(o, item, 'served'),
                                icon: const Icon(
                                  Icons.room_service_outlined,
                                  size: 17,
                                ),
                                label: const Text('Đã giao khách'),
                              ),
                            if (item['status'] == 'pending' && s.can('cancel'))
                              TextButton(
                                onPressed: s.busy
                                    ? null
                                    : () => update(o, item, 'cancelled'),
                                child: const Text(
                                  'Hủy món',
                                  style: TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = s.rows('orders');
    final orders = all.where((o) => visibleItems(o, filter).isNotEmpty).toList()
      ..sort(
        (a, b) => filter == 'history'
            ? b['createdAt'].toString().compareTo(a['createdAt'].toString())
            : a['createdAt'].toString().compareTo(b['createdAt'].toString()),
      );
    int count(String status) =>
        all.where((o) => visibleItems(o, status).isNotEmpty).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Bếp & phục vụ', ''),
        CollapsibleFilters(
          key: const ValueKey('kitchen-filters'),
          title: 'Lọc trạng thái',
          summary: '${orders.length} đơn',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final v in [
                      'all',
                      'pending',
                      'preparing',
                      'ready',
                      'history',
                    ])
                      FilterPill(
                        filterLabel(v),
                        count: count(v),
                        selected: filter == v,
                        onTap: () => setState(() => filter = v),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth < 650
                  ? 1
                  : box.maxWidth < 1020
                  ? 2
                  : 3;
              final width = (box.maxWidth - 16 * (columns - 1)) / columns;
              return ListView(
                children: [
                  if (orders.isEmpty)
                    EmptyContent(
                      filter == 'history'
                          ? 'Chưa có món đã xử lý'
                          : 'Không có món cần xử lý',
                      '',
                      icon: Icons.soup_kitchen_outlined,
                    ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: orders
                        .map((o) => SizedBox(width: width, child: card(o)))
                        .toList(),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

Future<void> showPayment(BuildContext context, AppState s, Json order) async {
  final invoice = await showDialog<Json>(
    context: context,
    builder: (_) => PaymentDialog(state: s, order: order),
  );
  if (invoice != null && context.mounted) {
    await receipt.showInvoiceReceipt(context, {
      ...invoice,
      'cashierName': s.user['name']?.toString() ?? '',
    }, shopName: s.data?['shop']?['name']?.toString() ?? 'KAVORA');
  }
}

class PaymentDialog extends StatefulWidget {
  final AppState state;
  final Json order;
  const PaymentDialog({super.key, required this.state, required this.order});
  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final discount = TextEditingController(text: '0');
  final reason = TextEditingController();
  late final received = TextEditingController(
    text: '${widget.order['subtotal']}',
  );
  String method = 'cash';
  String? customerId, voucherCode;
  String gateway = 'qr';
  bool get liveBankTransfer =>
      widget.state.data?['paymentMode'] == 'sepay_live';
  List<Json> get memberVouchers {
    final customers = widget.state
        .rows('customers')
        .where((c) => c['id'] == customerId);
    final memberId = customers.isEmpty ? null : customers.first['memberId'];
    return memberId == null
        ? []
        : widget.state
              .rows('vouchers')
              .where((v) => v['memberId'] == memberId)
              .toList();
  }

  int get voucherAmount {
    final selected = memberVouchers.where((v) => v['code'] == voucherCode);
    return selected.isEmpty ? 0 : (selected.first['amount'] as num).toInt();
  }

  bool confirmed = false, busy = false;
  Json? qr;
  int get due =>
      (widget.order['subtotal'] as int) -
      (int.tryParse(discount.text) ?? 0) -
      voucherAmount;
  @override
  void dispose() {
    discount.dispose();
    reason.dispose();
    received.dispose();
    super.dispose();
  }

  Future<void> pay() async {
    setState(() => busy = true);
    try {
      if (method == 'qr_auto') {
        final result = await showDialog<Json>(
          context: context,
          barrierDismissible: false,
          builder: (_) => QrPaymentDialog(
            state: widget.state,
            request: {
              'orderId': widget.order['id'],
              'version': widget.order['version'],
              'discount': int.tryParse(discount.text) ?? -1,
              'discountReason': reason.text,
              'customerId': customerId,
              'voucherCode': voucherCode,
              'gateway': gateway,
            },
          ),
        );
        if (mounted && result != null) {
          Navigator.pop(context, result);
        }
        return;
      }
      final result = await widget.state.mutate('order.pay', {
        'orderId': widget.order['id'],
        'version': widget.order['version'],
        'method': method,
        'discount': int.tryParse(discount.text) ?? -1,
        'discountReason': reason.text,
        'received': int.tryParse(received.text) ?? -1,
        'transferConfirmed': confirmed,
        'customerId': customerId,
        'voucherCode': voucherCode,
      });
      if (!mounted) return;
      Navigator.pop(context, Map<String, dynamic>.from(result));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Thanh toán · ${widget.order['tableName']}'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.state.rows('customers').isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: customerId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Khách hàng (tùy chọn)',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Khách lẻ')),
                  ...widget.state
                      .rows('customers')
                      .where((c) => c['active'] == true)
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c['id'] as String,
                          child: Text(
                            '${c['name']} · ${c['phone']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                ],
                onChanged: (v) => setState(() {
                  customerId = v == '' ? null : v;
                  voucherCode = null;
                  qr = null;
                }),
              ),
              const SizedBox(height: 14),
            ],
            if (memberVouchers.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey(customerId),
                initialValue: voucherCode,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Voucher thành viên',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Không dùng voucher'),
                  ),
                  ...memberVouchers.map(
                    (v) => DropdownMenuItem(
                      value: v['code'] as String,
                      child: Text('${v['code']} · ${money(v['amount'])}'),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() {
                  voucherCode = value == '' ? null : value;
                  qr = null;
                }),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              'Tạm tính ${money(widget.order['subtotal'])}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            if (widget.state.can('discount')) ...[
              TextField(
                controller: discount,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {
                  qr = null;
                  confirmed = false;
                }),
                decoration: const InputDecoration(labelText: 'Giảm giá (VNĐ)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reason,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Lý do giảm giá'),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Cần thu')),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      money(due),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 24,
                        color: blue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in <(String, String, IconData)>[
                  ('cash', 'Tiền mặt', Icons.payments_outlined),
                  (
                    'qr_auto',
                    liveBankTransfer ? 'QR ngân hàng' : 'QR tự động · Demo',
                    Icons.qr_code_2_rounded,
                  ),
                  if (!liveBankTransfer)
                    (
                      'bank_transfer',
                      'Chuyển khoản thủ công',
                      Icons.account_balance_outlined,
                    ),
                ])
                  ChoiceChip(
                    label: Text(option.$2),
                    avatar: Icon(option.$3, size: 17),
                    selected: method == option.$1,
                    onSelected: busy
                        ? null
                        : (_) => setState(() {
                            method = option.$1;
                            confirmed = false;
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (method == 'cash') ...[
              TextField(
                controller: received,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Tiền khách đưa (VNĐ)',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Tiền trả lại: ${money((int.tryParse(received.text) ?? 0) - due)}',
                style: const TextStyle(color: muted),
              ),
            ] else if (method == 'qr_auto') ...[
              DropdownButtonFormField<String>(
                initialValue: gateway,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kênh thanh toán'),
                items: [
                  DropdownMenuItem(
                    value: 'qr',
                    child: Text(
                      liveBankTransfer
                          ? 'Chuyển khoản VietQR · SePay'
                          : 'QR thử nghiệm',
                    ),
                  ),
                  if (widget.state.data?['gateways']?['momo'] == true)
                    const DropdownMenuItem(
                      value: 'momo',
                      child: Text('MoMo · đối tác'),
                    ),
                  if (widget.state.data?['gateways']?['vnpay'] == true)
                    const DropdownMenuItem(
                      value: 'vnpay',
                      child: Text('VNPay · đối tác'),
                    ),
                  if (!liveBankTransfer) ...const [
                    DropdownMenuItem(
                      value: 'momo_demo',
                      child: Text('MoMo · giả lập'),
                    ),
                    DropdownMenuItem(
                      value: 'zalopay_demo',
                      child: Text('ZaloPay · giả lập'),
                    ),
                    DropdownMenuItem(
                      value: 'vnpay_demo',
                      child: Text('VNPay · giả lập'),
                    ),
                  ],
                ],
                onChanged: (value) => setState(() => gateway = value ?? 'qr'),
              ),
              const SizedBox(height: 12),
              Panel(
                child: Text(
                  gateway == 'momo' || gateway == 'vnpay'
                      ? 'Chỉ đóng hóa đơn sau khi đối tác gửi xác nhận hợp lệ. Trên điện thoại có thể mở cổng thanh toán.'
                      : liveBankTransfer
                      ? 'Mã QR điền sẵn tài khoản, số tiền và nội dung. Hóa đơn chỉ đóng khi SePay gửi xác nhận hợp lệ.'
                      : 'Tạo phiên QR để thử nhận tiền và tự đóng hóa đơn. Chuyển thiếu hoặc sai nội dung sẽ không đóng bill.',
                ),
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        final result = await guarded(
                          context,
                          () => widget.state.api.request(
                            '/api/qr/${widget.order['id']}?discount=${int.tryParse(discount.text) ?? 0}&customerId=${Uri.encodeQueryComponent(customerId ?? '')}&voucherCode=${Uri.encodeQueryComponent(voucherCode ?? '')}',
                          ),
                        );
                        if (result != null && mounted) {
                          setState(
                            () => qr = Map<String, dynamic>.from(result),
                          );
                        }
                      },
                icon: const Icon(Icons.qr_code),
                label: const Text('Hiện mã QR ngân hàng'),
              ),
              if (qr != null)
                Center(
                  child: Image.network(
                    qr!['url'],
                    width: 240,
                    errorBuilder: (_, _, _) =>
                        const Text('Không tải được ảnh QR.'),
                  ),
                ),
              const SizedBox(height: 10),
              const Text(
                'Kiểm tra tài khoản ngân hàng trước khi xác nhận. Mã QR không tự xác minh giao dịch.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: confirmed,
                onChanged: busy
                    ? null
                    : (v) => setState(() => confirmed = v ?? false),
                title: const Text(
                  'Đã nhận đủ tiền chuyển khoản',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        onPressed: busy || (method == 'bank_transfer' && !confirmed)
            ? null
            : pay,
        child: Text(
          busy
              ? 'Đang xử lý…'
              : method == 'qr_auto'
              ? 'Mở phiên thanh toán QR'
              : 'Xác nhận thanh toán',
        ),
      ),
    ],
  );
}

class InvoicePage extends StatefulWidget {
  final AppState state;
  const InvoicePage({super.key, required this.state});
  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  late final from = TextEditingController(
    text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
  );
  late final to = TextEditingController(
    text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
  );
  List<Json> invoices = [];
  String search = '';
  String? error;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final data = await widget.state.api.request(
        '/api/invoices?from=${from.text}&to=${to.text}',
      );
      if (mounted) {
        setState(() {
          invoices = (data as List)
              .map((x) => Map<String, dynamic>.from(x))
              .toList();
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> chooseDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => controller.text = DateFormat('yyyy-MM-dd').format(picked));
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = invoices
        .where(
          (i) => '${i['number']} ${i['tableName']}'.toLowerCase().contains(
            search.toLowerCase(),
          ),
        )
        .toList();
    final total = invoices.fold<num>(
      0,
      (sum, i) => sum + ((i['total'] as num?) ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'Hóa đơn',
          '',
          action: IconButton.outlined(
            tooltip: 'Làm mới',
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              CollapsibleFilters(
                key: const ValueKey('invoice-filters'),
                title: 'Tổng quan & tra cứu',
                summary: '${filtered.length} hóa đơn',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SummaryStrip(
                      items: [
                        (
                          'Hóa đơn trong kỳ',
                          '${invoices.length}',
                          Icons.receipt_long_outlined,
                          blue,
                        ),
                        (
                          'Tổng giá trị',
                          money(total),
                          Icons.payments_outlined,
                          gold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 160,
                          child: TextField(
                            controller: from,
                            readOnly: true,
                            onTap: () => chooseDate(from),
                            decoration: const InputDecoration(
                              labelText: 'Từ ngày',
                              suffixIcon: Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: TextField(
                            controller: to,
                            readOnly: true,
                            onTap: () => chooseDate(to),
                            decoration: const InputDecoration(
                              labelText: 'Đến ngày',
                              suffixIcon: Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: loading ? null : load,
                          icon: const Icon(Icons.search_rounded, size: 18),
                          label: const Text('Tra cứu'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      initialValue: search,
                      onChanged: (v) => setState(() => search = v),
                      decoration: const InputDecoration(
                        hintText: 'Tìm theo mã hóa đơn hoặc bàn',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              if (loading) const LinearProgressIndicator(minHeight: 2),
              if (!loading && error == null && filtered.isEmpty)
                const EmptyContent(
                  'Chưa có hóa đơn phù hợp',
                  'Thử chọn khoảng ngày khác hoặc từ khóa khác.',
                  icon: Icons.receipt_long_outlined,
                ),
              ...filtered.map((i) {
                final date = DateTime.tryParse(
                  i['createdAt']?.toString() ?? '',
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: InkWell(
                      onTap: () => receipt.showInvoiceReceipt(
                        context,
                        i,
                        shopName:
                            widget.state.data?['shop']?['name']?.toString() ??
                            'KAVORA',
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2EB),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.receipt_long_outlined,
                                    color: blue,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        i['number']?.toString() ?? '',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${i['tableName']} · ${date == null ? '' : DateFormat('dd/MM · HH:mm').format(date.toLocal())}',
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: muted,
                                  size: 21,
                                ),
                              ],
                            ),
                            const SizedBox(height: 15),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Thu ngân: ${i['cashierName'] ?? i['userId']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: muted,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  money(i['total']),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: blue,
                                    letterSpacing: -.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}
