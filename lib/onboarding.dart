import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'shop_brand.dart';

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
                          'Mật khẩu gian hàng dùng để kết nối gian hàng. Nhân viên đăng nhập bằng tài khoản riêng.',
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
  late final description = TextEditingController(text: widget.state.data?['shop']?['description'] ?? '');
  final picker = ImagePicker();
  late String type = widget.state.data?['shop']?['type'] ?? 'cafe';
  late String color = validBrandHex(widget.state.data?['shop']?['brandColor']);
  late String logo = widget.state.data?['shop']?['logoUrl']?.toString() ?? '';
  late String banner = widget.state.data?['shop']?['bannerUrl']?.toString() ?? '';
  bool busy = false, uploading = false;
  bool get editor => widget.state.data?['shop']?['ownerId'] == widget.state.user['id'];
  bool get locked => !editor || busy || uploading;

  @override
  void dispose() {
    name.dispose(); description.dispose();
    super.dispose();
  }

  Future<void> pick(bool isLogo) async {
    if (locked) return;
    setState(() => uploading = true);
    try {
      final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: isLogo ? 800 : 1600);
      if (file == null || !mounted) return;
      final n = file.name.toLowerCase();
      final mime = file.mimeType ?? (n.endsWith('.png') ? 'image/png' : n.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final path = await widget.state.api.uploadImage(await file.readAsBytes(), file.name, mime, scope: 'shop');
      if (mounted) setState(() { if (isLogo) { logo = path; } else { banner = path; } });
    } catch (e) { if (mounted) showError(context, e); }
    finally { if (mounted) setState(() => uploading = false); }
  }

  Future<void> save() async {
    if (locked || !form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = true);
    try {
      await widget.state.updateShop(name.text.trim(), type, {
        'logoUrl': logo, 'bannerUrl': banner, 'description': description.text.trim(), 'brandColor': color,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã cập nhật hồ sơ gian hàng.')));
    } catch (e) { if (mounted) showError(context, e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    final preview = brandPrimary(color);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        const PageTitle('Hồ sơ gian hàng'),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Panel(
          padding: const EdgeInsets.all(16),
          child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ShopBanner(state: widget.state, path: banner, name: name.text, color: preview),
            const SizedBox(height: 10),
            if (editor) Wrap(spacing: 6, runSpacing: 4, children: [
              OutlinedButton.icon(onPressed: locked ? null : () => pick(false), icon: const Icon(Icons.photo_library_outlined), label: const Text('Đổi ảnh bìa')),
              if (banner.isNotEmpty) TextButton(onPressed: locked ? null : () => setState(() => banner = ''), child: const Text('Bỏ ảnh bìa')),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              ShopLogo(state: widget.state, path: logo, name: name.text, size: 66, color: preview),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Logo gian hàng', style: TextStyle(fontWeight: FontWeight.w700)),
                if (editor) Wrap(spacing: 4, children: [
                  TextButton(onPressed: locked ? null : () => pick(true), child: const Text('Chọn ảnh')),
                  if (logo.isNotEmpty) TextButton(onPressed: locked ? null : () => setState(() => logo = ''), child: const Text('Bỏ logo')),
                ]),
              ])),
            ]),
            if (uploading) const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 18),
            TextFormField(controller: name, enabled: !locked, onChanged: (_) => setState(() {}), maxLength: 120, decoration: const InputDecoration(labelText: 'Tên gian hàng'), validator: (v) => v == null || v.trim().isEmpty ? 'Nhập tên gian hàng' : null),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(initialValue: type, isExpanded: true, decoration: const InputDecoration(labelText: 'Loại gian hàng'), items: shopTypes.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(), onChanged: locked ? null : (v) => setState(() => type = v ?? type)),
            const SizedBox(height: 14),
            TextFormField(controller: description, enabled: !locked, maxLength: 500, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Mô tả (tùy chọn)')),
            const SizedBox(height: 10),
            const Text('Màu chủ đạo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: shopPalettes.entries.map((entry) {
                final selected = color == entry.key;
                return Tooltip(
                  message: entry.value,
                  child: Semantics(
                    label: entry.value,
                    selected: selected,
                    button: true,
                    child: InkWell(
                      onTap: locked ? null : () => setState(() => color = entry.key),
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: brandPrimary(entry.key),
                          shape: BoxShape.circle,
                          border: Border.all(color: selected ? Colors.black87 : Colors.transparent, width: 2),
                        ),
                        child: selected ? const Icon(Icons.check, color: Colors.white) : null,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: brandBackground(color), borderRadius: BorderRadius.circular(14)), child: Row(children: [
              Expanded(child: Text('Xem trước màu nền', style: TextStyle(color: preview, fontWeight: FontWeight.w700))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: preview, borderRadius: BorderRadius.circular(10)), child: const Text('Nút bấm', style: TextStyle(color: Colors.white))),
            ])),
            if (editor) ...[
              const Divider(height: 32),
              FilledButton.icon(onPressed: locked ? null : save, icon: const Icon(Icons.check), label: Text(busy ? 'Đang lưu…' : 'Lưu thay đổi')),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: locked ? null : () async {
                  FocusManager.instance.primaryFocus?.unfocus();
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ShopPasswordPage(state: widget.state)));
                },
                icon: const Icon(Icons.lock_outline),
                label: const Text('Đổi mật khẩu gian hàng'),
              ),
            ],
          ])),
        ))),
      ],
    );
  }
}

class ShopPasswordPage extends StatefulWidget {
  final AppState state;
  const ShopPasswordPage({super.key, required this.state});

  @override
  State<ShopPasswordPage> createState() => _ShopPasswordPageState();
}

class _ShopPasswordPageState extends State<ShopPasswordPage> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final confirmation = TextEditingController();
  bool busy = false;
  bool hiddenCurrent = true, hiddenNext = true, hiddenConfirmation = true;
  String? error;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { busy = true; error = null; });
    try {
      await widget.state.changeShopPassword(current.text, next.text);
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã đổi mật khẩu gian hàng.')));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { busy = false; error = e.toString(); });
    }
  }

  Widget passwordField(TextEditingController controller, String label, bool hidden, VoidCallback toggle, String? Function(String?) validator) => TextFormField(
    controller: controller,
    enabled: !busy,
    obscureText: hidden,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: label, suffixIcon: IconButton(onPressed: busy ? null : toggle, icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
    validator: validator,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu gian hàng'), automaticallyImplyLeading: !busy),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: Panel(
            padding: const EdgeInsets.all(16),
            child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              passwordField(current, 'Mật khẩu hiện tại', hiddenCurrent, () => setState(() => hiddenCurrent = !hiddenCurrent), (v) => v == null || v.isEmpty ? 'Nhập mật khẩu hiện tại' : null),
              const SizedBox(height: 14),
              passwordField(next, 'Mật khẩu mới', hiddenNext, () => setState(() => hiddenNext = !hiddenNext), (v) => v == null || v.length < 10 || v.length > 128 ? 'Mật khẩu mới cần 10–128 ký tự' : v == current.text ? 'Mật khẩu mới phải khác mật khẩu hiện tại' : null),
              const SizedBox(height: 14),
              passwordField(confirmation, 'Xác nhận mật khẩu mới', hiddenConfirmation, () => setState(() => hiddenConfirmation = !hiddenConfirmation), (v) => v != next.text ? 'Mật khẩu xác nhận không khớp' : null),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
              const SizedBox(height: 20),
              FilledButton.icon(onPressed: busy ? null : save, icon: const Icon(Icons.lock_reset), label: Text(busy ? 'Đang lưu…' : 'Xác nhận đổi mật khẩu')),
            ])),
          ))),
        ]),
      ),
    ),
  );
}
