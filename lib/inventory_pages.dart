import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'app_image.dart';
import 'ingredient_images.dart';
import 'detail_sheet.dart';
import 'design_widgets.dart';
import 'ingredient_editor.dart';
import 'management_legacy.dart' as old;
import 'state.dart';
import 'stock_document_page.dart';
import 'ui.dart';

double _num(dynamic value) => (value as num?)?.toDouble() ?? 0;

// URL ảnh nhập trong biểu mẫu. Nếu chưa có ảnh thì hiện biểu tượng dự phòng.
class _Picture extends StatelessWidget {
  const _Picture(this.url, this.icon);
  final String url;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
    child: SizedBox(
      height: 126,
      width: double.infinity,
      child: url.isEmpty ? _fallback() : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => _fallback()),
    ),
  );

  Widget _fallback() => ColoredBox(
    color: const Color(0xFFEAF3FF),
    child: Icon(icon, size: 42, color: blue),
  );
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.state});
  final AppState state;
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  bool other = false;
  String search = '';
  AppState get s => widget.state;

  Future<void> edit([Json? p]) async {
    if (s.rows('categories').isEmpty) {
      showError(context, 'Tạo danh mục trước trong mục Danh mục & bàn.');
      return;
    }
    final data = await old.editForm(context, p == null ? 'Thêm món' : 'Sửa món', [
      const old.Field('name', 'Tên món'),
      const old.Field('price', 'Giá bán (VNĐ)', type: 'int'),
      old.Field('categoryId', 'Danh mục', options: {for (final c in s.rows('categories')) c['id']: c['name']}),
      const old.Field('description', 'Mô tả', optional: true),
      const old.Field('imageUrl', 'URL ảnh HTTPS', optional: true),
      const old.Field('icon', 'Loại món', options: {'coffee': 'Cà phê', 'tea': 'Trà / nước', 'food': 'Món ăn'}),
      const old.Field('available', 'Đang bán', type: 'bool'),
      const old.Field('active', 'Hoạt động', type: 'bool'),
    ], p ?? {'price': 35000, 'icon': 'coffee'});
    if (data == null || !mounted) return;
    await guarded(context, () => s.mutate('catalog.save', {'kind': 'products', if (p != null) 'id': p['id'], 'data': data}));
  }

  Future<void> recipe(Json p) async {
    if (s.rows('ingredients').isEmpty) {
      showError(context, 'Thêm nguyên liệu trong Kho trước.');
      return;
    }
    final data = await old.editForm(
      context,
      'Định mức · ${p['name']}',
      [
        old.Field('ingredientId', 'Nguyên liệu', options: {for (final g in s.rows('ingredients')) g['id']: '${g['name']} (${g['unit']})'}),
        const old.Field('quantity', 'Lượng / 1 món (0 để xóa)', type: 'number'),
      ],
      {'quantity': 0},
    );
    if (data == null || !mounted) return;
    await guarded(context, () => s.mutate('recipe.save', {...data, 'productId': p['id']}));
  }

  Widget card(Json p) {
    // Định mức lưu riêng, ghép tên nguyên liệu để nhân viên dễ kiểm tra.
    final parts = s
        .rows('recipes')
        .where((r) => r['productId'] == p['id'])
        .map((r) {
          final g = s.rows('ingredients').where((x) => x['id'] == r['ingredientId']).firstOrNull;
          return '${g?['name'] ?? 'Nguyên liệu'} ${r['quantity']} ${g?['unit'] ?? ''}';
        })
        .join(' · ');
    final count = p['availablePortions'] as int? ?? 0;
    final canSell = p['active'] == true && p['available'] == true;
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Picture(p['imageUrl']?.toString() ?? '', productIcon(p)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['name'] ?? '', maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  money(p['price']),
                  style: const TextStyle(color: blue, fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 7),
                Text(
                  (p['description'] ?? '').toString().isEmpty ? 'Chưa có mô tả' : p['description'],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text('Thành phần: ${parts.isEmpty ? 'Chưa có định mức' : parts}', maxLines: 3, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Tag(canSell ? 'Có thể bán thêm: $count suất' : 'Ngừng bán', color: canSell && count > 0 ? Colors.green : Colors.orange),
                const Divider(height: 22),
                Wrap(
                  spacing: 5,
                  children: [
                    TextButton.icon(onPressed: s.busy ? null : () => edit(p), icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Sửa')),
                    TextButton.icon(onPressed: s.busy ? null : () => recipe(p), icon: const Icon(Icons.receipt_long_outlined, size: 17), label: const Text('Định mức')),
                  ],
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
    final products = s.rows('products').where((p) => p['name'].toString().toLowerCase().contains(search.toLowerCase())).toList();
    return Column(
      children: [
        PageTitle(
          'Thực đơn & bàn',

          action: IconButton.filled(onPressed: s.busy ? null : () => edit(), icon: const Icon(Icons.add)),
        ),
        Row(
          children: [
            ChoiceChip(label: const Text('Món'), selected: !other, onSelected: (_) => setState(() => other = false)),
            const SizedBox(width: 8),
            ChoiceChip(label: const Text('Danh mục & bàn'), selected: other, onSelected: (_) => setState(() => other = true)),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: other
              ? old.CatalogPage(state: s)
              : Column(
                  children: [
                    TextFormField(
                      initialValue: search,
                      onChanged: (v) => setState(() => search = v),
                      decoration: const InputDecoration(hintText: 'Tìm món...', prefixIcon: Icon(Icons.search)),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => ListView(
                          children: [
                            if (products.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Chưa có món. Hãy tạo danh mục và thêm món.')),
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: products.map((p) => SizedBox(width: box.maxWidth < 280 ? box.maxWidth : 275.0, child: card(p))).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class StockPage extends StatefulWidget {
  const StockPage({super.key, required this.state});
  final AppState state;
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  bool documents = false;
  bool lowOnly = false;
  String search = '';
  AppState get s => widget.state;

  Future<void> edit([Json? g]) async {
    final data = await showIngredientEditor(context, state: s, ingredient: g);
    if (data == null || !mounted) return;
    await guarded(context, () => s.mutate('catalog.save', {'kind': 'ingredients', if (g != null) 'id': g['id'], 'data': data}));
  }

  List<String> usedBy(Json ingredient) {
    return s
        .rows('recipes')
        .where((recipe) => recipe['ingredientId'] == ingredient['id'])
        .map((recipe) => s.rows('products').where((product) => product['id'] == recipe['productId']).firstOrNull?['name']?.toString())
        .whereType<String>()
        .toList();
  }

  Future<void> showIngredientDetail(Json ingredient) async {
    final products = usedBy(ingredient);
    final movements = s.rows('movements').where((item) => item['ingredientId'] == ingredient['id']).take(8).toList();
    final low = _num(ingredient['stock']) <= _num(ingredient['threshold']);

    await showAppDetail(
      context,
      title: ingredient['name']?.toString() ?? 'Nguyên liệu',
      subtitle: low ? 'Đang dưới ngưỡng cảnh báo' : 'Tồn kho ổn định',
      child: Column(
        children: [
          AppImage(state: s, path: ingredientImagePath(ingredient), placeholderAsset: ingredientDemoPhoto(ingredient['name']), height: 220, icon: Icons.inventory_2_outlined),
          DetailSection(
            title: 'Thông tin tồn kho',
            children: [
              DetailRow('Tồn hiện tại', '${ingredient['stock']} ${ingredient['unit']}', valueColor: low ? Colors.red : const Color(0xFF15946E)),
              DetailRow('Ngưỡng cảnh báo', '${ingredient['threshold']} ${ingredient['unit']}'),
              DetailRow('Giá tham khảo', '${money(ingredient['price'])} / ${ingredient['unit']}'),
              DetailRow('Mô tả', ingredient['description']?.toString() ?? ''),
              DetailRow('Được dùng trong', products.isEmpty ? 'Chưa gắn với món nào' : products.join(', ')),
            ],
          ),
          DetailSection(
            title: 'Biến động gần đây',
            children: movements.isEmpty
                ? const [DetailRow('Lịch sử', 'Chưa có biến động kho')]
                : movements.map((item) {
                    final delta = _num(item['delta']);
                    return DetailRow(
                      item['reason']?.toString() ?? 'Điều chỉnh kho',
                      '${delta > 0 ? '+' : ''}${item['delta']} '
                      '${ingredient['unit']}',
                      valueColor: delta >= 0 ? Colors.green : Colors.red,
                    );
                  }).toList(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                edit(ingredient);
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Sửa nguyên liệu'),
            ),
          ),
        ],
      ),
    );
  }

  Widget card(Json g) {
    final stock = _num(g['stock']);
    final threshold = _num(g['threshold']);
    final low = stock <= threshold;
    final color = stock <= 0
        ? const Color(0xFFB85E4A)
        : low
        ? gold
        : blue;
    return Panel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => showIngredientDetail(g),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: AppImage(state: s, path: ingredientImagePath(g), placeholderAsset: ingredientDemoPhoto(g['name']), height: 142, icon: Icons.inventory_2_outlined, borderRadius: BorderRadius.circular(12)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stock <= 0
                        ? 'HẾT HÀNG'
                        : low
                        ? 'CẦN NHẬP THÊM'
                        : 'TỒN KHO ỔN ĐỊNH',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color, letterSpacing: .5),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    height: 38,
                    child: Text(
                      g['name']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${g['stock']} ${g['unit']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 21, letterSpacing: -.6, fontWeight: FontWeight.w800, color: color),
                  ),
                  const SizedBox(height: 8),
                  // Thanh mức kho so với 2 lần ngưỡng cảnh báo, không phải % sức chứa kho.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: threshold > 0
                          ? (stock / (threshold * 2)).clamp(0.0, 1.0).toDouble()
                          : stock > 0
                          ? 1
                          : 0,
                      minHeight: 4,
                      color: color,
                      backgroundColor: canvas,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Ngưỡng: ${g['threshold']} ${g['unit']}', style: const TextStyle(color: muted, fontSize: 10)),
                  const SizedBox(height: 10),
                  Text(
                    '${money(g['price'])} / ${g['unit']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text('${usedBy(g).length} món sử dụng', style: const TextStyle(color: muted, fontSize: 10)),
                      ),
                      IconButton(
                        tooltip: 'Sửa thông tin & ảnh',
                        visualDensity: VisualDensity.compact,
                        onPressed: s.busy ? null : () => edit(g),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget compactStockCard(Json g) {
    final stock = _num(g['stock']);
    final low = stock <= _num(g['threshold']);
    final color = stock <= 0 ? Colors.red.shade700 : low ? gold : blue;
    return Panel(
      padding: const EdgeInsets.all(10),
      child: InkWell(
        onTap: () => showIngredientDetail(g),
        child: Row(children: [
          SizedBox(width: 62, child: AppImage(state: s, path: ingredientImagePath(g), placeholderAsset: ingredientDemoPhoto(g['name']), height: 62, icon: Icons.inventory_2_outlined)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g['name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            Text('Tồn: ${g['stock']} ${g['unit']}', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            Text(stock <= 0 ? 'Hết hàng' : low ? 'Cần nhập thêm' : 'Ổn định', style: TextStyle(color: color, fontSize: 12)),
          ])),
          IconButton(tooltip: 'Sửa mặt hàng', onPressed: s.busy ? null : () => edit(g), icon: const Icon(Icons.edit_outlined)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = s.rows('ingredients');
    final lowCount = all.where((g) => _num(g['stock']) <= _num(g['threshold'])).length;
    final ingredients = all.where((g) => g['name'].toString().toLowerCase().contains(search.toLowerCase()) && (!lowOnly || _num(g['stock']) <= _num(g['threshold']))).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(
          'Kho & kiểm kê',
          '',
          action: IconButton.filled(tooltip: 'Thêm nguyên liệu', onPressed: s.busy ? null : () => edit(), icon: const Icon(Icons.add_rounded)),
        ),
        SoftTabs(
          items: const [('ingredients', 'Nguyên liệu', Icons.inventory_2_outlined), ('documents', 'Phiếu & lịch sử', Icons.receipt_long_outlined)],
          selected: documents ? 'documents' : 'ingredients',
          onChanged: (v) => setState(() => documents = v == 'documents'),
        ),
        const SizedBox(height: 12),
        if (!documents) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: s.busy ? null : () => openStockDocument(context, s, initialKind: 'count'),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Kiểm kê kho nhiều mặt hàng'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: documents
              ? old.StockPage(state: s)
              : Column(
                  children: [
                    CollapsibleFilters(
                      key: const ValueKey('inventory-filters'),
                      title: 'Tìm kiếm & bộ lọc',
                      summary: '${ingredients.length}/${all.length} mặt hàng',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextFormField(
                            initialValue: search,
                            onChanged: (v) => setState(() => search = v),
                            decoration: const InputDecoration(hintText: 'Tìm nguyên liệu trong kho', prefixIcon: Icon(Icons.search_rounded)),
                          ),
                          const SizedBox(height: 13),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                FilterPill('Tất cả', count: all.length, selected: !lowOnly, onTap: () => setState(() => lowOnly = false)),
                                FilterPill('Cần nhập thêm', count: lowCount, selected: lowOnly, onTap: () => setState(() => lowOnly = true)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          if (box.maxWidth < 600) {
                            if (ingredients.isEmpty) return const EmptyContent('Không có mặt hàng phù hợp', 'Thử bộ lọc khác hoặc thêm mặt hàng.', icon: Icons.inventory_2_outlined);
                            return ListView.separated(
                              itemCount: ingredients.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) => compactStockCard(ingredients[i]),
                            );
                          }
                          final columns = box.maxWidth < 340
                              ? 1
                              : box.maxWidth < 700
                              ? 2
                              : box.maxWidth < 1000
                              ? 3
                              : 4;
                          final width = (box.maxWidth - 14 * (columns - 1)) / columns;
                          return ListView(
                            children: [
                              if (ingredients.isEmpty)
                                const EmptyContent('Không có nguyên liệu phù hợp', 'Thử bộ lọc khác hoặc thêm nguyên liệu vào kho.', icon: Icons.inventory_2_outlined),
                              Wrap(
                                spacing: 14,
                                runSpacing: 14,
                                children: ingredients.map((g) => SizedBox(width: width, child: card(g))).toList(),
                              ),
                              const SizedBox(height: 16),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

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
    final now = DateTime.now();
    final to = DateFormat('yyyy-MM-dd').format(now);
    final from = DateFormat('yyyy-MM-dd').format(now.subtract(Duration(days: days - 1)));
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

  Widget metric(String title, String value, IconData icon, Color color) => SizedBox(
    width: 205,
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(color: muted, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    // Doanh thu lấy từ hóa đơn; trạng thái phục vụ lấy từ order đang mở.
    final orders = s.rows('orders');
    final tables = s.rows('tables');
    final stock = s.rows('ingredients');
    final items = orders.expand((o) => (o['items'] as List? ?? []).map((x) => Map<String, dynamic>.from(x))).toList();
    final low = stock.where((g) => _num(g['stock']) <= _num(g['threshold'])).toList();
    final soldOut = s.rows('products').where((p) => p['active'] == true && (p['availablePortions'] ?? 0) == 0).length;
    final daily = (report?['daily'] as List? ?? []).map((x) => Map<String, dynamic>.from(x)).toList();
    final top = (report?['top'] as List? ?? []).map((x) => Map<String, dynamic>.from(x)).toList();
    final maxValue = daily.fold<double>(1, (a, d) => _num(d['revenue']) > a ? _num(d['revenue']) : a);
    final count = (report?['count'] as num?)?.toInt() ?? 0;
    final revenue = _num(report?['revenue']);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTitle(
            'Tổng quan kinh doanh',

            action: IconButton(onPressed: loading ? null : load, icon: const Icon(Icons.refresh)),
          ),
          Wrap(
            spacing: 8,
            children: {1: 'Hôm nay', 7: '7 ngày', 30: '30 ngày'}.entries
                .map(
                  (e) => ChoiceChip(
                    label: Text(e.value),
                    selected: days == e.key,
                    onSelected: loading
                        ? null
                        : (_) {
                            setState(() => days = e.key);
                            load();
                          },
                  ),
                )
                .toList(),
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 15),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              metric('Doanh thu', money(revenue), Icons.payments_outlined, blue),
              metric('Hóa đơn', '$count', Icons.receipt_outlined, Colors.green),
              metric('Trung bình / đơn', money(count == 0 ? 0 : revenue / count), Icons.analytics_outlined, Colors.purple),
              metric('Đơn đang phục vụ', '${orders.length}', Icons.table_restaurant_outlined, Colors.orange),
              metric('Bàn có khách', '${tables.where((t) => t['status'] == 'occupied').length}', Icons.event_seat_outlined, blue),
              metric('Món chờ bếp', '${items.where((x) => x['status'] == 'pending').length}', Icons.schedule, Colors.orange),
              metric(
                'Đang làm / chờ phục vụ',
                '${items.where((x) => x['status'] == 'preparing').length} / '
                    '${items.where((x) => x['status'] == 'ready').length}',
                Icons.ramen_dining_outlined,
                Colors.purple,
              ),
              metric('Nguyên liệu sắp hết', '${low.length}', Icons.inventory_2_outlined, Colors.red),
              metric('Món hết nguyên liệu', '$soldOut', Icons.no_food_outlined, Colors.red),
              metric('Giảm giá', money(report?['discount']), Icons.local_offer_outlined, Colors.teal),
            ],
          ),
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Doanh thu theo ngày', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 15),
                if (daily.isEmpty)
                  const Text('Chưa có hóa đơn trong kỳ.')
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: daily
                          .map(
                            (d) => Padding(
                              padding: const EdgeInsets.only(right: 14),
                              child: Column(
                                children: [
                                  Text(money(d['revenue']), style: const TextStyle(fontSize: 10)),
                                  const SizedBox(height: 7),
                                  Container(
                                    width: 46,
                                    height: 10 + 125 * _num(d['revenue']) / maxValue,
                                    decoration: BoxDecoration(color: blue, borderRadius: BorderRadius.circular(7)),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(d['date'].toString().substring(5), style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) => Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: box.maxWidth < 340 ? box.maxWidth : 340.0,
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Món bán chạy', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                        if (top.isEmpty) const Text('Chưa có dữ liệu.'),
                        ...top
                            .take(5)
                            .map(
                              (p) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(p['name'] ?? ''),
                                subtitle: Text('${p['quantity']} suất'),
                                trailing: Text(money(p['revenue'])),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: box.maxWidth < 340 ? box.maxWidth : 340.0,
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Cảnh báo kho', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                        if (low.isEmpty) const Text('Tồn kho đang ổn.'),
                        ...low
                            .take(5)
                            .map(
                              (g) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(g['name'] ?? ''),
                                subtitle: Text('Ngưỡng: ${g['threshold']} ${g['unit']}'),
                                trailing: Text('${g['stock']} ${g['unit']}', style: const TextStyle(color: Colors.red)),
                              ),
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
}
