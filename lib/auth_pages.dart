import 'package:flutter/material.dart';

import 'state.dart';
import 'ui.dart';

const _isKavoraDemo = bool.fromEnvironment('KAVORA_DEMO', defaultValue: false);

class AccessGate extends StatelessWidget {
  const AccessGate({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    if (!state.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (state.adminLogin) return AdminLoginPage(state: state);
    if (state.hasShop) return StaffLoginPage(state: state);
    return ShopAccessPage(state: state);
  }
}

class ShopAccessPage extends StatefulWidget {
  const ShopAccessPage({super.key, required this.state});

  final AppState state;

  @override
  State<ShopAccessPage> createState() => _ShopAccessPageState();
}

class _ShopAccessPageState extends State<ShopAccessPage> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  final shopName = TextEditingController();
  final shopPassword = TextEditingController();
  final shopConfirmation = TextEditingController();
  final ownerName = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool registering = false;
  bool hidden = true;
  bool busy = false;
  String type = 'cafe';
  String? error;

  @override
  void dispose() {
    for (final controller in [code, shopName, shopPassword, shopConfirmation, ownerName, username, password, confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (registering) {
        await widget.state.registerNewShop({
          'shopCode': code.text.trim(),
          'shopName': shopName.text.trim(),
          'shopType': type,
          'shopPassword': shopPassword.text,
          'ownerName': ownerName.text.trim(),
          'username': username.text.trim(),
          'password': password.text,
        });
      } else {
        await widget.state.selectShop(code.text.trim(), shopPassword.text);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? requiredText(String? value, String message) {
    return value == null || value.trim().isEmpty ? message : null;
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 400;
    return Scaffold(
      body: AuthBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Panel(
                padding: EdgeInsets.all(compact ? 18 : 26),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Logo(),
                      const SizedBox(height: 26),
                      Text(
                        registering ? 'Đăng ký gian hàng' : 'Vào gian hàng',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        registering ? 'Tạo gian hàng và tài khoản chủ quản lý.' : 'Chào bạn. Cùng bắt đầu một ngày phục vụ thật tốt.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: muted),
                      ),
                      const SizedBox(height: 24),
                      if (_isKavoraDemo && !registering) ...[
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F7F2),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0xFFDCEBE0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.science_outlined, color: blue),
                                  SizedBox(width: 8),
                                  Text('Tài khoản dùng thử', style: TextStyle(fontWeight: FontWeight.w800)),
                                ],
                              ),
                              const SizedBox(height: 7),
                              const Text('KAVORA-DEMO  ·  Mật khẩu: Kavora@123', style: TextStyle(color: muted, fontSize: 12)),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () {
                                    code.text = 'KAVORA-DEMO';
                                    shopPassword.text = 'Kavora@123';
                                  },
                                  icon: const Icon(Icons.edit_rounded, size: 17),
                                  label: const Text('Điền thông tin demo'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: code,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 30,
                        decoration: const InputDecoration(labelText: 'Mã gian hàng', hintText: 'VD: CAFE-HUYEN', prefixIcon: Icon(Icons.storefront_outlined)),
                        validator: (value) {
                          final input = value?.trim().toUpperCase() ?? '';
                          if (!RegExp(r'^[A-Z0-9][A-Z0-9-]{2,29}$').hasMatch(input)) {
                            return 'Dùng 3–30 chữ, số hoặc dấu gạch ngang';
                          }
                          return null;
                        },
                      ),
                      if (registering) ...[
                        TextFormField(
                          controller: shopName,
                          maxLength: 120,
                          decoration: const InputDecoration(labelText: 'Tên gian hàng', prefixIcon: Icon(Icons.badge_outlined)),
                          validator: (value) => requiredText(value, 'Nhập tên gian hàng'),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: type,
                          decoration: const InputDecoration(labelText: 'Loại gian hàng', prefixIcon: Icon(Icons.category_outlined)),
                          items: const [
                            DropdownMenuItem(value: 'cafe', child: Text('Quán cà phê')),
                            DropdownMenuItem(value: 'restaurant', child: Text('Nhà hàng')),
                            DropdownMenuItem(value: 'other', child: Text('Loại hình khác')),
                          ],
                          onChanged: (value) => type = value ?? type,
                        ),
                        const SizedBox(height: 10),
                      ],
                      _PasswordField(
                        controller: shopPassword,
                        hidden: hidden,
                        label: 'Mật khẩu gian hàng',
                        onVisibility: () => setState(() => hidden = !hidden),
                        validator: (value) => value == null || value.length < 10 ? 'Mật khẩu cần ít nhất 10 ký tự' : null,
                      ),
                      if (registering) ...[
                        const SizedBox(height: 10),
                        _PasswordField(
                          controller: shopConfirmation,
                          hidden: hidden,
                          label: 'Nhập lại mật khẩu gian hàng',
                          validator: (value) => value != shopPassword.text ? 'Hai mật khẩu gian hàng chưa khớp' : null,
                        ),
                        const Divider(height: 34),
                        const Text(
                          'TÀI KHOẢN CHỦ GIAN HÀNG',
                          style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .8),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: ownerName,
                          decoration: const InputDecoration(labelText: 'Họ tên chủ gian hàng', prefixIcon: Icon(Icons.person_outline)),
                          validator: (value) => requiredText(value, 'Nhập họ tên chủ gian hàng'),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: username,
                          decoration: const InputDecoration(labelText: 'Tên đăng nhập quản lý', prefixIcon: Icon(Icons.account_circle_outlined)),
                          validator: (value) => requiredText(value, 'Nhập tên đăng nhập'),
                        ),
                        const SizedBox(height: 10),
                        _PasswordField(
                          controller: password,
                          hidden: hidden,
                          label: 'Mật khẩu tài khoản',
                          validator: (value) => value == null || value.length < 10 ? 'Mật khẩu cần ít nhất 10 ký tự' : null,
                        ),
                        const SizedBox(height: 10),
                        _PasswordField(
                          controller: confirmation,
                          hidden: hidden,
                          label: 'Nhập lại mật khẩu tài khoản',
                          validator: (value) => value != password.text ? 'Hai mật khẩu tài khoản chưa khớp' : null,
                        ),
                      ],
                      if (error != null) _ErrorText(error!),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: busy ? null : submit,
                        child: Text(
                          busy
                              ? 'Đang xử lý…'
                              : registering
                              ? 'Tạo gian hàng'
                              : 'Tiếp tục',
                        ),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                registering = !registering;
                                error = null;
                              }),
                        child: Text(registering ? 'Đã có gian hàng? Đăng nhập' : 'Đăng ký gian hàng mới'),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : widget.state.showAdminLogin,
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                        label: const Text('Quản trị hệ thống'),
                      ),
                      _ConnectionButton(state: widget.state),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StaffLoginPage extends StatefulWidget {
  const StaffLoginPage({super.key, required this.state});

  final AppState state;

  @override
  State<StaffLoginPage> createState() => _StaffLoginPageState();
}

class _StaffLoginPageState extends State<StaffLoginPage> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool hidden = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Nhập tên đăng nhập và mật khẩu.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.state.login(username.text.trim(), password.text);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.state.selectedShop ?? {};
    return Scaffold(
      body: AuthBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Panel(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Logo(),
                    const SizedBox(height: 26),
                    Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFE7F1EA), Color(0xFFF8F3E9)]),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.storefront_rounded, color: blue),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(shop['name']?.toString() ?? 'Gian hàng', style: const TextStyle(fontWeight: FontWeight.w800)),
                                Text('Mã: ${shop['code'] ?? ''}', style: const TextStyle(color: muted, fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text('Bắt đầu ca làm', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    const Text('Một tài khoản cho mỗi nhân viên, đúng quyền của bạn.', style: TextStyle(color: muted, fontSize: 13)),
                    if (_isKavoraDemo) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(color: const Color(0xFFF1F7F2), borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Mở nhanh vai trò demo', style: TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 7,
                              runSpacing: 4,
                              children: [('Quản lý', 'manager'), ('Thu ngân', 'cashier'), ('Phục vụ', 'waiter'), ('Bếp', 'kitchen'), ('Kho', 'stock')]
                                  .map(
                                    (entry) => ActionChip(
                                      label: Text(entry.$1),
                                      onPressed: busy
                                          ? null
                                          : () {
                                              username.text = entry.$2;
                                              password.text = 'Kavora@123';
                                              submit();
                                            },
                                    ),
                                  )
                                  .toList(),
                            ),
                            const Text('Mật khẩu chung: Kavora@123', style: TextStyle(color: muted, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: username,
                      decoration: const InputDecoration(labelText: 'Tên đăng nhập', prefixIcon: Icon(Icons.person_outline)),
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    _PasswordField(
                      controller: password,
                      hidden: hidden,
                      label: 'Mật khẩu',
                      onVisibility: () => setState(() => hidden = !hidden),
                      onSubmitted: (_) {
                        if (!busy) submit();
                      },
                    ),
                    if (error != null) _ErrorText(error!),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Đang đăng nhập…' : 'Đăng nhập')),
                    TextButton.icon(onPressed: busy ? null : widget.state.forgetShop, icon: const Icon(Icons.swap_horiz_rounded), label: const Text('Đăng nhập gian hàng khác')),
                    TextButton.icon(
                      onPressed: busy ? null : widget.state.showAdminLogin,
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('Quản trị hệ thống'),
                    ),
                    _ConnectionButton(state: widget.state),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key, required this.state});

  final AppState state;

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool hidden = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.state.loginAdmin(username.text.trim(), password.text);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AuthBackdrop(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Panel(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.admin_panel_settings_rounded, color: blue, size: 52),
                  const SizedBox(height: 18),
                  const Text(
                    'Quản trị hệ thống',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: username,
                    decoration: const InputDecoration(labelText: 'Tài khoản quản trị', prefixIcon: Icon(Icons.person_outline)),
                  ),
                  const SizedBox(height: 12),
                  _PasswordField(
                    controller: password,
                    hidden: hidden,
                    label: 'Mật khẩu',
                    onVisibility: () => setState(() => hidden = !hidden),
                    onSubmitted: (_) {
                      if (!busy) submit();
                    },
                  ),
                  if (error != null) _ErrorText(error!),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Đang đăng nhập…' : 'Đăng nhập')),
                  TextButton(onPressed: busy ? null : widget.state.closeAdminLogin, child: const Text('Quay lại đăng nhập gian hàng')),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 66,
        height: 66,
        decoration: BoxDecoration(color: blue, borderRadius: BorderRadius.circular(22)),
        child: const Center(
          child: Text(
            'K',
            style: TextStyle(color: Colors.white, fontSize: 43, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic, height: 1),
          ),
        ),
      ),
      const SizedBox(height: 11),
      const Text('KAVORA', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: 3)),
      const Text('Mọi thao tác trong 1 nhịp', style: TextStyle(color: muted, fontSize: 12)),
    ],
  );
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({required this.controller, required this.hidden, required this.label, this.onVisibility, this.validator, this.onSubmitted});

  final TextEditingController controller;
  final bool hidden;
  final String label;
  final VoidCallback? onVisibility;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    obscureText: hidden,
    validator: validator,
    onFieldSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline),
      suffixIcon: onVisibility == null ? null : IconButton(onPressed: onVisibility, icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(message, style: const TextStyle(color: Colors.red)),
  );
}

class _ConnectionButton extends StatelessWidget {
  const _ConnectionButton({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () async {
      final value = await askText(context, 'Máy chủ cùng Wi-Fi (http://192.168.x.x:3000) hoặc HTTPS');
      if (value == null) return;
      final uri = Uri.tryParse(value);
      if (uri == null || !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
        if (context.mounted) showError(context, 'Địa chỉ API không hợp lệ.');
        return;
      }
      try {
        await state.setApiBase(value);
      } catch (error) {
        if (context.mounted) showError(context, error);
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã kết nối: ${state.api.base}')));
      }
    },
    icon: const Icon(Icons.wifi_rounded, size: 16),
    label: const Text('Kết nối Wi-Fi', style: TextStyle(fontSize: 12)),
  );
}
