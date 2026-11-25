import 'package:flutter/material.dart';

import 'api.dart';

class OperationField {
  const OperationField(this.keyName, this.label, {this.initial = '', this.options, this.numeric = false, this.isRequired = true});
  final String keyName, label, initial;
  final Map<String, String>? options;
  final bool numeric, isRequired;
}

// Hộp nhập chung cho các nghiệp vụ ngắn. Dữ liệu vẫn được kiểm tra lại ở API.
Future<Json?> operationForm(BuildContext context, String title, List<OperationField> fields, {String? note, String submitLabel = 'Lưu'}) async {
  final formKey = GlobalKey<FormState>();
  final controllers = {for (final field in fields) field.keyName: TextEditingController(text: field.initial)};
  try {
    return await showDialog<Json>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (note != null) Padding(padding: const EdgeInsets.only(bottom: 18), child: Text(note)),
                  for (final field in fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: field.options != null
                          ? DropdownButtonFormField<String>(
                              initialValue: field.options!.containsKey(field.initial) ? field.initial : null,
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
                              onChanged: (value) => controllers[field.keyName]!.text = value ?? '',
                              validator: (value) => field.isRequired && (value == null || value.isEmpty) ? 'Hãy chọn ${field.label.toLowerCase()}.' : null,
                            )
                          : TextFormField(
                              controller: controllers[field.keyName],
                              maxLength: field.numeric ? 12 : 300,
                              keyboardType: field.numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                              decoration: InputDecoration(labelText: field.label, counterText: ''),
                              validator: (value) {
                                if (field.isRequired && (value ?? '').trim().isEmpty) {
                                  return 'Vui lòng nhập ${field.label.toLowerCase()}.';
                                }
                                final parsed = num.tryParse((value ?? '').replaceAll(',', '.'));
                                if (field.numeric && (parsed == null || !parsed.isFinite)) {
                                  return 'Nhập một số hợp lệ.';
                                }
                                return null;
                              },
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Quay lại')),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) {
                return;
              }
              Navigator.pop(dialogContext, <String, dynamic>{
                for (final field in fields)
                  field.keyName: field.numeric ? num.parse(controllers[field.keyName]!.text.replaceAll(',', '.')) : controllers[field.keyName]!.text.trim(),
              });
            },
            child: Text(submitLabel),
          ),
        ],
      ),
    );
  } finally {
    // Đợi route đóng hẳn trước khi giải phóng controller còn gắn với animation.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final controller in controllers.values) {
      controller.dispose();
    }
  }
}
