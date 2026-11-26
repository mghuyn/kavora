import 'package:flutter/material.dart';

import 'api.dart';
import 'app_image.dart';
import 'ingredient_images.dart';
import 'state.dart';

Future<Json?> showIngredientEditor(BuildContext context, {required AppState state, Json? ingredient}) {
  return showDialog<Json>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _IngredientEditor(state: state, ingredient: ingredient),
  );
}

class _IngredientEditor extends StatefulWidget {
  const _IngredientEditor({required this.state, this.ingredient});

  final AppState state;
  final Json? ingredient;

  @override
  State<_IngredientEditor> createState() => _IngredientEditorState();
}

class _IngredientEditorState extends State<_IngredientEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.ingredient?['name']?.toString() ?? '');
  late final unit = TextEditingController(text: widget.ingredient?['unit']?.toString() ?? 'g');
  late final threshold = TextEditingController(text: widget.ingredient?['threshold']?.toString() ?? '0');
  late final price = TextEditingController(text: widget.ingredient?['price']?.toString() ?? '0');
  late final description = TextEditingController(text: widget.ingredient?['description']?.toString() ?? '');
  late String imagePath = ingredientImagePath(widget.ingredient ?? {});

  @override
  void dispose() {
    name.dispose();
    unit.dispose();
    threshold.dispose();
    price.dispose();
    description.dispose();
    super.dispose();
  }

  void save() {
    if (!form.currentState!.validate()) return;
    Navigator.pop<Json>(context, {
      'name': name.text.trim(),
      'unit': unit.text.trim(),
      'threshold': double.parse(threshold.text.trim().replaceAll(',', '.')),
      'price': int.parse(price.text.trim()),
      'description': description.text.trim(),
      'imageUrl': imagePath,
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
            decoration: const InputDecoration(labelText: 'Tên nguyên liệu'),
            validator: (value) => value == null || value.trim().isEmpty ? 'Nhập tên nguyên liệu' : null,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: unit,
                  maxLength: 20,
                  decoration: const InputDecoration(labelText: 'Đơn vị'),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Nhập đơn vị' : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: threshold,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Ngưỡng sắp hết'),
                  validator: (value) {
                    final number = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
                    return number == null || number < 0 ? 'Nhập số từ 0 trở lên' : null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: price,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Giá nhập tham khảo / đơn vị', suffixText: 'đ'),
            validator: (value) {
              final number = int.tryParse(value ?? '');
              return number == null || number < 0 || number > 100000000 ? 'Nhập giá từ 0 đến 100 triệu' : null;
            },
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: description,
            minLines: 3,
            maxLines: 5,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Mô tả nguyên liệu', alignLabelWithHint: true),
          ),
          const SizedBox(height: 2),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Tồn kho được cập nhật bằng phiếu nhập, xuất hoặc kiểm kê.', style: TextStyle(color: Colors.blueGrey, fontSize: 11)),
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
                    child: Text(widget.ingredient == null ? 'Thêm nguyên liệu' : 'Chỉnh sửa nguyên liệu', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
                  ),
                  IconButton(tooltip: 'Đóng', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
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
                            scope: 'ingredient',
                            placeholderAsset: ingredientDemoPhoto(name.text),
                            icon: Icons.inventory_2_outlined,
                            onChanged: (value) => setState(() => imagePath = value),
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
                              scope: 'ingredient',
                            placeholderAsset: ingredientDemoPhoto(name.text),
                              icon: Icons.inventory_2_outlined,
                              onChanged: (value) => setState(() => imagePath = value),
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
                  FilledButton.icon(onPressed: save, icon: const Icon(Icons.save_outlined), label: const Text('Lưu nguyên liệu')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
