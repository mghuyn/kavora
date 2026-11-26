import 'package:flutter/material.dart';

import 'api.dart';
import 'app_image.dart';
import 'state.dart';

Future<Json?> showProductEditor(BuildContext context, {required AppState state, Json? product, String? preferredCategory}) {
  return showDialog<Json>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductEditor(state: state, product: product, preferredCategory: preferredCategory),
  );
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({required this.state, this.product, this.preferredCategory});

  final AppState state;
  final Json? product;
  final String? preferredCategory;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.product?['name']?.toString() ?? '');
  late final price = TextEditingController(text: widget.product?['price']?.toString() ?? '35000');
  late final description = TextEditingController(text: widget.product?['description']?.toString() ?? '');

  late String categoryId;
  late String icon;
  late String imagePath;
  late bool available;
  late bool active;

  List<Json> get categories => widget.state.rows('categories');

  @override
  void initState() {
    super.initState();
    categoryId = widget.product?['categoryId']?.toString() ?? widget.preferredCategory ?? categories.first['id'].toString();
    icon = widget.product?['icon']?.toString() ?? 'coffee';
    imagePath = widget.product?['imageUrl']?.toString() ?? '';
    available = widget.product?['available'] != false;
    active = widget.product?['active'] != false;
  }

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    description.dispose();
    super.dispose();
  }

  void save() {
    if (!form.currentState!.validate()) return;
    Navigator.pop<Json>(context, {
      'name': name.text.trim(),
      'price': int.parse(price.text.trim()),
      'categoryId': categoryId,
      'description': description.text.trim(),
      'imageUrl': imagePath,
      'icon': icon,
      'available': available,
      'active': active,
    });
  }

  Widget fields() {
    return Form(
      key: form,
      child: Column(
        children: [
          TextFormField(
            controller: name,
            onChanged: (_) => setState(() {}),
            maxLength: 120,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Tên món'),
            validator: (value) => value == null || value.trim().isEmpty ? 'Nhập tên món' : null,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: price,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Giá bán (VNĐ)'),
            validator: (value) {
              final number = int.tryParse(value ?? '');
              if (number == null || number < 0 || number > 100000000) {
                return 'Nhập giá từ 0 đến 100 triệu';
              }
              return null;
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Danh mục'),
            items: categories.map((item) {
              return DropdownMenuItem(value: item['id'].toString(), child: Text(item['name'].toString()));
            }).toList(),
            onChanged: (value) {
              if (value != null) setState(() => categoryId = value);
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: icon,
            decoration: const InputDecoration(labelText: 'Loại món'),
            items: const [
              DropdownMenuItem(value: 'coffee', child: Text('Cà phê')),
              DropdownMenuItem(value: 'tea', child: Text('Trà / nước')),
              DropdownMenuItem(value: 'food', child: Text('Món ăn')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => icon = value);
            },
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: description,
            maxLength: 500,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Mô tả món', alignLabelWithHint: true),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: available,
            title: const Text('Đang nhận order'),
            onChanged: (value) => setState(() => available = value),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: active,
            title: const Text('Hiển thị trong thực đơn'),
            onChanged: (value) => setState(() => active = value),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 720;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 780, maxHeight: screen.height * .92),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 10, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.product == null ? 'Thêm món mới' : 'Chỉnh sửa món', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: compact
                    ? Column(
                        children: [
                          DeviceImageField(
                            state: widget.state,
                            value: imagePath,
                            placeholderAsset: demoFoodPhoto(name.text),
                            onChanged: (value) {
                              setState(() => imagePath = value);
                            },
                          ),
                          const SizedBox(height: 20),
                          fields(),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 300,
                            child: DeviceImageField(
                              state: widget.state,
                              value: imagePath,
                              placeholderAsset: demoFoodPhoto(name.text),
                              onChanged: (value) {
                                setState(() => imagePath = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(child: fields()),
                        ],
                      ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
                  const SizedBox(width: 8),
                  FilledButton.icon(onPressed: save, icon: const Icon(Icons.save_outlined), label: const Text('Lưu món')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
