import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';

String shortCode(dynamic value) {
  final text = value?.toString() ?? '';
  return text.length <= 8 ? text : text.substring(0, 8);
}

// Màu dùng chung để các màn hình cùng một ngôn ngữ thiết kế.
const ink = Color(0xFF202D29);
const blue = Color(0xFF28634F);
const gold = Color(0xFFBD7D38);
const muted = Color(0xFF738079);
const canvas = Color(0xFFF5F6F2);
const line = Color(0xFFE7EBE5);

String money(dynamic value) => '${NumberFormat('#,##0', 'vi_VN').format(value ?? 0)} ₫';

const roleNames = {
  'admin': 'Quản trị viên',
  'manager': 'Quản lý',
  'cashier': 'Thu ngân',
  'waiter': 'Phục vụ',
  'kitchen': 'Bếp / Pha chế',
  'stock': 'Nhân viên kho',
  'accountant': 'Kế toán',
};

const statuses = {
  'available': 'Trống',
  'occupied': 'Đang phục vụ',
  'dirty': 'Cần dọn',
  'pending': 'Chờ chuẩn bị',
  'preparing': 'Đang chuẩn bị',
  'ready': 'Sẵn sàng',
  'served': 'Đã phục vụ',
  'cancelled': 'Đã hủy',
  'paid': 'Đã thanh toán',
};

Color statusColor(String value) => switch (value) {
  'available' || 'served' => const Color(0xFF14886D),
  'pending' || 'dirty' => const Color(0xFFD48E35),
  'ready' => const Color(0xFF806BC4),
  'cancelled' => const Color(0xFFCB5960),
  _ => blue,
};

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color = blue});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(999)),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: line),
    );

    // Material là bề mặt cho ListTile/InkWell bên trong card.
    return Material(
      color: Colors.white,
      elevation: 0,
      shadowColor: ink.withValues(alpha: .10),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Theme.of(context).scaffoldBackgroundColor, Colors.white, Theme.of(context).scaffoldBackgroundColor]),
    ),
    child: Stack(
      children: [
        Positioned(top: -135, right: -125, child: _Glow(size: 360, color: Theme.of(context).colorScheme.primary.withValues(alpha: .09))),
        Positioned(bottom: -165, left: -140, child: _Glow(size: 400, color: gold.withValues(alpha: .10))),
        SafeArea(child: child),
      ],
    ),
  );
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: ink, fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -.6, height: 1.12),
              ),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 12), action!],
      ],
    ),
  );
}

IconData productIcon(Json product) => product['icon'] == 'food'
    ? Icons.restaurant_rounded
    : product['icon'] == 'tea'
    ? Icons.local_drink_rounded
    : Icons.coffee_rounded;

void showError(BuildContext context, Object error) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString()), backgroundColor: const Color(0xFFBF4C56)));
}

Future<T?> guarded<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } catch (error) {
    showError(context, error);
    return null;
  }
}

Future<bool> confirm(BuildContext context, String title, String detail) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Quay lại')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Xác nhận')),
        ],
      ),
    ) ??
    false;

// Dùng trang riêng để Flutter quản lý vòng đời ô nhập liệu.
// Giữ tương thích với các lời gọi askText cũ (ghi chú, lý do hủy).
Future<String?> askText(
  BuildContext context,
  String title, {
  String initialValue = '',
  bool allowEmpty = false,
}) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => _TextInputPage(
        title: title,
        initialValue: initialValue,
        allowEmpty: allowEmpty,
      ),
    ),
  );
}

class _TextInputPage extends StatefulWidget {
  const _TextInputPage({
    required this.title,
    required this.initialValue,
    required this.allowEmpty,
  });

  final String title;
  final String initialValue;
  final bool allowEmpty;

  @override
  State<_TextInputPage> createState() => _TextInputPageState();
}

class _TextInputPageState extends State<_TextInputPage> {
  late String value;

  @override
  void initState() {
    super.initState();
    value = widget.initialValue;
  }

  void submit() {
    final result = value.trim();
    if (!widget.allowEmpty && result.isEmpty) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    TextFormField(
                      initialValue: widget.initialValue,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 200,
                      onChanged: (text) => setState(() => value = text),
                      decoration: const InputDecoration(
                        labelText: 'Nội dung',
                        hintText: 'Nhập nội dung tại đây...',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: widget.allowEmpty || value.trim().isNotEmpty ? submit : null,
                      child: const Text('Xác nhận'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
