import 'package:flutter/material.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

// Trang này dành cho quản trị toàn hệ thống, không phải quản lý quán.
class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.state});

  final AppState state;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  late Future<Json> overview;

  @override
  void initState() {
    super.initState();
    overview = loadOverview();
  }

  Future<Json> loadOverview() async {
    final result = await widget.state.api.request('/api/admin/overview');
    return Map<String, dynamic>.from(result as Map);
  }

  void refresh() {
    setState(() => overview = loadOverview());
  }

  Future<void> setShopActive(Json shop) async {
    final active = shop['active'] == true;
    await guarded(context, () => widget.state.api.request('/api/admin/shops/${shop['id']}/status', body: {'active': !active}));
    if (mounted) refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.state.user['role'] != 'admin') {
      return const Center(child: Text('Chỉ quản trị viên hệ thống được mở trang này.'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'Quản trị hệ thống',

          action: IconButton(tooltip: 'Tải lại', onPressed: refresh, icon: const Icon(Icons.refresh_rounded)),
        ),
        Expanded(
          child: FutureBuilder<Json>(
            future: overview,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Panel(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded, color: Colors.red),
                        const SizedBox(height: 10),
                        Text('Không tải được dữ liệu: ${snapshot.error}'),
                        const SizedBox(height: 10),
                        OutlinedButton(onPressed: refresh, child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                );
              }

              final data = snapshot.data!;
              final shops = (data['shops'] as List? ?? []).map((item) => Map<String, dynamic>.from(item as Map)).toList();
              final realtime = Map<String, dynamic>.from(data['realtime'] as Map? ?? {});
              final isSql = data['storage'] == 'sql';
              final firebaseOn = realtime['mode'] == 'firebase';

              return ListView(
                children: [
                  Panel(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.admin_panel_settings_rounded, color: blue, size: 30),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Quyền quản trị hệ thống', style: TextStyle(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 5),
                              Text(
                                'Tài khoản này chỉ theo dõi nền tảng. '
                                'Không thể tạo order, sửa thực đơn, quản lý kho '
                                'hay phân quyền nhân viên của quán.',
                                style: const TextStyle(color: muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _Metric(title: 'Gian hàng', value: '${shops.length}', icon: Icons.storefront_outlined),
                      _Metric(title: 'Tài khoản thuộc gian hàng', value: '${data['accountCount'] ?? 0}', icon: Icons.people_outline_rounded),
                      _Metric(title: 'Quản trị viên hệ thống', value: '${data['platformAdminCount'] ?? 0}', icon: Icons.admin_panel_settings_outlined),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TÌNH TRẠNG DỊCH VỤ',
                          style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8),
                        ),
                        const SizedBox(height: 10),
                        _ServiceRow(name: 'Nơi lưu dữ liệu', value: isSql ? 'SQL Server' : 'Dữ liệu demo', ok: isSql),
                        _ServiceRow(name: 'Đồng bộ thời gian thực', value: firebaseOn ? 'Firebase Realtime' : 'Chưa bật', ok: firebaseOn && realtime['error'] == null),
                        if (realtime['error'] != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(realtime['error'].toString(), style: const TextStyle(color: Colors.red)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'GIAN HÀNG ĐANG CÓ (${shops.length})',
                    style: const TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8),
                  ),
                  const SizedBox(height: 9),
                  if (shops.isEmpty)
                    const Panel(child: Text('Chưa có gian hàng nào được đăng ký.'))
                  else
                    ...shops.map(
                      (shop) => Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: _ShopCard(shop: shop, onStatus: () => setShopActive(shop)),
                      ),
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

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value, required this.icon});

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 215,
    child: Panel(
      child: Row(
        children: [
          Icon(icon, color: blue, size: 25),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                Text(title, style: const TextStyle(color: muted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.name, required this.value, required this.ok});

  final String name;
  final String value;
  final bool ok;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(name)),
        Icon(ok ? Icons.check_circle_rounded : Icons.info_rounded, size: 17, color: ok ? const Color(0xFF15946E) : const Color(0xFFD58619)),
        const SizedBox(width: 7),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({required this.shop, required this.onStatus});

  final Json shop;
  final VoidCallback onStatus;

  @override
  Widget build(BuildContext context) => Panel(
    child: Row(
      children: [
        const CircleAvatar(
          backgroundColor: Color(0xFFEAF1FD),
          child: Icon(Icons.storefront_rounded, color: blue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(shop['name']?.toString() ?? 'Gian hàng chưa đặt tên', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                'Mã: ${shop['code'] ?? ''} · '
                'Chủ quán: ${shop['ownerName'] ?? 'Chưa có'} · '
                '${shop['staffCount'] ?? 0} nhân viên',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
        Tag(shop['active'] == true ? 'Đang hoạt động' : 'Đã khóa', color: shop['active'] == true ? Colors.green : Colors.red),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: 'Quản lý gian hàng',
          onSelected: (_) => onStatus(),
          itemBuilder: (_) => [PopupMenuItem(value: 'status', child: Text(shop['active'] == true ? 'Tạm khóa gian hàng' : 'Mở lại gian hàng'))],
        ),
      ],
    ),
  );
}
