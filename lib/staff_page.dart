import 'package:flutter/material.dart';

import 'api.dart';
import 'management_legacy.dart' as forms;
import 'state.dart';
import 'ui.dart';
import 'design_widgets.dart';

const _roleNotes = {
  'manager': 'Quản lý gian hàng, xem báo cáo và dùng toàn bộ nghiệp vụ.',
  'cashier': 'Tạo order, phục vụ, thu tiền và tra cứu hóa đơn.',
  'waiter': 'Chọn bàn, gọi món và cập nhật phần phục vụ.',
  'kitchen': 'Nhận món, cập nhật trạng thái chế biến.',
  'stock': 'Quản lý nguyên liệu, phiếu nhập xuất và kiểm kê.',
  'accountant': 'Xem báo cáo, hóa đơn và sổ quỹ.',
  'admin': 'Quản trị hệ thống; chỉ tài khoản quản trị viên được cấp quyền này.',
};

IconData _roleIcon(String role) => switch (role) {
  'manager' => Icons.manage_accounts_outlined,
  'cashier' => Icons.point_of_sale_outlined,
  'waiter' => Icons.room_service_outlined,
  'kitchen' => Icons.soup_kitchen_outlined,
  'stock' => Icons.inventory_2_outlined,
  'accountant' => Icons.bar_chart_outlined,
  'admin' => Icons.admin_panel_settings_outlined,
  _ => Icons.person_outline,
};

// Trang nhân viên nói rõ quyền theo vai trò, không bắt người dùng tự đoán.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key, required this.state});
  final AppState state;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  String roleFilter = 'all';
  String search = '';

  AppState get state => widget.state;

  Map<String, String> get roles => {
    for (final entry in roleNames.entries)
      if (entry.key != 'admin' || state.user['role'] == 'admin') entry.key: entry.value,
  };

  Future<void> edit([Json? user]) async {
    final data = await forms.editForm(context, user == null ? 'Cấp tài khoản nhân viên' : 'Sửa tài khoản nhân viên', [
      const forms.Field('name', 'Họ và tên'),
      const forms.Field('username', 'Tên đăng nhập không dấu'),
      forms.Field('role', 'Vai trò', options: roles),
      forms.Field('password', user == null ? 'Mật khẩu (ít nhất 10 ký tự)' : 'Mật khẩu mới (để trống nếu giữ)', type: 'password', optional: user != null),
      const forms.Field('active', 'Cho phép đăng nhập', type: 'bool'),
    ], user ?? {'role': 'waiter', 'active': true});

    if (data == null || !mounted) return;
    await guarded(context, () => state.mutate('user.save', {...data, if (user != null) 'id': user['id']}));
  }

  Widget roleCard(String role, String title) => Container(
    width: 245,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE3EAF3)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: blue.withValues(alpha: .09),
              child: Icon(_roleIcon(role), color: blue, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(_roleNotes[role] ?? '', style: const TextStyle(color: muted, fontSize: 12, height: 1.4)),
      ],
    ),
  );

  Widget employeeCard(Json user) {
    final role = user['role']?.toString() ?? '';
    final active = user['active'] == true;
    final initial = (user['name']?.toString().trim().isNotEmpty ?? false) ? user['name'].toString().trim().substring(0, 1).toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE5EBF3)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: active ? const Color(0xFFE9F7F1) : const Color(0xFFF0F2F5),
            child: Text(
              initial,
              style: TextStyle(color: active ? const Color(0xFF15946E) : muted, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user['name']?.toString() ?? 'Nhân viên', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('@${user['username'] ?? ''} · ${roleNames[role] ?? role}', style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          Tag(active ? 'Đang hoạt động' : 'Đã khóa', color: active ? const Color(0xFF15946E) : muted),
          const SizedBox(width: 6),
          IconButton(tooltip: 'Sửa tài khoản', onPressed: state.busy ? null : () => edit(user), icon: const Icon(Icons.edit_outlined)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final users = state.rows('users');
    final visible = users.where((user) {
      final matchesRole = roleFilter == 'all' || user['role'] == roleFilter;
      final query = '${user['name']} ${user['username']}'.toLowerCase();
      return matchesRole && query.contains(search.toLowerCase());
    }).toList();

    final visibleRoles = roles.entries.where((role) => role.key != 'manager' || state.user['role'] == 'admin').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageTitle(
          'Nhân viên & phân quyền',

          action: FilledButton.icon(onPressed: state.busy ? null : () => edit(), icon: const Icon(Icons.person_add_alt_1), label: const Text('Cấp tài khoản')),
        ),
        CollapsibleFilters(
          title: 'Quyền theo vai trò',
          summary: '${visibleRoles.length} vai trò',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFEAF4FF), borderRadius: BorderRadius.circular(16)),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: blue),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Quản lý có toàn quyền trong gian hàng. Quản trị viên hệ thống là vai trò riêng và không thể cấp từ tài khoản quản lý.',
                      style: TextStyle(color: ink, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'QUYỀN THEO VAI TRÒ',
              style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .7),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 124,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visibleRoles.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final entry = visibleRoles[index];
                  return roleCard(entry.key, entry.value);
                },
              ),
            ),
            const SizedBox(height: 18),
          ]),
        ),
        const SizedBox(height: 8),
        CollapsibleFilters(
          key: const ValueKey('staff-filters'),
          title: 'Tìm kiếm & lọc vai trò',
          summary: '${visible.length} tài khoản',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: search,
                onChanged: (value) => setState(() => search = value),
                decoration: const InputDecoration(hintText: 'Tìm theo tên hoặc tài khoản', prefixIcon: Icon(Icons.search)),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: roleFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Lọc vai trò'),
                items: [
                  const DropdownMenuItem(value: 'all', child: Text('Tất cả vai trò')),
                  ...roles.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value, overflow: TextOverflow.ellipsis))),
                ],
                onChanged: (value) => setState(() => roleFilter = value ?? 'all'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: visible.isEmpty ? const Center(child: Text('Chưa có tài khoản phù hợp.')) : ListView(children: visible.map(employeeCard).toList()),
        ),
      ],
    );
  }
}
