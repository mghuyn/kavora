import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';
import 'design_widgets.dart';
import 'shop_brand.dart';

double _value(dynamic value) => (value as num?)?.toDouble() ?? 0;

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.state});
  final AppState state;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Json? report;
  String? error;
  int days = 7;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    final today = DateTime.now();
    final to = DateFormat('yyyy-MM-dd').format(today);
    final from = DateFormat('yyyy-MM-dd').format(today.subtract(Duration(days: days - 1)));

    try {
      final data = await widget.state.api.request('/api/reports?from=$from&to=$to');
      if (mounted) {
        setState(() {
          report = Map<String, dynamic>.from(data);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _metric(String title, String value, IconData icon, Color color, {String? note, double width = 225}) => Container(
    width: width,
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: line),
      boxShadow: const [BoxShadow(color: Color(0x0B24312D), blurRadius: 18, offset: Offset(0, 7))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: color),
            ),
            const Spacer(),
            if (note != null) Text(note, style: const TextStyle(color: muted, fontSize: 10)),
          ],
        ),
        const SizedBox(height: 14),
        Text(title, style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
      ],
    ),
  );

  Widget _chart(List<Json> daily) {
    final maxValue = daily.fold<double>(1, (current, row) => _value(row['revenue']) > current ? _value(row['revenue']) : current);
    if (daily.isEmpty) {
      return const SizedBox(height: 180, child: Center(child: Text('Chưa có doanh thu trong khoảng thời gian này.')));
    }

    return SizedBox(
      height: 232,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: daily.map((row) {
          final amount = _value(row['revenue']);
          final height = 12 + 145 * amount / maxValue;
          final day = row['date']?.toString() ?? '';
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    amount >= 1000000 ? '${(amount / 1000000).toStringAsFixed(1)} tr' : '${(amount / 1000).round()} k',
                    maxLines: 1,
                    style: const TextStyle(color: muted, fontSize: 9),
                  ),
                  const SizedBox(height: 7),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    width: double.infinity,
                    height: height,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF67A88A), Color(0xFF176A57)]),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(day.length >= 10 ? day.substring(8) : day, style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _topProducts(List<Json> products) {
    final maxQty = products.fold<double>(1, (current, row) => _value(row['quantity']) > current ? _value(row['quantity']) : current);
    if (products.isEmpty) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('Chưa có món được thanh toán trong kỳ.'));
    }

    return Column(
      children: products.take(5).toList().asMap().entries.map((entry) {
        final product = entry.value;
        final quantity = _value(product['quantity']);
        return Padding(
          padding: const EdgeInsets.only(top: 13),
          child: Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: const Color(0xFFE8F1EA),
                child: Text(
                  '${entry.key + 1}',
                  style: const TextStyle(color: blue, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            product['name']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text('${quantity.toInt()} suất', style: const TextStyle(color: muted, fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(minHeight: 7, value: quantity / maxQty, backgroundColor: const Color(0xFFE5EEE7), color: blue),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 88,
                child: Text(
                  money(product['revenue']),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _orderSummary(List<Json> orders) {
    final items = orders.expand((order) => (order['items'] as List? ?? []).map((item) => Map<String, dynamic>.from(item))).toList();
    final pending = items.where((item) => item['status'] == 'pending').length;
    final making = items.where((item) => item['status'] == 'preparing').length;
    final ready = items.where((item) => item['status'] == 'ready').length;
    final occupied = widget.state.rows('tables').where((table) => table['status'] == 'occupied').length;

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _statusBox('Bàn có khách', '$occupied bàn', Icons.event_seat_outlined, blue),
        _statusBox('Chờ bếp', '$pending món', Icons.schedule, const Color(0xFFE59722)),
        _statusBox('Đang chế biến', '$making món', Icons.soup_kitchen_outlined, const Color(0xFF8B65D6)),
        _statusBox('Chờ phục vụ', '$ready món', Icons.room_service_outlined, const Color(0xFF15946E)),
      ],
    );
  }

  Widget _statusBox(String title, String value, IconData icon, Color color) => Container(
    width: 155,
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(color: color.withValues(alpha: .07), borderRadius: BorderRadius.circular(13)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(height: 9),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(title, style: const TextStyle(color: muted, fontSize: 11)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final daily = (report?['daily'] as List? ?? []).map((item) => Map<String, dynamic>.from(item)).toList();
    final top = (report?['top'] as List? ?? []).map((item) => Map<String, dynamic>.from(item)).toList();
    final orders = state.rows('orders');
    final ingredients = state.rows('ingredients');
    final lowStock = ingredients.where((item) => _value(item['stock']) <= _value(item['threshold'])).toList();
    final revenue = _value(report?['revenue']);
    final count = (report?['count'] as num?)?.toInt() ?? 0;
    final quantity = (report?['quantity'] as num?)?.toInt() ?? 0;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTitle(
            'Tổng quan',

            action: IconButton(tooltip: 'Tải lại số liệu', onPressed: loading ? null : load, icon: const Icon(Icons.refresh)),
          ),
          if (state.data?['shop']?['bannerUrl']?.toString().isNotEmpty == true) ...[
            ShopBanner(state: state, path: state.data!['shop']['bannerUrl'].toString(), name: state.data!['shop']['name'].toString(), height: 125),
            const SizedBox(height: 12),
          ],
          CollapsibleFilters(
            key: const ValueKey('dashboard-period'),
            title: 'Kỳ báo cáo',
            summary: days == 1 ? 'Hôm nay' : '$days ngày',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: {1: 'Hôm nay', 7: '7 ngày', 30: '30 ngày'}.entries
                      .map(
                        (item) => ChoiceChip(
                          label: Text(item.value),
                          selected: days == item.key,
                          onSelected: loading
                              ? null
                              : (_) {
                                  setState(() => days = item.key);
                                  load();
                                },
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          if (loading) ...[const SizedBox(height: 8), const LinearProgressIndicator(minHeight: 3)],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          const SizedBox(height: 15),
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 960 ? 4 : 2;
              final width = (box.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _metric('Doanh thu', money(revenue), Icons.payments_outlined, const Color(0xFF0878F9), note: 'Sau giảm giá', width: width),
                  _metric('Hóa đơn', '$count', Icons.receipt_long_outlined, const Color(0xFF15946E), width: width),
                  _metric('Món đã bán', '$quantity suất', Icons.ramen_dining_outlined, const Color(0xFF8B65D6), width: width),
                  _metric('Trung bình / hóa đơn', money(count == 0 ? 0 : revenue / count), Icons.analytics_outlined, const Color(0xFFE59722), width: width),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final narrow = box.maxWidth < 760;
              final chart = Container(
                width: narrow ? box.maxWidth : (box.maxWidth - 12) * .62,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: const Color(0xFFE4EAF2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Doanh thu theo ngày', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text('Tổng kỳ: ${money(revenue)}', style: const TextStyle(color: muted, fontSize: 12)),
                    const SizedBox(height: 14),
                    _chart(daily),
                  ],
                ),
              );
              final bestSellers = Container(
                width: narrow ? box.maxWidth : (box.maxWidth - 12) * .38,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: const Color(0xFFE4EAF2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Món bán chạy', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    const Text('Xếp theo số lượng đã thanh toán', style: TextStyle(color: muted, fontSize: 11)),
                    _topProducts(top),
                  ],
                ),
              );
              return Wrap(spacing: 12, runSpacing: 12, children: [chart, bestSellers]);
            },
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final narrow = box.maxWidth < 650;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  Container(
                    width: narrow ? box.maxWidth : (box.maxWidth - 12) * .62,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: const Color(0xFFE4EAF2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Order đang phục vụ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 13),
                        _orderSummary(orders),
                      ],
                    ),
                  ),
                  Container(
                    width: narrow ? box.maxWidth : (box.maxWidth - 12) * .38,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: const Color(0xFFE4EAF2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Cảnh báo nguyên liệu', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            ),
                            Tag('${lowStock.length}', color: lowStock.isEmpty ? const Color(0xFF15946E) : Colors.orange),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (lowStock.isEmpty)
                          const Text('Tồn kho đang ở mức an toàn.', style: TextStyle(color: muted, fontSize: 12))
                        else
                          ...lowStock
                              .take(4)
                              .map(
                                (item) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                                  title: Text(item['name']?.toString() ?? ''),
                                  subtitle: Text('Còn ${item['stock']} ${item['unit']}'),
                                  trailing: Text('Mức tối thiểu ${item['threshold']}', style: const TextStyle(fontSize: 10, color: muted)),
                                ),
                              ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
