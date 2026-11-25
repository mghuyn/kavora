import 'package:flutter/material.dart';

import 'state.dart';
import 'ui.dart';

const shopTypes = {'cafe': 'Quán cà phê', 'restaurant': 'Nhà hàng', 'other': 'Loại hình khác'};

class ShopSetupPage extends StatefulWidget {
  final AppState state;
  const ShopSetupPage({super.key, required this.state});

  @override
  State<ShopSetupPage> createState() => _ShopSetupPageState();
}

class _ShopSetupPageState extends State<ShopSetupPage> {
  final form = GlobalKey<FormState>();
  final shopName = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  String type = 'cafe';
  bool busy = false, hidden = true;
  String? error;

  @override
  void dispose() {
    shopName.dispose();
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.state.createShop(shopName.text.trim(), type, password.text);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thiết lập gian hàng'),
      backgroundColor: blue,
      foregroundColor: Colors.white,
      actions: [
        TextButton(
          onPressed: busy ? null : () => guarded(context, widget.state.logout),
          child: const Text('Đăng xuất', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
    body: widget.state.user['role'] != 'manager'
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Tài khoản chủ gian hàng cần đăng ký và hoàn tất thiết lập trước khi các vai trò khác bắt đầu làm việc.', textAlign: TextAlign.center),
            ),
          )
        : Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Panel(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.storefront_rounded, color: blue, size: 56),
                        const SizedBox(height: 18),
                        const Text(
                          'Tạo gian hàng của bạn',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Xin chào ${widget.state.user['name'] ?? ''}. Hoàn tất bước này để mở trang quản lý.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 28),
                        TextFormField(
                          controller: shopName,
                          maxLength: 120,
                          decoration: const InputDecoration(labelText: 'Tên gian hàng', prefixIcon: Icon(Icons.store_outlined)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'Nhập tên gian hàng' : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: type,
                          decoration: const InputDecoration(labelText: 'Loại gian hàng', prefixIcon: Icon(Icons.category_outlined)),
                          items: shopTypes.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
                          onChanged: busy ? null : (value) => setState(() => type = value ?? type),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: password,
                          maxLength: 128,
                          obscureText: hidden,
                          decoration: InputDecoration(
                            labelText: 'Mật khẩu gian hàng (ít nhất 10 ký tự)',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => hidden = !hidden),
                              icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            ),
                          ),
                          validator: (v) => v == null || v.length < 10 ? 'Mật khẩu cần ít nhất 10 ký tự' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: confirmation,
                          obscureText: hidden,
                          decoration: const InputDecoration(labelText: 'Nhập lại mật khẩu gian hàng', prefixIcon: Icon(Icons.verified_user_outlined)),
                          validator: (v) => v != password.text ? 'Hai mật khẩu chưa khớp' : null,
                          onFieldSubmitted: (_) => submit(),
                        ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(error!, style: const TextStyle(color: Colors.red)),
                          ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: busy ? null : submit,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: Text(busy ? 'Đang tạo…' : 'Tạo gian hàng và bắt đầu'),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Mật khẩu gian hàng dùng khi thay đổi thông tin gian hàng. Nhân viên đăng nhập bằng tài khoản riêng.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}

class ShopSettingsPage extends StatefulWidget {
  final AppState state;
  const ShopSettingsPage({super.key, required this.state});

  @override
  State<ShopSettingsPage> createState() => _ShopSettingsPageState();
}

class _ShopSettingsPageState extends State<ShopSettingsPage> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.state.data?['shop']?['name'] ?? '');
  final currentPassword = TextEditingController();
  final newPassword = TextEditingController();
  late String type = widget.state.data?['shop']?['type'] ?? 'cafe';
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    currentPassword.dispose();
    newPassword.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await widget.state.updateShop(name.text.trim(), type, currentPassword.text, newPassword.text.isEmpty ? null : newPassword.text);
      currentPassword.clear();
      newPassword.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã cập nhật gian hàng.')));
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.state.data?['shop'];
    final owner = shop?['ownerId'] == widget.state.user['id'];
    final editor = owner;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const PageTitle('Gian hàng'),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Panel(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.storefront_rounded, size: 52, color: blue),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: name,
                      enabled: editor && !busy,
                      maxLength: 120,
                      decoration: const InputDecoration(labelText: 'Tên gian hàng'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Nhập tên gian hàng' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Loại gian hàng'),
                      items: shopTypes.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
                      onChanged: !editor || busy ? null : (value) => setState(() => type = value ?? type),
                    ),
                    if (editor) ...[
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: currentPassword,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Mật khẩu gian hàng hiện tại'),
                        validator: (v) => v == null || v.isEmpty ? 'Nhập mật khẩu hiện tại' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: newPassword,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Mật khẩu mới (để trống nếu không đổi)'),
                        validator: (v) => v != null && v.isNotEmpty && v.length < 10 ? 'Mật khẩu mới cần ít nhất 10 ký tự' : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Đang lưu…' : 'Lưu thay đổi')),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
