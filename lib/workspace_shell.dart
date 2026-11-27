import 'package:flutter/material.dart';

import 'admin_page.dart';
import 'cashbook.dart';
import 'chat_page.dart';
import 'customers.dart';
import 'database_review.dart';
import 'management.dart';
import 'onboarding.dart';
import 'operations.dart';
import 'operations_hub.dart';
import 'payment_sources_page.dart';
import 'pos.dart';
import 'push_notifications.dart';
import 'state.dart';
import 'ui.dart';
import 'shop_brand.dart';

// Mỗi chức năng chỉ xuất hiện nếu API cấp quyền cho tài khoản đang đăng nhập.
class _Section {
  const _Section(this.key, this.title, this.icon, this.group);

  final String key;
  final String title;
  final IconData icon;
  final String group;
}

class Workspace extends StatefulWidget {
  const Workspace({super.key, required this.state});

  final AppState state;

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  String selected = '';
  int handledPush = 0;

  @override
  void initState() {
    super.initState();
    PushNotifications.openPage.addListener(_onPush);
  }

  void _onPush() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PushNotifications.openPage.removeListener(_onPush);
    super.dispose();
  }

  List<_Section> get sections => [
    if (widget.state.user['role'] == 'admin') const _Section('admin', 'Quản trị viên', Icons.admin_panel_settings_outlined, 'Hệ thống'),
    if (widget.state.can('report')) const _Section('dashboard', 'Tổng quan', Icons.space_dashboard_outlined, 'Hôm nay'),
    if (widget.state.can('order')) const _Section('pos', 'Bán hàng', Icons.point_of_sale_rounded, 'Hôm nay'),
    if (widget.state.can('prepare') || widget.state.can('serve')) const _Section('kitchen', 'Bếp & phục vụ', Icons.soup_kitchen_outlined, 'Hôm nay'),
    if (widget.state.can('chat')) const _Section('chat', 'Tin nhắn', Icons.chat_bubble_outline_rounded, 'Hôm nay'),
    if (widget.state.can('invoices')) const _Section('invoices', 'Hóa đơn', Icons.receipt_long_outlined, 'Hôm nay'),
    if (widget.state.can('catalog')) const _Section('catalog', 'Thực đơn & bàn', Icons.restaurant_menu_rounded, 'Quản lý'),
    if (widget.state.can('stock')) const _Section('stock', 'Kho nguyên liệu', Icons.inventory_2_outlined, 'Quản lý'),
    if (widget.state.can('order') || widget.state.can('report')) const _Section('customers', 'Khách hàng', Icons.people_outline_rounded, 'Quản lý'),
    if (widget.state.can('cashbook')) const _Section('cashbook', 'Sổ quỹ', Icons.account_balance_wallet_outlined, 'Quản lý'),
    if (widget.state.can('users')) const _Section('users', 'Nhân viên', Icons.badge_outlined, 'Quản lý'),
    if (widget.state.data?['operationsDemo'] == true) const _Section('chain', 'Vận hành chuỗi', Icons.account_tree_outlined, 'Quản lý'),
    if (widget.state.can('users')) const _Section('shop', 'Cài đặt gian hàng', Icons.tune_rounded, 'Thiết lập'),
    if (widget.state.can('users')) const _Section('payments', 'Nguồn nhận tiền', Icons.account_balance_rounded, 'Thiết lập'),
    if (widget.state.can('report')) const _Section('database', 'Kiểm tra dữ liệu', Icons.fact_check_outlined, 'Thiết lập'),
  ];

  Widget _page(String key) => switch (key) {
    'admin' => AdminPage(state: widget.state),
    'pos' => PosPage(state: widget.state),
    'kitchen' => KitchenPage(state: widget.state),
    'chat' => ChatPage(state: widget.state),
    'invoices' => InvoicePage(state: widget.state),
    'catalog' => CatalogPage(state: widget.state),
    'stock' => StockPage(state: widget.state),
    'customers' => CustomersPage(state: widget.state),
    'cashbook' => CashbookPage(state: widget.state),
    'users' => UsersPage(state: widget.state),
    'chain' => OperationsHub(state: widget.state),
    'shop' => ShopSettingsPage(state: widget.state),
    'payments' => PaymentSourcesPage(state: widget.state),
    'database' => DatabaseReviewPage(state: widget.state),
    _ => DashboardPage(state: widget.state),
  };

  Color get primary => Theme.of(context).colorScheme.primary;
  String get shopName => widget.state.data?['shop']?['name']?.toString() ?? 'KAVORA';

  String get roleName => roleNames[widget.state.user['role']] ?? 'Nhân viên';

  String get initial {
    final name = widget.state.user['name']?.toString().trim() ?? '';
    return name.isEmpty ? 'K' : name.substring(0, 1).toUpperCase();
  }

  void _select(String key) => setState(() => selected = key);

  Future<void> _openMenu(List<_Section> items) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .78,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            const Text(
              'Chọn công việc',
              style: TextStyle(color: ink, fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            const SizedBox(height: 17),
            for (final group in items.map((item) => item.group).toSet()) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 17, 4, 9),
                child: Text(
                  group.toUpperCase(),
                  style: const TextStyle(color: muted, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800),
                ),
              ),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final item in items.where((item) => item.group == group))
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                        leading: Icon(item.icon, color: primary, size: 21),
                        title: Text(item.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        trailing: selected == item.key ? Icon(Icons.check_circle_rounded, color: primary) : const Icon(Icons.chevron_right_rounded, color: muted),
                        onTap: () => Navigator.pop(sheet, item.key),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextButton.icon(onPressed: () => Navigator.pop(sheet, '__logout__'), icon: const Icon(Icons.logout_rounded), label: const Text('Đăng xuất tài khoản')),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;
    if (choice == '__logout__') {
      await guarded(context, widget.state.logout);
    } else {
      _select(choice);
    }
  }

  Widget _brand({bool small = false}) => ShopLogo(
    state: widget.state,
    path: widget.state.data?['shop']?['logoUrl']?.toString() ?? '',
    name: shopName,
    size: small ? 39 : 45,
  );

  Widget _sidebar(List<_Section> items) => Container(
    width: 228,
    decoration: BoxDecoration(
      color: Theme.of(context).scaffoldBackgroundColor,
      border: const Border(right: BorderSide(color: line)),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 18, 22),
            child: Row(
              children: [
                _brand(),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('KAVORA', style: TextStyle(fontSize: 20, letterSpacing: -.6, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 22), child: Divider(height: 1)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              children: [
                for (final group in items.map((item) => item.group).toSet()) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(15, 20, 10, 9),
                    child: Text(
                      group.toUpperCase(),
                      style: const TextStyle(fontSize: 10, letterSpacing: 1.1, color: muted, fontWeight: FontWeight.w800),
                    ),
                  ),
                  for (final item in items.where((item) => item.group == group))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: selected == item.key ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 13),
                          leading: Icon(item.icon, size: 21, color: selected == item.key ? primary : muted),
                          title: Text(
                            item.title,
                            style: TextStyle(color: selected == item.key ? primary : ink, fontWeight: selected == item.key ? FontWeight.w800 : FontWeight.w600),
                          ),
                          onTap: () => _select(item.key),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
            child: Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 12, right: 3),
                leading: CircleAvatar(
                  backgroundColor: primary.withValues(alpha: .12),
                  child: Text(
                    initial,
                    style: TextStyle(color: primary, fontWeight: FontWeight.w800),
                  ),
                ),
                title: Text(
                  widget.state.user['name']?.toString() ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(roleName, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(tooltip: 'Đăng xuất', icon: const Icon(Icons.logout_rounded, size: 19), onPressed: () => guarded(context, widget.state.logout)),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _header(bool wide, _Section current, List<_Section> items) => Container(
    height: 64,
    padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 18),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Row(
      children: [
        if (!wide) ...[_brand(small: true), const SizedBox(width: 11)],
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shopName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -.3),
              ),
              const SizedBox(height: 3),
              Text(
                roleName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
        if (wide)
          Padding(
            padding: const EdgeInsets.only(right: 15),
            child: Tag(
              !widget.state.online
                  ? 'Chưa kết nối'
                  : widget.state.live
                  ? 'Đang đồng bộ'
                  : 'Đã kết nối',
              color: widget.state.online ? primary : gold,
            ),
          ),
        if (!widget.state.online && !wide)
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: Icon(Icons.cloud_off_outlined, color: Color(0xFFCA8D40)),
          ),
        if (widget.state.can('chat') && selected != 'chat')
          IconButton(
            tooltip: 'Tin nhắn nội bộ',
            onPressed: () => _select('chat'),
            icon: Icon(Icons.chat_bubble_outline_rounded, color: primary),
          ),
        IconButton(
          tooltip: 'Làm mới dữ liệu',
          onPressed: widget.state.refresh,
          icon: Icon(Icons.refresh_rounded, color: primary),
        ),
        if (!wide)
          InkWell(
            onTap: () => _openMenu(items),
            borderRadius: BorderRadius.circular(24),
            child: CircleAvatar(
              radius: 17,
              backgroundColor: primary.withValues(alpha: .11),
              child: Text(
                initial,
                style: TextStyle(color: primary, fontWeight: FontWeight.w800),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _bottomBar(List<_Section> items) {
    const priority = ['admin', 'dashboard', 'pos', 'kitchen', 'chat', 'invoices', 'catalog', 'stock'];
    final quick = [
      for (final key in priority)
        for (final item in items)
          if (item.key == key) item,
    ].take(4).toList();
    final position = quick.indexWhere((item) => item.key == selected);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 3, 12, 8),
        child: Material(
          color: Colors.white,
          elevation: 2,
          shadowColor: const Color(0x180E4E43),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: NavigationBar(
            height: 69,
            selectedIndex: position < 0 ? quick.length : position,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (value) => value == quick.length ? _openMenu(items) : _select(quick[value].key),
            destinations: [
              for (final item in quick)
                NavigationDestination(
                  icon: Icon(item.icon, size: 23),
                  selectedIcon: Icon(item.icon, size: 23, color: primary),
                  label: switch (item.key) {
                    'dashboard' => 'Tổng quan',
                    'pos' => 'Bán hàng',
                    'kitchen' => 'Bếp',
                    'invoices' => 'Hóa đơn',
                    'chat' => 'Chat',
                    'catalog' => 'Thực đơn',
                    'stock' => 'Kho',
                    'admin' => 'Quản trị',
                    _ => item.title,
                  },
                ),
              const NavigationDestination(icon: Icon(Icons.grid_view_rounded, size: 22), label: 'Thêm'),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = sections;
    if (items.isEmpty) {
      return const Scaffold(body: Center(child: Text('Tài khoản chưa có quyền truy cập.')));
    }

    // Only open an authorized section belonging to the current shop.
    if (PushNotifications.openPage.value > handledPush) {
      handledPush = PushNotifications.openPage.value;
      final target = PushNotifications.targetPage;
      if (widget.state.data?['shop']?['id'] == PushNotifications.openShopId &&
          items.any((item) => item.key == target)) {
        selected = target!;
      }
      PushNotifications.targetPage = null;
      PushNotifications.openShopId = null;
    }
    if (!items.any((item) => item.key == selected)) {
      selected = items.any((item) => item.key == 'pos') ? 'pos' : items.first.key;
    }

    final current = items.firstWhere((item) => item.key == selected);
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (wide) _sidebar(items),
            Expanded(
              child: Column(
                children: [
                  _header(wide, current, items),
                  if (widget.state.busy) const LinearProgressIndicator(minHeight: 2),
                  if (!widget.state.online)
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFFFF3DF),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(widget.state.error ?? 'Không kết nối được API. Đang thử lại…', style: const TextStyle(fontSize: 12)),
                    ),
                  Expanded(
                    child: Padding(padding: EdgeInsets.fromLTRB(wide ? 28 : 16, wide ? 24 : 20, wide ? 28 : 16, 12), child: _page(selected)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide ? null : _bottomBar(items),
    );
  }
}
