import 'package:flutter/material.dart';

import 'api.dart';
import 'app_image.dart';
import 'detail_sheet.dart';
import 'design_widgets.dart';
import 'state.dart';
import 'ui.dart';
import 'menu_search.dart';
import 'operations.dart';

class PosPage extends StatefulWidget {
  final AppState state;
  const PosPage({super.key, required this.state});
  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  String? tableId, category;
  String search = '', area = 'Tất cả', tableFilter = 'all';
  int tab = 0;
  bool onlyAvailable = false;
  final List<Json> cart = [];
  AppState get s => widget.state;
  Json? get table => s.rows('tables').where((t) => t['id'] == tableId).firstOrNull;
  Json? get order => s.rows('orders').where((o) => o['tableId'] == tableId).firstOrNull;
  bool get orderCanBePaid {
    final items = order?['items'] as List? ?? [];
    return items.isNotEmpty && items.every((item) => item['status'] == 'served' || item['status'] == 'cancelled');
  }

  int get total => cart.fold(0, (sum, x) => sum + (x['price'] as int) * (x['quantity'] as int));
  int get cartCount => cart.fold<int>(0, (count, item) => count + (item['quantity'] as int));
  int portionsOf(Json product) {
    final value = product['availablePortions'];
    return value == null ? 999999 : (value as num).toInt();
  }

  bool canSell(Json product) {
    return product['active'] == true && product['available'] == true && portionsOf(product) > 0;
  }

  void select(Json t) {
    if (cart.isNotEmpty && tableId != t['id']) {
      showError(context, 'Gửi hoặc bỏ giỏ món hiện tại trước khi đổi bàn.');
      return;
    }
    setState(() {
      tableId = t['id'];
      tab = 1;
    });
  }

  void add(Json p) {
    if (s.busy) return;
    if (!canSell(p)) {
      showError(context, 'Món này đang ngừng bán hoặc không đủ nguyên liệu.');
      return;
    }
    if (table == null || table?['status'] == 'dirty') {
      showError(context, 'Chọn bàn trống hoặc đang phục vụ trước.');
      return;
    }
    final old = cart.where((x) => x['productId'] == p['id']).firstOrNull;
    final inCart = old?['quantity'] as int? ?? 0;
    final portions = portionsOf(p);
    if (inCart >= 100) {
      showError(context, 'Tối đa 100 suất mỗi dòng món.');
      return;
    }
    if (inCart >= portions) {
      showError(context, 'Không đủ nguyên liệu cho thêm ${p['name']}.');
      return;
    }
    // Backend sẽ kiểm tra lại toàn giỏ vì nhiều món dùng chung nguyên liệu.
    setState(() {
      if (old != null) {
        if (old['quantity'] < 100) old['quantity']++;
      } else {
        cart.add({'productId': p['id'], 'name': p['name'], 'price': p['price'], 'quantity': 1, 'note': ''});
      }
    });
  }

  List<String> productParts(Json product) {
    return s
        .rows('recipes')
        .where((recipe) => recipe['productId'] == product['id'])
        .map((recipe) {
          final ingredient = s.rows('ingredients').where((item) => item['id'] == recipe['ingredientId']).firstOrNull;
          if (ingredient == null) return null;
          return '${ingredient['name']} ${recipe['quantity']} '
              '${ingredient['unit']}';
        })
        .whereType<String>()
        .toList();
  }

  Future<void> showProductInfo(Json product) async {
    final parts = productParts(product);
    await showAppDetail(
      context,
      title: product['name']?.toString() ?? 'Chi tiết món',
      subtitle: product['availablePortions'] == null ? 'Món đang nhận order' : 'Còn ${portionsOf(product)} suất có thể bán',
      child: Column(
        children: [
          AppImage(state: s, path: product['imageUrl']?.toString() ?? '', placeholderAsset: demoFoodPhoto(product['name']?.toString()), height: 230, icon: productIcon(product)),
          DetailSection(
            title: 'Thông tin món',
            children: [
              DetailRow('Giá bán', money(product['price']), valueColor: blue),
              DetailRow('Mô tả', product['description']?.toString() ?? ''),
              DetailRow('Thành phần', parts.isEmpty ? 'Chưa khai báo định mức' : parts.join(' · ')),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: !canSell(product) || s.busy
                  ? null
                  : () {
                      Navigator.pop(context);
                      add(product);
                    },
              icon: const Icon(Icons.add_shopping_cart_rounded),
              label: const Text('Thêm vào phiếu order'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> showOrderItemInfo(Json item) async {
    final product = s.rows('products').where((value) => value['id'] == item['productId']).firstOrNull;
    final lineTotal = (item['price'] as int) * (item['quantity'] as int);

    await showAppDetail(
      context,
      title: item['name']?.toString() ?? 'Chi tiết món đã gọi',
      subtitle: statuses[item['status']] ?? item['status']?.toString(),
      child: Column(
        children: [
          if (product != null)
            AppImage(state: s, path: product['imageUrl']?.toString() ?? '', placeholderAsset: demoFoodPhoto(product['name']?.toString()), height: 210, icon: productIcon(product)),
          DetailSection(
            title: 'Dòng order',
            children: [
              DetailRow('Số lượng', '${item['quantity']}'),
              DetailRow('Đơn giá', money(item['price'])),
              DetailRow('Thành tiền', money(lineTotal), valueColor: blue),
              DetailRow('Trạng thái', statuses[item['status']] ?? ''),
              DetailRow('Ghi chú', item['note']?.toString() ?? ''),
            ],
          ),
          if (product != null)
            DetailSection(
              title: 'Thông tin món',
              children: [
                DetailRow('Mô tả', product['description']?.toString() ?? ''),
                DetailRow('Thành phần', productParts(product).isEmpty ? 'Chưa khai báo định mức' : productParts(product).join(' · ')),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> transfer() async {
    final current = order;
    if (current == null || cart.isNotEmpty) return;
    final choices = s.rows('tables').where((t) => t['active'] == true && t['status'] == 'available').toList();
    final target = await showDialog<Json>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Chuyển sang bàn trống'),
        children: choices.isEmpty
            ? [const Padding(padding: EdgeInsets.all(20), child: Text('Không có bàn trống.'))]
            : choices.map((t) => SimpleDialogOption(onPressed: () => Navigator.pop(context, t), child: Text('${t['name']} · ${t['area']}'))).toList(),
      ),
    );
    if (target == null || !mounted) return;
    final reason = await askText(context, 'Lý do chuyển bàn');
    if (reason == null || !mounted) return;
    final moved = await guarded(context, () => s.mutate('order.transfer', {'orderId': current['id'], 'version': current['version'], 'tableId': target['id'], 'reason': reason}));
    if (moved != null && mounted) setState(() => tableId = target['id']);
  }

  Future<void> send() async {
    if (cart.isEmpty || s.busy || !s.online || table == null || table?['status'] == 'dirty') return;
    final o = order;
    final body = {
      'items': cart.map((x) => {'productId': x['productId'], 'quantity': x['quantity'], 'note': x['note']}).toList(),
      if (o == null) 'tableId': tableId,
      if (o != null) 'orderId': o['id'],
      if (o != null) 'version': o['version'],
    };
    final result = await guarded(context, () => s.mutate(o == null ? 'order.create' : 'order.add', body));
    if (result != null && mounted) {
      setState(cart.clear);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã gửi món đến bếp / pha chế.')));
    }
  }

  Widget tables() {
    final all = s.rows('tables').where((t) => t['active'] == true).toList();
    final list = all.where((t) => (area == 'Tất cả' || t['area'] == area) && (tableFilter == 'all' || t['status'] == tableFilter)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CollapsibleFilters(
          key: const ValueKey('pos-tables'),
          title: 'Tổng quan & lọc bàn',
          summary: '${list.length}/${all.length} bàn',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SummaryStrip(
                items: [
                  ('Bàn trống', '${all.where((t) => t['status'] == 'available').length}', Icons.table_restaurant_outlined, blue),
                  ('Đang phục vụ', '${all.where((t) => t['status'] == 'occupied').length}', Icons.restaurant_outlined, gold),
                  ('Cần dọn', '${all.where((t) => t['status'] == 'dirty').length}', Icons.cleaning_services_outlined, const Color(0xFF936A95)),
                  ('Tổng số bàn', '${all.length}', Icons.grid_view_rounded, muted),
                ],
              ),
              const SizedBox(height: 22),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final a in ['Tất cả', ...all.map((t) => t['area'].toString()).toSet()]) FilterPill(a, selected: area == a, onTap: () => setState(() => area = a)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const {'all': 'Tất cả trạng thái', 'available': 'Bàn trống', 'occupied': 'Đang phục vụ', 'dirty': 'Cần dọn'}.entries)
                    TextButton(
                      onPressed: () => setState(() => tableFilter = entry.key),
                      style: TextButton.styleFrom(foregroundColor: tableFilter == entry.key ? blue : muted),
                      child: Text(entry.value, style: TextStyle(fontSize: 12, fontWeight: tableFilter == entry.key ? FontWeight.w700 : FontWeight.w400)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth < 300
                ? 1
                : box.maxWidth < 560
                ? 2
                : box.maxWidth < 800
                ? 3
                : 4;
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: list.map((t) {
                final chosen = tableId == t['id'];
                final occupied = t['status'] == 'occupied';
                final color = statusColor(t['status']);
                final current = s.rows('orders').where((o) => o['tableId'] == t['id']).firstOrNull;
                return SizedBox(
                  width: width,
                  child: Material(
                    color: chosen ? const Color(0xFFEAF2EB) : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: chosen ? blue : line, width: chosen ? 1.5 : 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => select(t),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
                                  child: Icon(Icons.table_restaurant_outlined, color: color, size: 21),
                                ),
                                const Spacer(),
                                if (chosen) const Icon(Icons.check_circle_rounded, color: blue, size: 18) else Icon(Icons.circle, color: color, size: 7),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text(t['name'].toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -.3)),
                            const SizedBox(height: 4),
                            Text(
                              '${t['capacity'] ?? 4} chỗ · ${t['area']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: muted),
                            ),
                            const SizedBox(height: 17),
                            Text(
                              occupied && current != null ? money(current['subtotal']) : statuses[t['status']] ?? '',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        if (list.isEmpty) const EmptyContent('Chưa có bàn phù hợp', 'Chọn khu vực hoặc trạng thái khác để xem bàn.'),
      ],
    );
  }

  Widget menu() {
    final products = s
        .rows('products')
        .where((p) => p['active'] == true && (category == null || p['categoryId'] == category) && menuMatches(p['name'], p['id'], search) && (!onlyAvailable || canSell(p)))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CollapsibleFilters(
          key: const ValueKey('pos-menu'),
          title: 'Tìm kiếm & bộ lọc',
          summary: '${products.length} món',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: search,
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(hintText: 'Tìm tên món hoặc mã món', prefixIcon: Icon(Icons.search_rounded, size: 22)),
              ),
              const SizedBox(height: 15),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterPill('Tất cả', selected: category == null, onTap: () => setState(() => category = null)),
                    ...s.rows('categories').map((c) => FilterPill(c['name'].toString(), selected: category == c['id'], onTap: () => setState(() => category = c['id']))),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text('Chỉ món còn bán'),
                    selected: onlyAvailable,
                    onSelected: (value) => setState(() => onlyAvailable = value),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth < 300
                ? 1
                : box.maxWidth < 610
                ? 2
                : box.maxWidth < 880
                ? 3
                : 4;
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: products.map((p) {
                final sellable = canSell(p);
                final count = cart.where((x) => x['productId'] == p['id']).firstOrNull?['quantity'] ?? 0;
                return SizedBox(
                  width: width,
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: count > 0 ? blue : line, width: count > 0 ? 1.5 : 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: sellable && !s.busy ? () => add(p) : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(7),
                            child: Stack(
                              children: [
                                AppImage(
                                  state: s,
                                  path: p['imageUrl']?.toString() ?? '',
                                  placeholderAsset: demoFoodPhoto(p['name']?.toString()),
                                  height: width < 200 ? 116 : 150,
                                  icon: productIcon(p),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                Positioned(
                                  top: 7,
                                  right: 7,
                                  child: Material(
                                    color: Colors.white,
                                    shape: const CircleBorder(),
                                    child: IconButton(
                                      tooltip: 'Xem chi tiết món',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => showProductInfo(p),
                                      icon: const Icon(Icons.more_horiz_rounded, size: 20, color: ink),
                                    ),
                                  ),
                                ),
                                if (count > 0)
                                  Positioned(
                                    left: 9,
                                    bottom: 9,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                      decoration: BoxDecoration(color: blue, borderRadius: BorderRadius.circular(8)),
                                      child: Text(
                                        'Đã chọn $count',
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.fromLTRB(width < 200 ? 9 : 12, 6, width < 200 ? 9 : 12, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: 39,
                                  child: Text(
                                    p['name'].toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  !sellable
                                      ? 'Tạm hết món'
                                      : p['availablePortions'] == null
                                      ? 'Đang nhận order'
                                      : 'Còn ${portionsOf(p)} suất',
                                  maxLines: 1,
                                  style: TextStyle(fontSize: 11, color: sellable ? muted : gold),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        money(p['price']),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: blue, fontSize: 16, letterSpacing: -.5, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Container(
                                      width: 29,
                                      height: 29,
                                      decoration: BoxDecoration(color: sellable ? blue : line, borderRadius: BorderRadius.circular(10)),
                                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 19),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        if (products.isEmpty) const EmptyContent('Không tìm thấy món', 'Thử từ khóa khác hoặc chọn tất cả danh mục.'),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget ticket() => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          color: const Color(0xFFEBF0E8),
          child: Row(
            children: [
              const Icon(Icons.receipt_long_outlined, color: blue, size: 25),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(table?['name'] ?? 'Phiếu order', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(table == null ? 'Chọn bàn để bắt đầu' : '${table?['area']} · ${table?['capacity']} chỗ', style: const TextStyle(color: muted, fontSize: 11)),
                  ],
                ),
              ),
              if (table != null) IconButton(tooltip: 'Chọn bàn', onPressed: () => setState(() => tab = 0), icon: const Icon(Icons.swap_horiz_rounded)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (table?['status'] == 'dirty')
                FilledButton.icon(
                  onPressed: s.busy ? null : () => guarded(context, () => s.mutate('table.clean', {'tableId': tableId})),
                  icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                  label: const Text('Đã dọn xong'),
                ),
              if (order != null) ...[
                const Text('Món đã gửi bếp', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 10),
                ...(order!['items'] as List).map((raw) {
                  final item = Map<String, dynamic>.from(raw);
                  return InkWell(
                    onTap: () => showOrderItemInfo(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: canvas, borderRadius: BorderRadius.circular(8)),
                            child: Text('${item['quantity']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item['name'].toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 4),
                                Text(statuses[item['status']] ?? '', style: TextStyle(fontSize: 10, color: statusColor(item['status']))),
                                if (item['note']?.toString().isNotEmpty == true) Text(item['note'], style: const TextStyle(color: muted, fontSize: 11)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: muted),
                        ],
                      ),
                    ),
                  );
                }),
                const Divider(height: 24),
                Row(
                  children: [
                    const Expanded(child: Text('Tổng đơn hiện tại', style: TextStyle(fontSize: 12))),
                    Text(money(order!['subtotal']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 12),
                if (s.can('pay'))
                  OutlinedButton.icon(
                    onPressed: s.busy || cart.isNotEmpty || !orderCanBePaid ? null : () => showPayment(context, s, order!),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: Text(orderCanBePaid ? 'Thanh toán' : 'Chờ phục vụ đủ món'),
                  ),
                Wrap(
                  spacing: 4,
                  children: [
                    if (s.can('order'))
                      TextButton.icon(
                        onPressed: s.busy || cart.isNotEmpty ? null : transfer,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                        label: const Text('Chuyển bàn', style: TextStyle(fontSize: 11)),
                      ),
                    if (s.can('cancel'))
                      TextButton(
                        onPressed: s.busy
                            ? null
                            : () async {
                                final reason = await askText(context, 'Lý do hủy order');
                                final current = order;
                                if (reason != null && current != null && mounted) {
                                  await guarded(context, () => s.mutate('order.cancel', {'orderId': current['id'], 'version': current['version'], 'reason': reason}));
                                }
                              },
                        child: const Text('Hủy đơn', style: TextStyle(color: Colors.red, fontSize: 11)),
                      ),
                  ],
                ),
                const Divider(height: 26),
              ],
              Row(
                children: [
                  const Expanded(
                    child: Text('Món mới', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  Text('$cartCount món', style: const TextStyle(fontSize: 11, color: muted)),
                ],
              ),
              if (cart.isEmpty) const EmptyContent('Phiếu đang trống', 'Chọn món bên thực đơn.\nMón mới sẽ xuất hiện tại đây.', icon: Icons.shopping_bag_outlined),
              ...cart.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(item['name'], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 8),
                          Text(money(item['price'] * item['quantity']), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Giảm số lượng',
                            visualDensity: VisualDensity.compact,
                            onPressed: s.busy
                                ? null
                                : () => setState(() {
                                    if (item['quantity'] <= 1) {
                                      cart.remove(item);
                                    } else {
                                      item['quantity']--;
                                    }
                                  }),
                            icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                          ),
                          Text('${item['quantity']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          IconButton(
                            tooltip: 'Tăng số lượng',
                            visualDensity: VisualDensity.compact,
                            onPressed: s.busy
                                ? null
                                : () {
                                    final product = s.rows('products').where((p) => p['id'] == item['productId']).firstOrNull;
                                    if (product != null) add(product);
                                  },
                            icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: s.busy
                                ? null
                                : () async {
                                    final note = await askText(
                                      context,
                                      'Ghi chú món',
                                      initialValue: item['note']?.toString() ?? '',
                                      allowEmpty: true,
                                    );
                                    if (note != null && mounted) {
                                      setState(() => item['note'] = note);
                                    }
                                  },
                            icon: const Icon(Icons.edit_note_rounded, size: 18),
                            label: const Text('Ghi chú', style: TextStyle(fontSize: 11)),
                          ),
                        ],
                      ),
                      if (item['note'].toString().isNotEmpty) Text(item['note'], style: const TextStyle(fontSize: 11, color: gold)),
                    ],
                  ),
                ),
              ),
              const Divider(height: 24),
              Row(
                children: [
                  const Expanded(
                    child: Text('Tạm tính món mới', style: TextStyle(fontSize: 12, color: muted)),
                  ),
                  Text(
                    money(total),
                    style: const TextStyle(fontSize: 22, letterSpacing: -.7, fontWeight: FontWeight.w800, color: blue),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: cart.isEmpty || s.busy || !s.online || table == null || table?['status'] == 'dirty' ? null : send,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(order == null ? 'Gửi order' : 'Gửi món bổ sung'),
              ),
              if (cart.isNotEmpty)
                TextButton(
                  onPressed: s.busy
                      ? null
                      : () async {
                          final agreed = await confirm(context, 'Bỏ món chưa gửi?', 'Order đã gửi bếp vẫn giữ nguyên.');
                          if (agreed && mounted) setState(cart.clear);
                        },
                  child: const Text('Bỏ món chưa gửi', style: TextStyle(fontSize: 11, color: muted)),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 850;
      final currentTab = !compact && tab == 2 ? 1 : tab;
      final content = currentTab == 0
          ? tables()
          : currentTab == 1
          ? menu()
          : ticket();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(
            'Bán hàng',
            '',
            action: table == null ? null : Tag(table!['name'], color: blue),
          ),
          SoftTabs(
            items: [
              ('0', 'Phòng / bàn', Icons.table_restaurant_outlined),
              ('1', 'Thực đơn', Icons.restaurant_menu_rounded),
              if (compact) ('2', 'Phiếu ($cartCount)', Icons.receipt_long_outlined),
            ],
            selected: '$currentTab',
            onChanged: (value) => setState(() => tab = int.parse(value)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: compact
                ? SingleChildScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, child: content)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: SingleChildScrollView(child: content)),
                      const SizedBox(width: 22),
                      SizedBox(width: 330, child: SingleChildScrollView(child: ticket())),
                    ],
                  ),
          ),
          if (compact && cart.isNotEmpty && tab != 2)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => setState(() => tab = 2),
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: Text('$cartCount món · ${money(total)} · Phiếu'),
                ),
              ),
            ),
        ],
      );
    },
  );
}
