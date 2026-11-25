import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

class DatabaseReviewPage extends StatefulWidget {
  const DatabaseReviewPage({super.key, required this.state});

  final AppState state;

  @override
  State<DatabaseReviewPage> createState() {
    return _DatabaseReviewPageState();
  }
}

class _DatabaseReviewPageState extends State<DatabaseReviewPage> {
  late Future<Json> review;

  @override
  void initState() {
    super.initState();
    review = load();
  }

  List<Json> rows(dynamic value) {
    return (value as List? ?? []).map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Json> load() async {
    final vietnamNow = DateTime.now().toUtc().add(const Duration(hours: 7));
    final date = DateFormat('yyyy-MM-dd').format(vietnamNow);

    // Health xác định chính xác backend đang dùng SQL hay demo.
    final results = await Future.wait<dynamic>([widget.state.api.request('/health'), widget.state.api.request('/api/reports?from=$date&to=$date'), widget.state.api.bootstrap()]);

    final health = Map<String, dynamic>.from(results[0] as Map);
    final sales = Map<String, dynamic>.from(results[1] as Map);
    final current = Map<String, dynamic>.from(results[2] as Map);

    final ingredients = rows(current['ingredients']);

    final lowStock = ingredients.where((item) {
      final stock = (item['stock'] as num?)?.toDouble();
      final limit = (item['threshold'] as num?)?.toDouble();

      if (stock == null || limit == null) return false;
      return stock <= limit;
    }).toList();

    final overdueOrders = rows(current['orders'])
        .where((order) {
          if (order['status'] != 'active') return false;

          final created = DateTime.tryParse(order['createdAt']?.toString() ?? '');

          if (created == null) return false;

          return DateTime.now().difference(created).inMinutes > 15;
        })
        .map(
          (order) => <String, dynamic>{
            'table': order['tableName'] ?? 'Bàn',
            'message':
                'Đơn đang mở quá 15 phút. '
                'Hãy kiểm tra tiến độ phục vụ.',
          },
        )
        .toList();

    return {
      'storage': health['storage']?.toString() ?? '',
      'revenue': sales['revenue'] ?? 0,
      'count': sales['count'] ?? 0,
      'lowStock': lowStock,
      'issues': overdueOrders,
      'canViewStock': (current['permissions'] as List? ?? []).contains('stock'),
    };
  }

  void refresh() {
    setState(() {
      review = load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PageTitle(
          'Kiểm tra vận hành',

          action: IconButton(tooltip: 'Làm mới', icon: const Icon(Icons.refresh), onPressed: refresh),
        ),
        Expanded(
          child: FutureBuilder<Json>(
            future: review,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Không tải được dữ liệu: '
                    '${snapshot.error}',
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final data = snapshot.data!;
              final storage = data['storage']?.toString();
              final lowStock = rows(data['lowStock']);
              final issues = rows(data['issues']);

              return ListView(
                children: [
                  Panel(
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: storage == 'sql' ? const Color(0xFFE7F8F1) : const Color(0xFFFFF3E3), borderRadius: BorderRadius.circular(12)),
                          child: Icon(storage == 'sql' ? Icons.storage_rounded : Icons.science_outlined, color: storage == 'sql' ? const Color(0xFF15946E) : Colors.orange),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(storage == 'sql' ? 'SQL Server đã kết nối' : 'API đang dùng dữ liệu demo', style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(
                                storage == 'sql'
                                    ? 'Dữ liệu được đọc từ '
                                          'database đang cấu hình.'
                                    : 'Dữ liệu sẽ mất khi '
                                          'dừng backend.',
                                style: const TextStyle(color: muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('DOANH THU HÔM NAY', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(money(data['revenue']), style: Theme.of(context).textTheme.headlineMedium),
                        Text(
                          '${data['count']} hóa đơn '
                          'đã thanh toán',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Kho cần nhập (${lowStock.length})', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (data['canViewStock'] != true)
                    const Panel(
                      child: Text(
                        'Tài khoản hiện tại không có '
                        'quyền xem kho.',
                      ),
                    )
                  else if (lowStock.isEmpty)
                    const Panel(child: Text('Kho đang đủ mức tối thiểu.')),
                  for (final item in lowStock)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(item['name']?.toString() ?? 'Nguyên liệu'),
                        subtitle: Text(
                          'Tồn: ${item['stock']} '
                          '${item['unit']} · '
                          'Tối thiểu: ${item['threshold']} '
                          '${item['unit']}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text('Đơn cần xem lại (${issues.length})', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (issues.isEmpty) const Panel(child: Text('Chưa có đơn cần xem lại.')),
                  for (final item in issues)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.warning_amber_rounded),
                        title: Text(item['table']?.toString() ?? 'Bàn'),
                        subtitle: Text(item['message']?.toString() ?? ''),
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
