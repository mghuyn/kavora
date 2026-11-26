import 'package:flutter/material.dart';

import 'api.dart';
import 'detail_sheet.dart';
import 'management_legacy.dart' show Field, editForm;
import 'state.dart';
import 'ui.dart';
import 'design_widgets.dart';

class CustomersPage extends StatefulWidget {
  final AppState state;
  const CustomersPage({super.key, required this.state});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  String search = '';
  bool activeOnly = true;

  Future<void> edit([Json? customer]) async {
    final data = await editForm(context, customer == null ? 'Thêm khách hàng' : 'Sửa khách hàng', [
      const Field('name', 'Tên khách hàng'),
      const Field('phone', 'Số điện thoại (tùy chọn)', optional: true),
      if (widget.state.can('catalog')) const Field('active', 'Đang hoạt động', type: 'bool'),
    ], customer ?? {});
    if (data == null || !mounted) return;
    await guarded(context, () => widget.state.mutate('customer.save', {...data, if (customer != null) 'id': customer['id']}));
  }

  Future<void> showCustomer(Json customer) async {
    await showAppDetail(
      context,
      title: customer['name']?.toString() ?? 'Khách hàng',
      subtitle: customer['phone']?.toString().isEmpty == true ? 'Chưa có số điện thoại' : customer['phone']?.toString(),
      child: Column(
        children: [
          CircleAvatar(
            radius: 38,
            backgroundColor: blue.withValues(alpha: .1),
            child: Text(
              (customer['name']?.toString().isEmpty ?? true) ? '?' : String.fromCharCode(customer['name'].toString().runes.first),
              style: const TextStyle(color: blue, fontSize: 26, fontWeight: FontWeight.w900),
            ),
          ),
          DetailSection(
            title: 'Thông tin khách hàng',
            children: [
              DetailRow('Họ tên', customer['name']?.toString() ?? ''),
              DetailRow('Số điện thoại', customer['phone']?.toString() ?? ''),
              DetailRow('Điểm tích lũy', '${customer['points'] ?? 0} điểm'),
              DetailRow('Tổng chi tiêu', money(customer['totalSpent']), valueColor: blue),
              DetailRow('Trạng thái', customer['active'] == true ? 'Đang hoạt động' : 'Đã ngừng'),
            ],
          ),
          if (widget.state.can('order')) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  edit(customer);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Sửa khách hàng'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget filterPanel({required bool compact, required List<Json> customers}) {
    final totalSpent = customers.fold<int>(0, (sum, customer) => sum + ((customer['totalSpent'] as num?)?.toInt() ?? 0));
    return Container(
      width: compact ? double.infinity : 225,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE4EAF2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            initialValue: search,
            onChanged: (value) => setState(() => search = value),
            decoration: const InputDecoration(hintText: 'Tên hoặc số điện thoại', prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 12),
          FilterChip(label: const Text('Chỉ khách đang hoạt động'), selected: activeOnly, onSelected: (_) => setState(() => activeOnly = !activeOnly)),
          const SizedBox(height: 16),
          const Text(
            'KẾT QUẢ',
            style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .8),
          ),
          const SizedBox(height: 8),
          DetailRow('Khách hàng', '${customers.length} người'),
          DetailRow('Đã chi tiêu', money(totalSpent), valueColor: blue),
        ],
      ),
    );
  }

  Widget customerRow(Json customer, {required bool desktop}) {
    final active = customer['active'] == true;
    return InkWell(
      onTap: () => showCustomer(customer),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE5EBF3)),
        ),
        child: desktop
            ? Row(
                children: [
                  SizedBox(
                    width: 210,
                    child: Text(customer['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  Expanded(child: Text(customer['phone']?.toString().isEmpty == true ? 'Chưa có số' : customer['phone'].toString())),
                  SizedBox(width: 95, child: Text('${customer['points']} điểm')),
                  SizedBox(
                    width: 130,
                    child: Text(
                      money(customer['totalSpent']),
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: blue, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 18),
                  SizedBox(width: 105, child: Tag(active ? 'Hoạt động' : 'Đã ngừng', color: active ? Colors.green : muted)),
                  const Icon(Icons.chevron_right_rounded, color: muted),
                ],
              )
            : Row(
                children: [
                  CircleAvatar(
                    backgroundColor: blue.withValues(alpha: .1),
                    child: Text(
                      (customer['name']?.toString().isEmpty ?? true) ? '?' : String.fromCharCode(customer['name'].toString().runes.first),
                      style: const TextStyle(color: blue),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(customer['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                          '${customer['phone'] == '' ? 'Chưa có số' : customer['phone']} '
                          '· ${customer['points']} điểm',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    money(customer['totalSpent']),
                    style: const TextStyle(color: blue, fontWeight: FontWeight.w800),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.state.rows('customers');
    final customers = all.where((customer) {
      final query = search.toLowerCase();
      return (!activeOnly || customer['active'] == true) && ('${customer['name']} ${customer['phone']}'.toLowerCase().contains(query));
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'Khách hàng',

          action: widget.state.can('order')
              ? FilledButton.icon(onPressed: widget.state.busy ? null : () => edit(), icon: const Icon(Icons.person_add_alt_outlined), label: const Text('Thêm khách'))
              : null,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxWidth < 780;
              final list = Column(
                children: [
                  if (!compact)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          SizedBox(width: 210, child: Text('TÊN KHÁCH HÀNG')),
                          Expanded(child: Text('SỐ ĐIỆN THOẠI')),
                          SizedBox(width: 95, child: Text('ĐIỂM')),
                          SizedBox(width: 130, child: Text('CHI TIÊU', textAlign: TextAlign.right)),
                          SizedBox(width: 155, child: Text('TRẠNG THÁI')),
                        ],
                      ),
                    ),
                  Expanded(
                    child: customers.isEmpty
                        ? const Center(child: Text('Chưa có khách hàng phù hợp.'))
                        : ListView(children: customers.map((customer) => customerRow(customer, desktop: !compact)).toList()),
                  ),
                ],
              );
              if (compact) {
                return Column(
                  children: [
                    CollapsibleFilters(
                      title: 'Tìm kiếm & bộ lọc',
                      summary: '${customers.length} khách',
                      child: filterPanel(compact: true, customers: customers),
                    ),
                    const SizedBox(height: 12),
                    Expanded(child: list),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  filterPanel(compact: false, customers: customers),
                  const SizedBox(width: 14),
                  Expanded(child: list),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
