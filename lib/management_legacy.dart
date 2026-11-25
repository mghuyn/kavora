import 'package:flutter/material.dart';

import 'api.dart';
import 'detail_sheet.dart';
import 'state.dart';
import 'ui.dart';

// Một biểu mẫu dùng chung cho tài khoản, danh mục, bàn và phiếu kho.
class Field {
  const Field(this.key, this.label, {this.type = 'text', this.options, this.optional = false});

  final String key, label, type;
  final Map<String, String>? options;
  final bool optional;
}

Future<Json?> editForm(BuildContext context, String title, List<Field> fields, [Json initial = const {}]) {
  return showDialog<Json>(
    context: context,
    builder: (context) => EditForm(title: title, fields: fields, initial: initial),
  );
}

class EditForm extends StatefulWidget {
  const EditForm({super.key, required this.title, required this.fields, required this.initial});
  final String title;
  final List<Field> fields;
  final Json initial;

  @override
  State<EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<EditForm> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final values = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      if (field.type == 'bool' || field.options != null) {
        values[field.key] = widget.initial[field.key] ?? (field.type == 'bool' ? true : field.options!.keys.first);
      } else {
        controllers[field.key] = TextEditingController(text: widget.initial[field.key]?.toString() ?? '');
      }
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void save() {
    if (!form.currentState!.validate()) return;
    final data = <String, dynamic>{...values};
    for (final field in widget.fields) {
      final controller = controllers[field.key];
      if (controller == null) continue;
      final value = controller.text.trim();
      data[field.key] = switch (field.type) {
        'int' => int.parse(value),
        'number' => double.parse(value),
        _ => value,
      };
    }
    Navigator.pop(context, data);
  }

  Widget input(Field field) {
    if (field.type == 'bool') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.label),
        value: values[field.key] == true,
        onChanged: (checked) => setState(() => values[field.key] = checked),
      );
    }
    if (field.options != null) {
      return DropdownButtonFormField<String>(
        initialValue: field.options!.containsKey(values[field.key]) ? values[field.key] as String : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: field.label),
        items: field.options!.entries
            .map(
              (entry) => DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: (value) => values[field.key] = value,
        validator: (value) => value == null ? 'Chọn một giá trị' : null,
      );
    }
    return TextFormField(
      controller: controllers[field.key],
      obscureText: field.type == 'password',
      keyboardType: ['int', 'number'].contains(field.type) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: field.label),
      validator: (raw) {
        final value = (raw ?? '').trim();
        if (value.isEmpty && !field.optional) return 'Nhập ${field.label}';
        if (value.isEmpty) return null;
        if (field.type == 'int' && int.tryParse(value) == null) {
          return 'Nhập số nguyên';
        }
        if (field.type == 'number' && double.tryParse(value) == null) {
          return 'Nhập số, phần thập phân dùng dấu chấm';
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 430,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: widget.fields.map((field) => Padding(padding: const EdgeInsets.only(bottom: 12), child: input(field))).toList(),
          ),
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
      FilledButton(onPressed: save, child: const Text('Lưu')),
    ],
  );
}

// inventory_pages.dart gọi trang này để chỉnh danh mục và bàn.
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.state});
  final AppState state;
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String kind = 'categories';

  Future<void> edit([Json? item]) async {
    final fields = kind == 'categories'
        ? [const Field('name', 'Tên danh mục')]
        : [const Field('name', 'Tên bàn'), const Field('area', 'Khu vực'), const Field('capacity', 'Số chỗ', type: 'int'), const Field('active', 'Hoạt động', type: 'bool')];
    final data = await editForm(context, item == null ? 'Thêm mới' : 'Chỉnh sửa', fields, item ?? {'area': 'Tầng trệt', 'capacity': 4});
    if (data == null || !mounted) return;
    await guarded(context, () => widget.state.mutate('catalog.save', {'kind': kind, if (item != null) 'id': item['id'], 'data': data}));
  }

  Future<void> remove(Json item) async {
    final agreed = await confirm(context, 'Xác nhận', 'Xóa hoặc ngừng dùng ${item['name']}?');
    if (!agreed || !mounted) return;
    await guarded(context, () => widget.state.mutate('catalog.delete', {'kind': kind, 'id': item['id']}));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final rows = state.rows(kind);
    return Column(
      children: [
        Row(
          children: [
            ChoiceChip(label: const Text('Danh mục'), selected: kind == 'categories', onSelected: (_) => setState(() => kind = 'categories')),
            const SizedBox(width: 8),
            ChoiceChip(label: const Text('Bàn'), selected: kind == 'tables', onSelected: (_) => setState(() => kind = 'tables')),
            const Spacer(),
            IconButton.filled(onPressed: state.busy ? null : () => edit(), icon: const Icon(Icons.add)),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              if (rows.isEmpty) const ListTile(title: Text('Chưa có dữ liệu.')),
              ...rows.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(kind == 'tables' ? Icons.table_restaurant_outlined : Icons.category_outlined, color: blue),
                      title: Text(item['name']?.toString() ?? ''),
                      subtitle: kind == 'tables'
                          ? Text(
                              '${item['area']} · ${item['capacity']} chỗ · '
                              '${statuses[item['status']] ?? item['status']}',
                            )
                          : const Text('Danh mục thực đơn'),
                      trailing: Wrap(
                        spacing: 2,
                        children: [
                          IconButton(onPressed: state.busy ? null : () => edit(item), icon: const Icon(Icons.edit_outlined)),
                          IconButton(onPressed: state.busy ? null : () => remove(item), icon: const Icon(Icons.delete_outline)),
                        ],
                      ),
                    ),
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

// Phiếu kho ghi vào SQL; bếp trừ nguyên liệu qua quy trình order riêng.
class StockPage extends StatelessWidget {
  const StockPage({super.key, required this.state});
  final AppState state;

  String documentKind(dynamic value) => const {'receipt': 'Nhập kho', 'issue': 'Xuất kho', 'count': 'Kiểm kê'}[value] ?? value?.toString() ?? '';

  Json? ingredientOf(dynamic id) => state.rows('ingredients').where((ingredient) => ingredient['id'] == id).firstOrNull;

  Future<void> showDocument(BuildContext context, Json document) async {
    final lines = (document['items'] as List? ?? []).map((item) => Map<String, dynamic>.from(item)).toList();
    await showAppDetail(
      context,
      title: document['reference']?.toString() ?? 'Phiếu kho',
      subtitle: documentKind(document['kind']),
      child: Column(
        children: [
          DetailSection(
            title: 'Thông tin chứng từ',
            children: [
              DetailRow('Số chứng từ', document['reference']?.toString() ?? ''),
              DetailRow('Loại phiếu', documentKind(document['kind'])),
              DetailRow('Nội dung', document['note']?.toString() ?? ''),
              DetailRow('Mã nhân viên', shortCode(document['userId'])),
              DetailRow('Thời gian', document['createdAt']?.toString() ?? ''),
            ],
          ),
          DetailSection(
            title: 'Chi tiết nguyên liệu',
            children: lines.isEmpty
                ? const [DetailRow('Dữ liệu', 'Phiếu chưa có dòng chi tiết')]
                : lines.map((line) {
                    final ingredient = ingredientOf(line['ingredientId']);
                    final unit = ingredient?['unit']?.toString() ?? '';
                    return DetailRow(
                      ingredient?['name']?.toString() ?? 'Nguyên liệu',
                      '${line['previousQty']} → ${line['newQty']} $unit '
                      '(${(line['changeQty'] as num?)?.isNegative == true ? '' : '+'}'
                      '${line['changeQty']} $unit)',
                    );
                  }).toList(),
          ),
        ],
      ),
    );
  }

  Future<void> showMovement(BuildContext context, Json movement) async {
    final ingredient = ingredientOf(movement['ingredientId']);
    final delta = movement['delta'] as num? ?? 0;
    await showAppDetail(
      context,
      title: ingredient?['name']?.toString() ?? 'Biến động kho',
      subtitle: delta >= 0 ? 'Nhập thêm nguyên liệu' : 'Xuất / sử dụng nguyên liệu',
      child: DetailSection(
        title: 'Chi tiết biến động',
        children: [
          DetailRow('Số lượng', '${delta >= 0 ? '+' : ''}$delta ${ingredient?['unit'] ?? ''}', valueColor: delta >= 0 ? Colors.green : Colors.red),
          DetailRow('Lý do', movement['reason']?.toString() ?? ''),
          DetailRow('Mã nhân viên', shortCode(movement['userId'])),
          DetailRow('Thời gian', movement['createdAt']?.toString() ?? ''),
        ],
      ),
    );
  }

  Future<void> createDocument(BuildContext context) async {
    final ingredients = state.rows('ingredients');
    if (ingredients.isEmpty) {
      showError(context, 'Thêm nguyên liệu trước khi lập phiếu.');
      return;
    }
    final data = await editForm(
      context,
      'Lập phiếu kho',
      [
        const Field('kind', 'Loại phiếu', options: {'receipt': 'Nhập kho', 'issue': 'Xuất kho', 'count': 'Kiểm kê'}),
        Field('ingredientId', 'Nguyên liệu', options: {for (final item in ingredients) item['id']: '${item['name']} (${item['unit']})'}),
        const Field('reference', 'Số chứng từ'),
        const Field('quantity', 'Số lượng', type: 'number'),
        const Field('note', 'Lý do'),
      ],
      {'reference': 'PK${DateTime.now().millisecondsSinceEpoch}'},
    );
    if (data == null || !context.mounted) return;
    await guarded(
      context,
      () => state.mutate('stock.document', {
        'kind': data['kind'],
        'reference': data['reference'],
        'note': data['note'],
        'lines': [
          {'ingredientId': data['ingredientId'], 'quantity': data['quantity']},
        ],
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final docs = state.rows('stockDocs');
    final movements = state.rows('movements');
    final ingredients = state.rows('ingredients');
    return Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Nhập · xuất · kiểm kê', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            FilledButton.icon(onPressed: state.busy ? null : () => createDocument(context), icon: const Icon(Icons.add), label: const Text('Lập phiếu')),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              const Text('Phiếu kho gần nhất', style: TextStyle(fontWeight: FontWeight.w700)),
              if (docs.isEmpty) const ListTile(title: Text('Chưa có phiếu kho.')),
              ...docs.map(
                (doc) => ListTile(
                  onTap: () => showDocument(context, doc),
                  leading: const Icon(Icons.description_outlined, color: blue),
                  title: Text(doc['reference']?.toString() ?? ''),
                  subtitle: Text('${documentKind(doc['kind'])} · ${doc['note'] ?? ''}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${(doc['items'] as List? ?? []).length} mặt hàng'),
                      const Icon(Icons.chevron_right_rounded, color: muted),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Biến động kho', style: TextStyle(fontWeight: FontWeight.w700)),
              if (movements.isEmpty) const ListTile(title: Text('Chưa có biến động kho.')),
              ...movements.map((movement) {
                final item = ingredients.where((ingredient) => ingredient['id'] == movement['ingredientId']).firstOrNull;
                return ListTile(
                  onTap: () => showMovement(context, movement),
                  title: Text(item?['name']?.toString() ?? 'Nguyên liệu'),
                  subtitle: Text(movement['reason']?.toString() ?? ''),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${movement['delta']} ${item?['unit'] ?? ''}'),
                      const Icon(Icons.chevron_right_rounded, color: muted),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

class UsersPage extends StatelessWidget {
  const UsersPage({super.key, required this.state});
  final AppState state;

  Future<void> edit(BuildContext context, [Json? user]) async {
    final data = await editForm(context, user == null ? 'Cấp tài khoản' : 'Cập nhật tài khoản', [
      const Field('username', 'Tên đăng nhập không dấu'),
      const Field('name', 'Họ tên'),
      Field(
        'role',
        'Vai trò',
        options: {
          for (final role in roleNames.entries)
            if (role.key != 'admin' || state.user['role'] == 'admin') role.key: role.value,
        },
      ),
      Field('password', user == null ? 'Mật khẩu ít nhất 10 ký tự' : 'Mật khẩu mới (để trống nếu giữ)', type: 'password', optional: user != null),
      const Field('active', 'Cho phép đăng nhập', type: 'bool'),
    ], user ?? {'role': 'waiter'});
    if (data == null || !context.mounted) return;
    await guarded(context, () => state.mutate('user.save', {...data, if (user != null) 'id': user['id']}));
  }

  @override
  Widget build(BuildContext context) {
    final users = state.rows('users');
    return Column(
      children: [
        PageTitle(
          'Nhân viên & phân quyền',

          action: IconButton.filled(onPressed: state.busy ? null : () => edit(context), icon: const Icon(Icons.person_add)),
        ),
        Expanded(
          child: ListView(
            children: [
              if (users.isEmpty) const ListTile(title: Text('Chưa có nhân viên.')),
              ...users.map(
                (user) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline, color: blue),
                      title: Text(user['name']?.toString() ?? ''),
                      subtitle: Text(
                        '${user['username']} · '
                        '${roleNames[user['role']] ?? user['role']}',
                      ),
                      trailing: IconButton(onPressed: state.busy ? null : () => edit(context, user), icon: const Icon(Icons.edit_outlined)),
                    ),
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

// Tên cũ còn dùng trong export; trang chính ở inventory_pages.dart.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const PageTitle('Tổng quan'),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          Panel(child: Text('Bàn: ${state.rows('tables').length}')),
          Panel(child: Text('Đơn đang mở: ${state.rows('orders').length}')),
        ],
      ),
    ],
  );
}
