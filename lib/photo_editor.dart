import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

// SQL chỉ lưu đường dẫn /media/..., file ảnh nằm trên máy chạy API.
String photoUrl(AppState state, String path) {
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  return '${state.api.base}${path.startsWith('/') ? '' : '/'}$path';
}

Future<Json?> editWithPhoto(BuildContext context, AppState state, {required bool ingredient, Json? item}) {
  return showDialog<Json>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PhotoEditor(state: state, ingredient: ingredient, item: item),
  );
}

class _PhotoEditor extends StatefulWidget {
  const _PhotoEditor({required this.state, required this.ingredient, this.item});

  final AppState state;
  final bool ingredient;
  final Json? item;

  @override
  State<_PhotoEditor> createState() => _PhotoEditorState();
}

class _PhotoEditorState extends State<_PhotoEditor> {
  final form = GlobalKey<FormState>();

  late final name = TextEditingController(text: widget.item?['name']?.toString());
  late final price = TextEditingController(text: (widget.item?['price'] ?? (widget.ingredient ? 0 : 35000)).toString());
  late final description = TextEditingController(text: widget.item?['description']?.toString());
  late final unit = TextEditingController(text: widget.item?['unit']?.toString());
  late final threshold = TextEditingController(text: (widget.item?['threshold'] ?? 0).toString());

  late String imagePath = widget.item?['imageUrl']?.toString() ?? '';
  late String categoryId = widget.item?['categoryId']?.toString() ?? widget.state.rows('categories').firstOrNull?['id']?.toString() ?? '';
  late String icon = widget.item?['icon']?.toString() ?? 'coffee';
  late bool available = widget.item?['available'] != false;
  late bool active = widget.item?['active'] != false;

  bool uploading = false;

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    description.dispose();
    unit.dispose();
    threshold.dispose();
    super.dispose();
  }

  // Xác định định dạng theo nội dung file, không tin phần đuôi tên file.
  String? mimeOf(List<int> bytes) {
    if (bytes.length < 12) return null;
    if (bytes[0] == 0xff && bytes[1] == 0xd8) return 'image/jpeg';
    if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e) {
      return 'image/png';
    }
    if (ascii.decode(bytes.sublist(0, 4)) == 'RIFF' && ascii.decode(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  Future<void> choosePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;

    setState(() => uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final mimeType = mimeOf(bytes);

      if (bytes.length > 15 * 1024 * 1024) {
        throw const ApiException('Ảnh tối đa 15 MB.');
      }
      if (mimeType == null) {
        throw const ApiException('Chỉ chọn ảnh JPG, PNG hoặc WEBP.');
      }

      // Điện thoại gửi ảnh đến API; API lưu file và trả lại đường dẫn.
      final response = await http
          .post(
            Uri.parse('${widget.state.api.base}/api/uploads/images'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer ${widget.state.api.token}'},
            body: jsonEncode({'mimeType': mimeType, 'scope': widget.ingredient ? 'ingredient' : 'product', 'data': base64Encode(bytes)}),
          )
          .timeout(const Duration(seconds: 60));

      final result = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
      if (response.statusCode != 201) {
        throw ApiException(result['error']?.toString() ?? 'Tải ảnh thất bại.');
      }
      if (mounted) {
        setState(() => imagePath = result['path'].toString());
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  void save() {
    if (uploading || !form.currentState!.validate()) return;

    Navigator.pop<Json>(context, {
      'name': name.text.trim(),
      'price': int.parse(price.text),
      'description': description.text.trim(),
      'imageUrl': imagePath,
      if (widget.ingredient) ...{
        'unit': unit.text.trim(),
        'threshold': double.parse(threshold.text),
      } else ...{
        'categoryId': categoryId,
        'icon': icon,
        'available': available,
        'active': active,
      },
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.state.rows('categories');

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 580, maxHeight: MediaQuery.sizeOf(context).height * .9),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                widget.item == null ? 'Thêm ${widget.ingredient ? 'nguyên liệu' : 'món'}' : 'Sửa ${widget.ingredient ? 'nguyên liệu' : 'món'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Form(
                  key: form,
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: imagePath.isEmpty
                            ? Container(height: 170, width: double.infinity, color: const Color(0xFFEAF3FF), child: const Icon(Icons.add_photo_alternate_outlined, size: 48))
                            : Image.network(
                                photoUrl(widget.state, imagePath),
                                height: 170,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(height: 170, child: Center(child: Text('Không tải được ảnh'))),
                              ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: uploading ? null : choosePhoto,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(uploading ? 'Đang tải...' : 'Chọn ảnh từ máy'),
                          ),
                          if (imagePath.isNotEmpty) TextButton(onPressed: uploading ? null : () => setState(() => imagePath = ''), child: const Text('Bỏ ảnh')),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: name,
                        decoration: const InputDecoration(labelText: 'Tên'),
                        validator: (value) => value == null || value.trim().isEmpty ? 'Nhập tên' : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: price,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: widget.ingredient ? 'Giá nhập / đơn vị' : 'Giá bán (VNĐ)'),
                        validator: (value) {
                          final number = int.tryParse(value ?? '');
                          return number == null || number < 0 || number > 100000000 ? 'Nhập số nguyên từ 0 đến 100 triệu' : null;
                        },
                      ),
                      const SizedBox(height: 10),
                      if (widget.ingredient) ...[
                        TextFormField(
                          controller: unit,
                          decoration: const InputDecoration(labelText: 'Đơn vị (g, ml...)'),
                          validator: (value) => value == null || value.trim().isEmpty ? 'Nhập đơn vị' : null,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: threshold,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Ngưỡng cảnh báo'),
                          validator: (value) {
                            final number = double.tryParse(value ?? '');
                            return number == null || number < 0 || number > 100000000 ? 'Nhập số không âm' : null;
                          },
                        ),
                      ] else ...[
                        DropdownButtonFormField<String>(
                          initialValue: categoryId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Danh mục'),
                          items: categories.map((category) {
                            return DropdownMenuItem<String>(value: category['id'].toString(), child: Text(category['name'].toString()));
                          }).toList(),
                          onChanged: (value) {
                            setState(() => categoryId = value ?? '');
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
                            setState(() => icon = value ?? 'coffee');
                          },
                        ),
                        SwitchListTile(
                          value: available,
                          title: const Text('Đang bán'),
                          onChanged: (value) {
                            setState(() => available = value);
                          },
                        ),
                        SwitchListTile(
                          value: active,
                          title: const Text('Hiển thị trong thực đơn'),
                          onChanged: (value) {
                            setState(() => active = value);
                          },
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: description,
                        maxLines: 3,
                        maxLength: 500,
                        decoration: const InputDecoration(labelText: 'Mô tả'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: uploading ? null : save, child: const Text('Lưu')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
