import 'package:flutter/material.dart';

import 'api.dart';
import 'app_image.dart';
import 'design_widgets.dart';
import 'detail_sheet.dart';
import 'management_legacy.dart' as forms;
import 'product_editor.dart';
import 'state.dart';
import 'ui.dart';
import 'menu_search.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.state});

  final AppState state;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String section = 'products';
  String categoryId = 'all';
  String search = '';
  String productFilter = 'all';

  AppState get state => widget.state;

  Future<void> editProduct([Json? product]) async {
    final categories = state.rows('categories');

    if (categories.isEmpty) {
      showError(context, 'Tạo danh mục trước rồi thêm món vào danh mục đó.');
      setState(() => section = 'categories');
      return;
    }

    final preferredCategory = categoryId == 'all' ? categories.first['id'].toString() : categoryId;

    // Form riêng cho món có nút chọn ảnh từ thư viện thiết bị.
    final data = await showProductEditor(context, state: state, product: product, preferredCategory: preferredCategory);

    if (data == null || !mounted) return;

    await guarded(context, () => state.mutate('catalog.save', {'kind': 'products', if (product != null) 'id': product['id'], 'data': data}));
  }

  Future<void> editResource(String kind, [Json? item]) async {
    final isTable = kind == 'tables';

    final fields = isTable
        ? [
            const forms.Field('name', 'Tên bàn'),
            const forms.Field('area', 'Khu vực'),
            const forms.Field('capacity', 'Số chỗ', type: 'int'),
            const forms.Field('active', 'Đang sử dụng', type: 'bool'),
          ]
        : [const forms.Field('name', 'Tên danh mục')];

    final title = item == null
        ? isTable
              ? 'Thêm bàn mới'
              : 'Thêm danh mục'
        : isTable
        ? 'Sửa thông tin bàn'
        : 'Sửa tên danh mục';

    final data = await forms.editForm(context, title, fields, item ?? {'area': 'Tầng trệt', 'capacity': 4, 'active': true});

    if (data == null || !mounted) return;

    await guarded(context, () => state.mutate('catalog.save', {'kind': kind, if (item != null) 'id': item['id'], 'data': data}));
  }

  Future<void> removeResource(String kind, Json item) async {
    final label = kind == 'tables' ? 'bàn' : 'danh mục';

    final agreed = await confirm(context, 'Ngừng sử dụng $label?', 'Bạn muốn xóa hoặc ngừng dùng “${item['name']}” chứ?');

    if (!agreed || !mounted) return;

    await guarded(context, () => state.mutate('catalog.delete', {'kind': kind, 'id': item['id']}));
  }

  Future<void> editRecipe(Json product) async {
    final ingredients = state.rows('ingredients');

    if (ingredients.isEmpty) {
      showError(context, 'Thêm nguyên liệu trước trong mục Kho nguyên liệu.');
      return;
    }

    final data = await forms.editForm(
      context,
      'Định mức · ${product['name']}',
      [
        forms.Field('ingredientId', 'Nguyên liệu', options: {for (final item in ingredients) item['id']: '${item['name']} (${item['unit']})'}),
        const forms.Field('quantity', 'Lượng dùng cho 1 món (0 để xóa)', type: 'number'),
      ],
      {'quantity': 0},
    );

    if (data == null || !mounted) return;

    await guarded(context, () => state.mutate('recipe.save', {...data, 'productId': product['id']}));
  }

  List<String> partsOf(Json product) => state.rows('recipes').where((r) => r['productId'] == product['id']).map((r) {
    final ingredient = state.rows('ingredients').where((g) => g['id'] == r['ingredientId']).firstOrNull;
    return '${ingredient?['name'] ?? 'Nguyên liệu'} · '
        '${r['quantity']} ${ingredient?['unit'] ?? ''}';
  }).toList();

  String availability(Json p) {
    if (p['active'] != true) return 'Đang ẩn';
    if (p['available'] != true) return 'Ngừng bán';
    final count = p['availablePortions'] as num?;
    if (count == null) return 'Chưa có định mức';
    return count > 0 ? 'Còn ${count.toInt()} suất' : 'Thiếu nguyên liệu';
  }

  Future<void> details(Json p) async {
    final parts = partsOf(p);
    await showAppDetail(
      context,
      title: p['name'].toString(),
      subtitle: availability(p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppImage(state: state, path: p['imageUrl']?.toString() ?? '', placeholderAsset: demoFoodPhoto(p['name']?.toString()), height: 220),
          const SizedBox(height: 18),
          Text(
            money(p['price']),
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: blue),
          ),
          const SizedBox(height: 12),
          Text(p['description']?.toString().isNotEmpty == true ? p['description'].toString() : 'Chưa thêm mô tả cho món này.'),
          const SizedBox(height: 22),
          const Text('Công thức cho 1 suất', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (parts.isEmpty) const Text('Chưa có nguyên liệu trong công thức.', style: TextStyle(color: muted)),
          ...parts.map(
            (part) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 17, color: blue),
                  const SizedBox(width: 9),
                  Expanded(child: Text(part)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              editProduct(p);
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Chỉnh sửa món & hình ảnh'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              editRecipe(p);
            },
            icon: const Icon(Icons.science_outlined, size: 18),
            label: const Text('Thiết lập công thức'),
          ),
        ],
      ),
    );
  }

  Widget productCard(Json p, {required double cardWidth}) {
    final enabled = p['active'] == true && p['available'] == true;
    final available = (p['availablePortions'] as num?)?.toInt();
    final status = enabled && (available == null || available > 0) ? blue : gold;
    final category = state.rows('categories').where((c) => c['id'] == p['categoryId']).firstOrNull;
    return Panel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => details(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Stack(
                children: [
                  AppImage(
                    state: state,
                    path: p['imageUrl']?.toString() ?? '',
                    placeholderAsset: demoFoodPhoto(p['name']?.toString()),
                    height: cardWidth < 200 ? 118 : 164,
                    icon: productIcon(p),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Text(
                          availability(p),
                          style: TextStyle(color: status, fontSize: 10, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(cardWidth < 200 ? 10 : 14, 7, cardWidth < 200 ? 10 : 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category?['name']?.toString() ?? 'Chưa phân loại',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: muted),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 40,
                    child: Text(
                      p['name']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    money(p['price']),
                    style: const TextStyle(fontSize: 18, letterSpacing: -.5, color: blue, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    p['description']?.toString().isNotEmpty == true ? p['description'].toString() : 'Chạm để xem món & công thức',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: muted),
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 38), alignment: Alignment.centerLeft),
                          onPressed: state.busy ? null : () => editProduct(p),
                          child: const Text('Sửa món', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Công thức nguyên liệu',
                        visualDensity: VisualDensity.compact,
                        onPressed: state.busy ? null : () => editRecipe(p),
                        icon: const Icon(Icons.science_outlined, size: 20),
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

  Widget productSection() {
    final all = state.rows('products');
    final products = all.where((p) {
      final portions = p['availablePortions'] as num?;
      final ready = p['active'] == true && p['available'] == true && (portions == null || portions > 0);
      final missingPhoto = (p['imageUrl']?.toString().trim() ?? '').isEmpty && demoFoodPhoto(p['name']?.toString()) == null;
      final matchesFilter = switch (productFilter) {
        'ready' => ready,
        'unavailable' => !ready,
        'missingPhoto' => missingPhoto,
        _ => true,
      };
      return (categoryId == 'all' || p['categoryId'] == categoryId) && matchesFilter && menuMatches(p['name'], p['id'], search);
    }).toList();
    return Column(
      children: [
        CollapsibleFilters(
          key: const ValueKey('catalog-filters'),
          title: 'Tìm kiếm & bộ lọc',
          summary: '${products.length}/${all.length} món',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: search,
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(hintText: 'Tìm món ăn, đồ uống hoặc mã món', prefixIcon: Icon(Icons.search_rounded, size: 21)),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterPill('Tất cả món', count: all.length, selected: categoryId == 'all', onTap: () => setState(() => categoryId = 'all')),
                    ...state
                        .rows('categories')
                        .map(
                          (c) => FilterPill(
                            c['name'].toString(),
                            count: all.where((p) => p['categoryId'] == c['id']).length,
                            selected: categoryId == c['id'],
                            onTap: () => setState(() => categoryId = c['id'].toString()),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final entry in const [('all', 'Mọi trạng thái'), ('ready', 'Đang bán'), ('unavailable', 'Tạm hết / ẩn'), ('missingPhoto', 'Thiếu ảnh')])
                    FilterPill(entry.$2, selected: productFilter == entry.$1, onTap: () => setState(() => productFilter = entry.$1)),
                ]),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth < 300
                  ? 1
                  : box.maxWidth < 700
                  ? 2
                  : box.maxWidth < 1000
                  ? 3
                  : 4;
              final width = (box.maxWidth - 14 * (columns - 1)) / columns;
              return ListView(
                children: [
                  if (products.isEmpty) const EmptyContent('Chưa tìm thấy món', 'Thử tên khác hoặc thêm món mới vào thực đơn.'),
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: products.map((p) => SizedBox(width: width, child: productCard(p, cardWidth: width))).toList(),
                  ),
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget categorySection() => LayoutBuilder(
    builder: (context, box) {
      final categories = state.rows('categories');
      final columns = box.maxWidth < 600
          ? 1
          : box.maxWidth < 900
          ? 2
          : 3;
      final width = (box.maxWidth - 14 * (columns - 1)) / columns;
      return ListView(
        children: [
          if (categories.isEmpty) const EmptyContent('Sắp xếp thực đơn của quán', 'Tạo nhóm Cà phê, Trà trái cây, Món chính… để tìm món nhanh hơn.', icon: Icons.category_outlined),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: categories.map((c) {
              final count = state.rows('products').where((p) => p['categoryId'] == c['id']).length;
              return SizedBox(
                width: width,
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () => setState(() {
                      section = 'products';
                      categoryId = c['id'].toString();
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(color: const Color(0xFFECF2EB), borderRadius: BorderRadius.circular(14)),
                            child: Icon(_categoryIcon(c['name']?.toString() ?? ''), color: Theme.of(context).colorScheme.primary),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 5),
                                Text('$count món · Xem thực đơn', style: const TextStyle(color: muted, fontSize: 12)),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (action) => action == 'edit' ? editResource('categories', c) : removeResource('categories', c),
                            itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Đổi tên nhóm')), PopupMenuItem(value: 'delete', child: Text('Xóa nhóm'))],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      );
    },
  );

  Widget tableSection() => LayoutBuilder(
    builder: (context, box) {
      final tables = state.rows('tables');
      final areas = tables.map((t) => t['area'].toString()).toSet().toList()..sort();
      final columns = box.maxWidth < 340
          ? 1
          : box.maxWidth < 700
          ? 2
          : 4;
      final width = (box.maxWidth - 12 * (columns - 1)) / columns;
      return ListView(
        children: [
          if (tables.isEmpty) const EmptyContent('Quán chưa có bàn', 'Thêm bàn và khu vực để bắt đầu nhận order.', icon: Icons.table_restaurant_outlined),
          ...areas.map(
            (area) => Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(area, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: tables
                        .where((t) => t['area'] == area)
                        .map(
                          (t) => SizedBox(
                            width: width,
                            child: Panel(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.table_restaurant_outlined, color: blue, size: 27),
                                      const Spacer(),
                                      PopupMenuButton<String>(
                                        onSelected: (action) => action == 'edit' ? editResource('tables', t) : removeResource('tables', t),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'edit', child: Text('Sửa bàn')),
                                          PopupMenuItem(value: 'delete', child: Text('Ngừng sử dụng')),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Text(t['name'].toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 5),
                                  Text('${t['capacity']} chỗ ngồi', style: const TextStyle(color: muted, fontSize: 12)),
                                  const SizedBox(height: 14),
                                  Tag(
                                    t['active'] == false ? 'Ngừng sử dụng' : statuses[t['status']] ?? 'Trống',
                                    color: t['active'] == false ? muted : statusColor(t['status']?.toString() ?? 'available'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(
        'Thực đơn của quán',
        '',
        action: IconButton.filled(
          tooltip: section == 'products' ? 'Thêm món' : 'Thêm mới',
          onPressed: state.busy
              ? null
              : () {
                  if (section == 'products') {
                    editProduct();
                  } else {
                    editResource(section);
                  }
                },
          icon: const Icon(Icons.add_rounded),
        ),
      ),
      SoftTabs(
        items: const [
          ('products', 'Thực đơn', Icons.restaurant_menu_rounded),
          ('categories', 'Nhóm món', Icons.grid_view_outlined),
          ('tables', 'Khu vực & bàn', Icons.table_restaurant_outlined),
        ],
        selected: section,
        onChanged: (value) => setState(() => section = value),
      ),
      const SizedBox(height: 12),
      Expanded(
        child: switch (section) {
          'categories' => categorySection(),
          'tables' => tableSection(),
          _ => productSection(),
        },
      ),
    ],
  );
}

IconData _categoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('cà phê')) return Icons.coffee_rounded;
  if (n.contains('bánh')) return Icons.bakery_dining_rounded;
  if (n.contains('trà') || n.contains('nước') || n.contains('đá xay') || n.contains('soda')) return Icons.local_drink_rounded;
  return Icons.restaurant_rounded;
}
