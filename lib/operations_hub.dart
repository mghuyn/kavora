import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';
import 'operation_form.dart';
import 'offline_drafts.dart';

const _labels = {
  'draft': 'Đang soạn',
  'dispatched': 'Đang chuyển',
  'received': 'Đã nhận',
  'cancelled': 'Đã hủy',
  'working': 'Đang làm',
  'submitted': 'Chờ duyệt',
  'approved': 'Đã duyệt',
  'available': 'Chưa dùng',
  'used': 'Đã dùng',
  'accepted': 'Đã vào bếp',
  'driver_assigned': 'Có tài xế',
  'picked_up': 'Đang giao',
  'delivered': 'Đã giao',
  'queued': 'Chờ xử lý',
  'failed': 'Thử thất bại',
  'completed': 'Hoàn tất giả lập',
  'owner': 'Chủ chuỗi',
  'regional': 'Quản lý vùng',
  'branch': 'Quản lý chi nhánh',
  'employee': 'Nhân viên',
};

class OperationsHub extends StatefulWidget {
  const OperationsHub({super.key, required this.state});
  final AppState state;
  @override
  State<OperationsHub> createState() => _OperationsHubState();
}

class _OperationsHubState extends State<OperationsHub> {
  Json? data, analytics, payroll;
  String? error;
  bool busy = false, loading = false;
  Timer? timer;
  List<Json> drafts = [];
  late final OfflineDrafts queue;

  @override
  void initState() {
    super.initState();
    queue = OfflineDrafts(widget.state.user['shopId'].toString(), widget.state.user['id'].toString());
    load();
    readDrafts();
    timer = Timer.periodic(const Duration(seconds: 20), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  List<Json> rows(String key) => (data?[key] as List? ?? []).map((r) => Map<String, dynamic>.from(r as Map)).toList();
  bool can(String p) => data?['permissions']?[p] == true;
  String name(String collection, dynamic id, [String field = 'name']) {
    for (final row in rows(collection)) {
      if (row['id'] == id) {
        return row[field]?.toString() ?? '';
      }
    }
    return id?.toString() ?? '';
  }

  String branch(dynamic id) => name('branches', id);
  String get home => data?['homeShopId']?.toString() ?? '';
  Map<String, String> get branchOptions => {for (final b in rows('branches').where((b) => b['accessible'] == true)) b['id'].toString(): b['name'].toString()};
  Tag status(dynamic value) => Tag(_labels[value] ?? value.toString(), color: ['failed', 'cancelled'].contains(value) ? Colors.deepOrange : blue);

  Future<void> load() async {
    if (loading || !mounted) {
      return;
    }
    loading = true;
    try {
      final result = await widget.state.api.request('/api/operations');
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

  Future<void> readDrafts() async {
    try {
      final result = await queue.read();
      if (mounted) {
        setState(() => drafts = result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Không đọc được bản nháp: $e');
      }
    }
  }

  void toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<Json?> act(String command, Json body, {String message = 'Đã cập nhật.'}) async {
    if (busy || !mounted) {
      return null;
    }
    setState(() => busy = true);
    try {
      final result = await widget.state.api.postOnce('/api/operations/commands/$command', body);
      await load();
      await widget.state.refresh();
      if (mounted) {
        toast(message);
      }
      return result;
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget action(String text, VoidCallback callback, {IconData icon = Icons.add}) =>
      FilledButton.icon(onPressed: busy ? null : callback, icon: Icon(icon, size: 18), label: Text(text));
  Widget heading(String title, String subtitle, List<Widget> actions) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(subtitle, style: const TextStyle(color: muted)),
          if (actions.isNotEmpty) ...[const SizedBox(height: 16), Wrap(spacing: 8, runSpacing: 8, children: actions)],
        ],
      ),
    ),
  );
  Widget empty(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 26),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted),
      ),
    ),
  );
  Widget itemCard(String title, String subtitle, dynamic value, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: ExpansionTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(padding: const EdgeInsets.only(top: 5), child: Text(subtitle)),
        leading: value == null ? null : status(value),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, runSpacing: 10, children: children),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> newTransfer() async {
    if (branchOptions.length < 2) {
      toast('Cần được cấp quyền hai chi nhánh để tạo điều chuyển.');
      return;
    }
    final form = await operationForm(context, 'Tạo phiếu điều chuyển', [
      OperationField('fromShopId', 'Kho xuất', options: branchOptions, initial: home),
      OperationField('toShopId', 'Kho nhận', options: branchOptions),
      OperationField('sku', 'Nguyên liệu', options: {for (final g in rows('ingredients')) g['sku'].toString(): '${g['sku']} · ${g['name']} (${g['unit']})'}),
      const OperationField('quantity', 'Số lượng theo đơn vị nguyên liệu', numeric: true),
      const OperationField('note', 'Lý do', initial: 'Bổ sung nguyên liệu cho chi nhánh'),
    ], note: 'Tạo phiếu chưa trừ kho. Xuất kho và xác nhận nhận hàng là hai bước riêng.');
    if (form != null) {
      await act('transfer.create', {
        ...form,
        'lines': [
          {'sku': form['sku'], 'quantity': form['quantity']},
        ],
      });
    }
  }

  Future<void> cancelTransfer(Json row) async {
    final form = await operationForm(context, 'Hủy phiếu ${row['number']}', [const OperationField('reason', 'Lý do hủy')]);
    if (form != null) {
      await act('transfer.cancel', {'id': row['id'], 'version': row['version'], ...form});
    }
  }

  Widget stockTab() => ListView(
    children: [
      heading('Kho liên chi nhánh', 'Theo dõi hàng đang chuyển, nhận đúng một lần và giữ đủ nguyên liệu cho đơn đang phục vụ.', [
        action('Điều chuyển', newTransfer, icon: Icons.swap_horiz),
      ]),
      ...rows('branches')
          .where((b) => b['accessible'] == true)
          .map(
            (b) => itemCard(b['name'].toString(), '${rows('ingredients').where((g) => g['shopId'] == b['id']).length} nguyên liệu · ${b['region']}', null, [
              for (final g in rows('ingredients').where((g) => g['shopId'] == b['id']))
                SizedBox(
                  width: 245,
                  child: ListTile(
                    dense: true,
                    title: Text('${g['sku']} · ${g['name']}'),
                    subtitle: Text('Tồn ${g['stock']} ${g['unit']}'),
                    trailing: Icon(
                      (g['stock'] as num) < (g['threshold'] as num) ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                      color: (g['stock'] as num) < (g['threshold'] as num) ? Colors.orange : blue,
                    ),
                  ),
                ),
            ]),
          ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('Phiếu điều chuyển', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      if (rows('transfers').isEmpty) empty('Chưa có phiếu. Tạo phiếu đầu tiên để thử xuất → nhận.'),
      ...rows('transfers').map(
        (r) => itemCard(r['number'].toString(), '${branch(r['fromShopId'])} → ${branch(r['toShopId'])}', r['status'], [
          for (final line in r['lines'] as List) Chip(label: Text('${line['name']} · ${line['quantity']} ${line['unit']}')),
          Text(r['note'].toString()),
          if (r['status'] == 'draft' && branchOptions.containsKey(r['fromShopId']))
            action('Xuất kho', () => act('transfer.dispatch', {'id': r['id'], 'version': r['version']}), icon: Icons.upload_outlined),
          if (r['status'] == 'dispatched' && branchOptions.containsKey(r['toShopId']))
            action('Xác nhận đã nhận', () => act('transfer.receive', {'id': r['id'], 'version': r['version']}), icon: Icons.download_done),
          if (['draft', 'dispatched'].contains(r['status']) && branchOptions.containsKey(r['fromShopId']))
            OutlinedButton(onPressed: busy ? null : () => cancelTransfer(r), child: const Text('Hủy phiếu')),
        ]),
      ),
    ],
  );

  Future<void> publishRecipe() async {
    final form = await operationForm(context, 'Đồng bộ định lượng', [
      OperationField('productId', 'Món nguồn', options: {for (final p in rows('products').where((p) => p['shopId'] == home)) p['id'].toString(): '${p['sku']} · ${p['name']}'}),
      OperationField('target', 'Chi nhánh áp dụng', options: {'all': 'Tất cả chi nhánh trong quyền của tôi', ...branchOptions}),
    ], note: 'Sao chép công thức hiện tại theo SKU. Nếu thiếu nguyên liệu hoặc vượt phần tồn khả dụng, toàn bộ lần đồng bộ được hủy.');
    if (form != null) {
      await act('recipe.publish', {
        'productId': form['productId'],
        'shopIds': form['target'] == 'all' ? branchOptions.keys.toList() : [form['target']],
      });
    }
  }

  Widget recipeTab() => ListView(
    children: [
      heading('Một công thức, nhiều chi nhánh', 'Sửa định lượng tại Thực đơn, sau đó phát hành một phiên bản dùng chung.', [
        action('Phát hành công thức', publishRecipe, icon: Icons.sync),
      ]),
      if (rows('recipeVersions').isEmpty) empty('Chưa phát hành công thức chung.'),
      ...rows('recipeVersions').map(
        (r) => itemCard('${r['sku']} · ${r['name']}', 'Phiên bản ${r['version']} · ${(r['shopIds'] as List).map(branch).join(', ')}', null, [
          for (final line in r['lines'] as List) Chip(label: Text('${line['name']} · ${line['quantity']} ${line['unit']}')),
        ]),
      ),
    ],
  );

  Future<void> newMember() async {
    final form = await operationForm(context, 'Đăng ký thành viên chuỗi', [const OperationField('name', 'Tên khách hàng'), const OperationField('phone', 'Số điện thoại')]);
    if (form != null) {
      await act('member.create', form);
    }
  }

  Future<void> callerLookup() async {
    final form = await operationForm(
      context,
      'Cuộc gọi thử',
      [const OperationField('phone', 'Số khách gọi', initial: '0901000001')],
      note: 'Nhập số để thử tìm khách và lịch sử mua. Chưa kết nối tổng đài thật.',
      submitLabel: 'Tra cứu',
    );
    if (form == null) {
      return;
    }
    try {
      final result = await widget.state.api.request('/api/operations/caller?phone=${Uri.encodeQueryComponent(form['phone'] as String)}');
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Khách đang gọi'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(result['member']?['name']?.toString() ?? 'Khách chưa đăng ký thành viên', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  for (final bill in result['invoices'] as List) ListTile(title: Text('${bill['number']} · ${money(bill['total'])}'), subtitle: Text('${bill['createdAt']}')),
                  if ((result['invoices'] as List).isEmpty) const Text('Chưa có hóa đơn trong phạm vi chi nhánh này.'),
                ],
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  Widget memberTab() => ListView(
    children: [
      heading('Thành viên dùng chung toàn chuỗi', 'Mỗi 10.000đ thanh toán tích 1 điểm. Đổi 50 điểm lấy voucher 5.000đ; chọn voucher tại màn hình thanh toán.', [
        action('Thành viên mới', newMember, icon: Icons.person_add_alt),
        action('Cuộc gọi thử', callerLookup, icon: Icons.phone_in_talk_outlined),
      ]),
      ...rows('members').map(
        (m) => itemCard('${m['code']} · ${m['name']}', '${m['phone']} · ${m['points']} điểm · Đã chi ${money(m['totalSpent'])}', null, [
          if (widget.state.can('pay') || can('manage')) action('50 điểm → 5.000đ', () => act('member.redeem', {'memberId': m['id'], 'points': 50}), icon: Icons.redeem),
          if (widget.state.can('pay') || can('manage')) action('100 điểm → 10.000đ', () => act('member.redeem', {'memberId': m['id'], 'points': 100}), icon: Icons.redeem),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    final form = await operationForm(context, 'Sửa hồ sơ thành viên', [
                      OperationField('name', 'Tên khách', initial: m['name'].toString()),
                      OperationField('phone', 'Số điện thoại', initial: m['phone'].toString()),
                    ]);
                    if (form != null) {
                      await act('member.update', {'id': m['id'], ...form});
                    }
                  },
            child: const Text('Sửa hồ sơ'),
          ),
          for (final v in rows('vouchers').where((v) => v['memberId'] == m['id'])) Chip(label: Text('${v['code']} · ${money(v['amount'])} · ${_labels[v['status']]}')),
        ]),
      ),
    ],
  );

  Future<void> checkIn() async {
    final form = await operationForm(
      context,
      'Bắt đầu ca',
      [
        OperationField(
          'shopId',
          'Chi nhánh làm việc',
          options: {for (final b in rows('branches').where((b) => (data?['workShopIds'] as List? ?? []).contains(b['id']))) b['id'].toString(): b['name'].toString()},
          initial: home,
        ),
      ],
      note: 'Thời gian chấm công lấy từ máy chủ. Chỉ mở được một ca tại một thời điểm.',
      submitLabel: 'Chấm vào',
    );
    if (form != null) {
      await act('shift.in', form);
    }
  }

  Future<void> checkOut(Json shift) async {
    final form = await operationForm(context, 'Kết thúc ca', [const OperationField('breakMinutes', 'Phút nghỉ không tính lương', numeric: true, initial: '0')]);
    if (form != null) {
      await act('shift.out', {'id': shift['id'], ...form});
    }
  }

  Future<void> rate(Json user) async {
    final form = await operationForm(context, 'Lương giờ · ${user['name']}', [
      OperationField('hourlyRate', 'VNĐ / giờ', numeric: true, initial: '${user['hourlyRate']}'),
    ], note: 'Mức mới áp dụng cho ca chấm vào sau đó. Không đổi tiền của ca cũ.');
    if (form != null) {
      await act('staff.rate', {'userId': user['id'], ...form});
    }
  }

  Future<void> grant() async {
    final form = await operationForm(context, 'Cấp quyền chuỗi', [
      OperationField(
        'userId',
        'Tài khoản',
        options: {for (final u in rows('users').where((u) => u['id'] != data?['chain']?['ownerId'])) u['id'].toString(): '${u['name']} · ${branch(u['shopId'])}'},
      ),
      const OperationField('role', 'Vai trò chuỗi', options: {'regional': 'Quản lý vùng', 'branch': 'Quản lý chi nhánh', 'employee': 'Nhân viên'}),
      OperationField('target', 'Phạm vi chi nhánh', options: {'all': 'Toàn bộ chuỗi', ...branchOptions}),
    ], note: 'Quản lý vùng thao tác trong phạm vi được cấp. Nhân viên và quản lý chi nhánh chỉ chọn gian hàng của tài khoản.');
    if (form != null) {
      await act('grant.save', {
        'userId': form['userId'],
        'role': form['role'],
        'shopIds': form['target'] == 'all' ? branchOptions.keys.toList() : [form['target']],
      });
    }
  }

  Future<void> calculatePayroll() async {
    final form = await operationForm(context, 'Tính lương dự kiến', [OperationField('month', 'Tháng YYYY-MM', initial: DateFormat('yyyy-MM').format(DateTime.now()))]);
    if (form == null) {
      return;
    }
    try {
      final result = await widget.state.api.request('/api/operations/payroll?month=${Uri.encodeQueryComponent(form['month'] as String)}');
      if (mounted) {
        setState(() => payroll = Map<String, dynamic>.from(result as Map));
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  Widget staffTab() => ListView(
    children: [
      heading('Chấm công & quyền chi nhánh', 'Ca đã chấm ra cần người quản lý khác duyệt. Lương dự kiến chỉ tính các ca đã duyệt.', [
        action('Chấm vào', checkIn, icon: Icons.login),
        if (can('manage')) action('Tính lương', calculatePayroll, icon: Icons.calculate_outlined),
        if (can('owner')) action('Phân quyền chuỗi', grant, icon: Icons.admin_panel_settings_outlined),
      ]),
      if (payroll != null)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tháng ${payroll!['month']} · ${money(payroll!['total'])}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              for (final r in payroll!['employees'] as List)
                ListTile(title: Text(r['name'].toString()), subtitle: Text('${r['minutes']} phút'), trailing: Text(money(r['amount']))),
              Text(payroll!['note'].toString(), style: const TextStyle(color: muted)),
            ],
          ),
        ),
      if (rows('shifts').isEmpty) empty('Chưa có ca làm. Bấm Chấm vào để bắt đầu.'),
      ...rows('shifts').map(
        (r) => itemCard('${r['number']} · ${name('users', r['userId'])}', '${branch(r['shopId'])} · ${r['minutes']} phút · ${money(r['wage'])}', r['status'], [
          Text('Vào: ${r['inAt']}\nRa: ${r['outAt'] ?? 'Chưa chấm ra'}'),
          if (r['status'] == 'working' && r['userId'] == widget.state.user['id']) action('Chấm ra', () => checkOut(r), icon: Icons.logout),
          if (r['status'] == 'submitted' && can('manage') && r['userId'] != widget.state.user['id'])
            action('Duyệt ca', () => act('shift.approve', {'id': r['id']}), icon: Icons.check),
        ]),
      ),
      if (can('manage'))
        ...rows('users').map(
          (u) => ListTile(
            title: Text(u['name'].toString()),
            subtitle: Text('${branch(u['shopId'])} · ${money(u['hourlyRate'])}/giờ'),
            trailing: Wrap(
              children: [
                IconButton(tooltip: 'Sửa lương giờ', onPressed: busy ? null : () => rate(u), icon: const Icon(Icons.edit_outlined)),
                if (can('owner'))
                  IconButton(
                    tooltip: 'Phân công chi nhánh làm việc',
                    icon: const Icon(Icons.storefront_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final form = await operationForm(context, 'Nơi làm việc · ${u['name']}', [
                              OperationField('target', 'Chi nhánh được chấm công', options: {'all': 'Toàn chuỗi', ...branchOptions}),
                            ], note: 'Chỉ cấp nơi chấm công, không cấp quyền xem dữ liệu bán hàng của chi nhánh khác.');
                            if (form != null) {
                              await act('staff.assign', {
                                'userId': u['id'],
                                'shopIds': form['target'] == 'all' ? branchOptions.keys.toList() : [form['target']],
                              });
                            }
                          },
                  ),
              ],
            ),
          ),
        ),
      if (can('owner'))
        ...rows('grants').map(
          (g) => ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: Text('${name('users', g['userId'])} · ${_labels[g['role']]}'),
            subtitle: Text((g['shopIds'] as List).map(branch).join(', ')),
          ),
        ),
    ],
  );

  Future<void> importDelivery() async {
    final form = await operationForm(
      context,
      'Nhận đơn giao hàng',
      [
        const OperationField(
          'provider',
          'Nguồn đơn',
          initial: 'grabfood_demo',
          options: {'grabfood_demo': 'GrabFood · giả lập', 'shopeefood_demo': 'ShopeeFood · giả lập', 'phone_demo': 'Điện thoại · giả lập'},
        ),
        OperationField('externalId', 'Mã đơn nguồn', initial: 'TEST-${DateTime.now().millisecondsSinceEpoch}'),
        OperationField(
          'productId',
          'Món',
          options: {for (final product in rows('products').where((item) => item['shopId'] == home && item['active'] == true)) product['id'].toString(): product['name'].toString()},
        ),
        const OperationField('quantity', 'Số phần', initial: '1', numeric: true),
        const OperationField('customerName', 'Tên người nhận', initial: 'Minh Anh'),
        const OperationField('phone', 'Điện thoại', initial: '0901000001'),
        const OperationField('address', 'Địa chỉ giao', initial: '25 Nguyễn Văn Cừ, TP.HCM'),
        const OperationField('destinationLat', 'Vĩ độ người nhận', initial: '10.762622', numeric: true),
        const OperationField('destinationLng', 'Kinh độ người nhận', initial: '106.660172', numeric: true),
      ],
      note:
          'Đơn sẽ đi qua Bếp. Tọa độ dùng để AhaMove báo giá; '
          'có thể lấy từ Google Maps khi chạy thật.',
    );

    if (form == null) return;

    await act('delivery.import', {
      ...form,
      'items': [
        {'productId': form['productId'], 'quantity': form['quantity']},
      ],
    });
  }

  Future<void> dispatch(Json row) async {
    final form = await operationForm(context, 'Gọi tài xế giả lập', [
      const OperationField('carrier', 'Hãng', initial: 'ahamove_demo', options: {'ahamove_demo': 'AhaMove · giả lập', 'lalamove_demo': 'Lalamove · giả lập'}),
      const OperationField('distanceKm', 'Quãng đường thử (km)', numeric: true, initial: '3'),
    ], note: 'Đây là cước giả lập trong app, không phải cước AhaMove.');

    if (form == null) return;

    await act('delivery.dispatch', {'id': row['id'], 'version': row['version'], ...form});
  }

  Future<void> estimateDelivery(Json row) async {
    if (busy) return;

    setState(() => busy = true);

    try {
      // Không truyền body ở đây: API báo giá là GET.
      final quote = await widget.state.api.request('/api/operations/deliveries/${row['id']}/estimate');

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialog) {
          return AlertDialog(
            title: const Text('Cước AhaMove dự kiến'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  money(quote['amount']),
                  style: const TextStyle(color: blue, fontSize: 27, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text('Dịch vụ: ${quote['serviceId']}'),
                Text('Quãng đường: ${quote['distanceKm'] ?? 'Chưa rõ'} km'),
                const SizedBox(height: 12),
                Text(quote['note']?.toString() ?? 'Chưa gọi tài xế và chưa tính phí vào hóa đơn.', style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Đóng'))],
          );
        },
      );
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> dispatchAhamove(Json row) async {
    if (busy) return;

    final isLive = data?['connectors']?['ahamoveMode'] == 'live';

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        return AlertDialog(
          title: Text(isLive ? 'Gọi tài xế AhaMove?' : 'Tạo đơn AhaMove staging?'),
          content: Text(isLive ? 'AhaMove sẽ nhận đơn thật. Chỉ xác nhận khi bếp đã xong món.' : 'Đây là môi trường thử nghiệm; không gọi tài xế thật.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Quay lại')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(isLive ? 'Xác nhận gọi tài xế' : 'Tạo đơn thử')),
          ],
        );
      },
    );

    if (accepted != true || !mounted) return;

    setState(() => busy = true);

    try {
      final result = await widget.state.api.postOnce('/api/operations/deliveries/${row['id']}/dispatch-ahamove', {'confirm': true});

      await load();
      await widget.state.refresh();

      if (mounted) {
        final code = result['carrierOrderId']?.toString() ?? result['externalId']?.toString();

        toast(code == null ? 'AhaMove đã nhận yêu cầu.' : 'AhaMove đã nhận đơn $code.');
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget deliveryTab() {
    return ListView(
      children: [
        heading('Đơn giao tại quán', 'Đơn vẫn qua bếp và thu ngân. Chỉ gọi AhaMove khi món đã sẵn sàng.', [
          if (can('order')) action('Nhận đơn thử', importDelivery, icon: Icons.delivery_dining),
        ]),
        if (rows('deliveries').isEmpty) empty('Chưa có đơn giao. Tạo đơn thử rồi chuẩn bị món ở Bếp.'),
        ...rows('deliveries').map(
          (row) => itemCard('${row['number']} · ${row['customerName']}', '${row['provider']} · ${row['address']}', row['status'], [
            for (final item in row['items'] as List)
              Chip(
                label: Text(
                  '${item['quantity']} × ${item['name']} · '
                  '${statuses[item['status']] ?? item['status']}',
                ),
              ),
            Text(
              'Điện thoại: ${row['phone']} · '
              'Cước giao: ${money(row['fee'] ?? 0)}',
            ),
            if (row['carrierOrderId'] != null)
              SelectableText(
                'Mã AhaMove: ${row['carrierOrderId']} · '
                '${row['driverStatus'] ?? ''}',
              ),
            if (can('order') && data?['connectors']?['ahamove'] == true)
              OutlinedButton.icon(onPressed: busy ? null : () => estimateDelivery(row), icon: const Icon(Icons.route_outlined), label: const Text('Xem cước AhaMove')),
            if (row['status'] == 'accepted' && can('manage') && data?['connectors']?['ahamove'] == true)
              action(data?['connectors']?['ahamoveMode'] == 'live' ? 'Gọi AhaMove' : 'Tạo đơn AhaMove test', () => dispatchAhamove(row), icon: Icons.two_wheeler),
            if (row['status'] == 'accepted' && can('order')) action('Giả lập tài xế', () => dispatch(row), icon: Icons.two_wheeler),
            if (['driver_assigned', 'picked_up'].contains(row['status']))
              action(
                row['status'] == 'driver_assigned' ? 'Tài xế lấy hàng' : 'Xác nhận giao xong',
                () => act('delivery.advance', {'id': row['id'], 'version': row['version']}),
                icon: Icons.check,
              ),
          ]),
        ),
      ],
    );
  }

  Future<void> loadAnalytics() async {
    final today = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today,
      initialDateRange: DateTimeRange(start: today.subtract(const Duration(days: 6)), end: today),
    );
    if (range == null) {
      return;
    }
    try {
      final from = DateFormat('yyyy-MM-dd').format(range.start), to = DateFormat('yyyy-MM-dd').format(range.end);
      final result = await widget.state.api.request('/api/operations/analytics?from=$from&to=$to');
      if (mounted) {
        setState(() => analytics = Map<String, dynamic>.from(result as Map));
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> exportAnalytics() async {
    final current = analytics;
    if (current == null || busy) return;
    setState(() => busy = true);
    try {
      await widget.state.api.postOnce('/api/operations/analytics/export', {'from': current['from'], 'to': current['to']});
      toast('Đã gửi báo cáo tới BigQuery. Kiểm tra bảng dữ liệu đã cấu hình.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget analyticsTab() => ListView(
    children: [
      heading('So sánh chi nhánh', 'Doanh thu từ hóa đơn đã chốt, tính theo ngày Việt Nam. Dữ liệu JSON có thể dùng làm nguồn cho báo cáo ngoài app.', [
        action('Chọn khoảng ngày', loadAnalytics, icon: Icons.date_range),
        if (analytics != null)
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(analytics)));
              toast('Đã sao chép dữ liệu JSON.');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Sao chép JSON'),
          ),
        if (analytics != null && data?['connectors']?['bigquery'] == true)
          OutlinedButton.icon(onPressed: busy ? null : exportAnalytics, icon: const Icon(Icons.cloud_upload_outlined), label: const Text('Gửi BigQuery')),
      ]),
      if (analytics == null) empty('Chọn khoảng ngày để xem báo cáo toàn phạm vi được cấp.'),
      if (analytics != null) ...[
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                money(analytics!['revenue']),
                style: const TextStyle(fontSize: 32, color: blue, fontWeight: FontWeight.w800),
              ),
              Text('${analytics!['count']} hóa đơn · ${analytics!['from']} → ${analytics!['to']}'),
              const SizedBox(height: 20),
              for (final b in analytics!['branches'] as List)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${b['name']} · ${money(b['revenue'])}'),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(minHeight: 16, value: (analytics!['revenue'] as num) <= 0 ? 0 : (b['revenue'] as num) / (analytics!['revenue'] as num)),
                      ),
                      const SizedBox(height: 6),
                      Text('${b['count']} bill · ${b['quantity']} phần', style: const TextStyle(color: muted)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final b in analytics!['branches'] as List)
          itemCard(b['name'].toString(), 'Món bán chạy', null, [for (final p in b['top'] as List) Chip(label: Text('${p['name']} · ${p['quantity']} phần'))]),
        const Text('Chưa có kết nối trực tiếp Power BI / Looker Studio. Doanh thu món bán chạy là trước giảm giá.', style: TextStyle(color: muted)),
      ],
    ],
  );

  Future<void> addDraft() async {
    final products = rows('products').where((p) => p['shopId'] == home && p['active'] == true).toList();
    final form = await operationForm(
      context,
      'Lưu nháp trên thiết bị',
      [
        OperationField('tableId', 'Bàn', options: {for (final t in rows('tables').where((t) => t['status'] == 'available')) t['id'].toString(): t['name'].toString()}),
        OperationField('productId', 'Món từ danh mục đã tải', options: {for (final p in products) p['id'].toString(): p['name'].toString()}),
        const OperationField('quantity', 'Số phần', initial: '1', numeric: true),
      ],
      note: 'Đây là bản nháp, chưa giữ bàn/kho và chưa gửi bếp. API kiểm tra lại khi bạn đồng bộ.',
      submitLabel: 'Lưu nháp',
    );
    if (form == null) {
      return;
    }
    final p = products.firstWhere((p) => p['id'] == form['productId']);
    try {
      await queue.add({
        'tableId': form['tableId'],
        'items': [
          {'productId': form['productId'], 'quantity': form['quantity'], 'expectedPrice': p['price']},
        ],
      }, '${name('tables', form['tableId'])} · ${form['quantity']} × ${p['name']}');
      await readDrafts();
      toast('Đã lưu nháp trên thiết bị.');
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> syncDrafts() async {
    setState(() => busy = true);
    try {
      final count = await queue.sync(widget.state.api);
      await readDrafts();
      await widget.state.refresh();
      await load();
      toast('Đã gửi $count bản nháp. Các bản còn lại giữ nguyên để xử lý.');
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

  Widget offlineTab() => ListView(
    children: [
      heading('Bản nháp khi mất kết nối', 'Sau khi tải danh mục, bạn có thể lưu order nháp cục bộ rồi gửi bù. Bản này chưa bán hàng hay thu tiền hoàn toàn ngoại tuyến.', [
        action('Lưu nháp thử', addDraft, icon: Icons.save_outlined),
        action('Gửi các bản nháp', syncDrafts, icon: Icons.cloud_upload_outlined),
      ]),
      if (drafts.isEmpty) empty('Chưa có bản nháp. Dữ liệu nháp tách theo tài khoản và gian hàng.'),
      ...drafts.map(
        (d) => Card(
          child: ListTile(
            title: Text(d['label'].toString()),
            subtitle: Text(d['error']?.toString() ?? 'Chưa gửi bếp · ${d['createdAt']}'),
            trailing: IconButton(
              tooltip: 'Xóa bản nháp',
              onPressed: busy
                  ? null
                  : () async {
                      await queue.remove(d['key'] as String);
                      await readDrafts();
                    },
              icon: const Icon(Icons.delete_outline),
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, Widget)>[
      if (can('stock')) ('Kho chuỗi', stockTab()),
      if (can('catalog')) ('Công thức', recipeTab()),
      if (can('members')) ('Thành viên', memberTab()),
      ('Nhân sự', staffTab()),
      if (can('order') || widget.state.can('prepare')) ('Giao hàng', deliveryTab()),
      if (can('report')) ('Báo cáo chuỗi', analyticsTab()),
      if (can('order')) ('Nháp offline', offlineTab()),
    ];
    return DefaultTabController(
      key: ValueKey(tabs.length),
      length: tabs.length,
      child: Column(
        children: [
          PageTitle(
            'Vận hành chuỗi',
            action: IconButton(onPressed: busy ? null : load, tooltip: 'Làm mới', icon: const Icon(Icons.refresh)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                const Tag('Demo · chưa lưu SQL', color: Colors.deepOrange),
                if (data != null) Tag(_labels[data!['role']] ?? ''),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (busy || (data == null && error == null)) const LinearProgressIndicator(minHeight: 2),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(error!, style: const TextStyle(color: Colors.deepOrange)),
            ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: tabs.map((t) => Tab(text: t.$1)).toList(),
          ),
          const SizedBox(height: 16),
          Expanded(child: TabBarView(children: tabs.map((t) => t.$2).toList())),
        ],
      ),
    );
  }
}
