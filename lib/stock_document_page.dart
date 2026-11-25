import 'package:flutter/material.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

Future<void> openStockDocument(
  BuildContext context,
  AppState state, {
  String initialKind = 'receipt',
}) async {
  if (!state.can('stock')) return;
  try {
    // Đọc trực tiếp để không dùng tồn kho cache nếu refresh gặp lỗi.
    final snapshot = await state.api.bootstrap();
    final items = (snapshot['ingredients'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (!context.mounted) return;
    if (items.isEmpty) {
      showError(context, 'Thêm mặt hàng/nguyên liệu trong kho trước.');
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _StockDocumentPage(
          state: state,
          initialKind: initialKind,
          items: items,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _StockDocumentPage extends StatefulWidget {
  const _StockDocumentPage({
    required this.state,
    required this.initialKind,
    required this.items,
  });
  final AppState state;
  final String initialKind;
  final List<Json> items;

  @override
  State<_StockDocumentPage> createState() => _StockDocumentPageState();
}

class _StockDocumentPageState extends State<_StockDocumentPage> {
  late String kind = widget.initialKind;
  List<Json> get items => widget.items;
  final Map<String, TextEditingController> quantities = {};
  final note = TextEditingController();
  final form = GlobalKey<FormState>();
  late final reference = TextEditingController(
    text: 'PK${DateTime.now().microsecondsSinceEpoch}',
  );
  String query = '';
  String? error;
  bool saving = false;
  static const labels = {
    'receipt': 'Nhập kho',
    'issue': 'Xuất kho',
    'count': 'Kiểm kê',
  };

  num stock(Json item) => item['stock'] as num? ?? 0;
  String idOf(Json item) => item['id'].toString();
  num? parse(String value) => num.tryParse(value.trim().replaceAll(',', '.'));
  String fmt(num value) =>
      value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  num delta(Json item, num quantity) => switch (kind) {
    'count' => quantity - stock(item),
    'issue' => -quantity,
    _ => quantity,
  };

  String? quantityError(Json item, String value) {
    final n = parse(value);
    if (n == null ||
        !n.isFinite ||
        n < 0 ||
        n > 100000000 ||
        (kind != 'count' && n == 0)) {
      return kind == 'count'
          ? 'Nhập số thực đếm từ 0'
          : 'Nhập số lượng lớn hơn 0';
    }
    if ((n * 1000 - (n * 1000).round()).abs() > 0.00001)
      return 'Tối đa 3 số thập phân';
    if (kind == 'issue' && n > stock(item)) return 'Vượt tồn kho';
    return null;
  }

  void toggle(Json item, bool checked) {
    final id = idOf(item);
    if (checked && quantities.length >= 60) {
      showError(context, 'Tối đa 60 mặt hàng một phiếu.');
      return;
    }
    setState(() {
      if (checked) {
        quantities[id] = TextEditingController();
      } else {
        final removed = quantities.remove(id);
        WidgetsBinding.instance.addPostFrameCallback((_) => removed?.dispose());
      }
    });
  }

  void changeKind(String? value) {
    if (value == null || value == kind) return;
    setState(() {
      kind = value;
      for (final c in quantities.values) {
        c.clear();
      }
      error = null;
    });
  }

  Future<void> save() async {
    if (saving) return;
    if (quantities.isEmpty) {
      setState(() => error = 'Chọn ít nhất một mặt hàng.');
      return;
    }
    if (!form.currentState!.validate()) return;
    final lines = <Json>[];
    for (final item in items) {
      final c = quantities[idOf(item)];
      if (c == null) continue;
      final validation = quantityError(item, c.text);
      if (validation != null) {
        setState(() {
          error = '${item['name']}: $validation';
          query = '';
        });
        return;
      }
      lines.add({
        'ingredientId': idOf(item),
        'quantity': parse(c.text),
        if (kind == 'count') 'expectedStock': stock(item),
      });
    }
    final agreed = await confirm(
      context,
      'Xác nhận ${labels[kind]}',
      'Lưu ${lines.length} mặt hàng và cập nhật tồn kho ngay? Phiếu được lưu vào lịch sử kho.',
    );
    if (!agreed || !mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.state.mutate('stock.document', {
        'kind': kind,
        'reference': reference.text.trim(),
        'note': note.text.trim(),
        'lines': lines,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã lưu phiếu kho.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    for (final c in quantities.values) {
      c.dispose();
    }
    note.dispose();
    reference.dispose();
    super.dispose();
  }

  Widget itemCard(Json item) {
    final c = quantities[idOf(item)];
    final unit = item['unit']?.toString() ?? '';
    final amount = c == null ? null : parse(c.text);
    final diff = amount == null || !amount.isFinite
        ? null
        : delta(item, amount);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: c != null,
              onChanged: saving ? null : (v) => toggle(item, v == true),
              title: Text(
                item['name']?.toString() ?? '',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Tồn hệ thống: ${fmt(stock(item))} $unit'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (c != null) ...[
              TextFormField(
                controller: c,
                enabled: !saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: kind == 'count' ? 'Số lượng thực đếm' : 'Số lượng',
                  suffixText: unit,
                ),
                validator: (value) => quantityError(item, value ?? ''),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              if (diff != null)
                Text(
                  'Chênh lệch: ${diff > 0 ? '+' : ''}${fmt(diff)} $unit  •  Tồn sau: ${fmt(stock(item) + diff)} $unit',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: diff < 0 ? Colors.red : Colors.green.shade800,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = items.where((item) {
      return item['name'].toString().toLowerCase().contains(
            query.toLowerCase(),
          ) ||
          quantities.containsKey(idOf(item));
    }).toList();

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(title: Text(labels[kind] ?? 'Phiếu kho')),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Form(
                  key: form,
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(16),
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: kind,
                        decoration: const InputDecoration(
                          labelText: 'Loại phiếu',
                        ),
                        items: labels.entries.map((e) {
                          return DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          );
                        }).toList(),
                        onChanged: saving ? null : changeKind,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: reference,
                        enabled: !saving,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'Số chứng từ',
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Nhập số chứng từ'
                            : null,
                      ),
                      TextFormField(
                        controller: note,
                        enabled: !saving,
                        maxLength: 200,
                        decoration: const InputDecoration(
                          labelText: 'Lý do / ghi chú',
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Nhập lý do' : null,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        kind == 'count'
                            ? 'Chọn mặt hàng và nhập số lượng thực đếm.'
                            : 'Chọn mặt hàng cần nhập hoặc xuất.',
                        style: const TextStyle(color: muted),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        enabled: !saving,
                        onChanged: (v) {
                          setState(() => query = v);
                        },
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Tìm mặt hàng trong kho',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Đã chọn ${quantities.length}/60 mặt hàng',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      if (shown.isEmpty) const Text('Không tìm thấy mặt hàng.'),
                      ...shown.map(itemCard),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          save();
                        },
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    saving
                        ? 'Đang lưu...'
                        : 'Xác nhận ${labels[kind]} (${quantities.length})',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
