import 'package:flutter/material.dart';

import 'state.dart';
import 'ui.dart';

// Màn hình đăng nhập gọn để dùng được cả máy tính lẫn tablet ở quầy.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.state});
  final AppState state;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>();
  final username = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final confirmation = TextEditingController();

  bool registering = false;
  bool hidden = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    name.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;

    if (registering && password.text != confirmation.text) {
      setState(() => error = 'Hai mật khẩu chưa khớp.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });

    try {
      if (registering) {
        await widget.state.register(name.text.trim(), username.text.trim(), password.text);
      } else {
        await widget.state.login(username.text.trim(), password.text);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> configureServer() async {
    final value = await askText(context, 'Địa chỉ máy tính đang chạy API\nVí dụ: http://192.168.1.5:3000');
    if (value == null || !mounted) return;

    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https'].contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      showError(context, 'Địa chỉ chưa đúng. Ví dụ: http://192.168.1.5:3000');
      return;
    }

    widget.state.api.base = value.replaceAll(RegExp(r'/+$'), '');
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu địa chỉ máy chủ trên thiết bị này.')));
  }

  InputDecoration fieldDecoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: blue),
    filled: true,
    fillColor: const Color(0xFFF6F8FC),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F7FF),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF12B886), Color(0xFF0878F9)]),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(color: blue.withValues(alpha: .2), blurRadius: 24, offset: const Offset(0, 10))],
                    ),
                    child: const Icon(Icons.local_cafe_rounded, color: Colors.white, size: 34),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'KAVORA',
                    style: TextStyle(color: ink, fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -.8),
                  ),
                  const SizedBox(height: 4),

                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFFE6ECF4)),
                      boxShadow: const [BoxShadow(color: Color(0x101C3150), blurRadius: 28, offset: Offset(0, 12))],
                    ),
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            registering ? 'Tạo tài khoản chủ quán' : 'Đăng nhập',
                            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: ink),
                          ),
                          const SizedBox(height: 6),

                          const SizedBox(height: 22),
                          if (registering) ...[
                            TextFormField(
                              controller: name,
                              maxLength: 120,
                              decoration: fieldDecoration('Họ và tên', Icons.badge_outlined),
                              validator: (value) => value == null || value.trim().isEmpty ? 'Nhập họ và tên' : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: username,
                            textInputAction: TextInputAction.next,
                            decoration: fieldDecoration('Tên đăng nhập', Icons.person_outline),
                            validator: (value) => value == null || value.trim().isEmpty ? 'Nhập tên đăng nhập' : null,
                          ),
                          const SizedBox(height: 13),
                          TextFormField(
                            controller: password,
                            obscureText: hidden,
                            textInputAction: registering ? TextInputAction.next : TextInputAction.done,
                            onFieldSubmitted: (_) {
                              if (!registering && !busy) submit();
                            },
                            decoration: fieldDecoration('Mật khẩu', Icons.lock_outline).copyWith(
                              suffixIcon: IconButton(
                                onPressed: () => setState(() => hidden = !hidden),
                                icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Nhập mật khẩu';
                              }
                              if (registering && value.length < 6) {
                                return 'Mật khẩu cần ít nhất 6 ký tự';
                              }
                              return null;
                            },
                          ),
                          if (registering) ...[
                            const SizedBox(height: 13),
                            TextFormField(
                              controller: confirmation,
                              obscureText: hidden,
                              decoration: fieldDecoration('Nhập lại mật khẩu', Icons.verified_user_outlined),
                              validator: (value) => value == null || value.isEmpty ? 'Nhập lại mật khẩu' : null,
                            ),
                          ],
                          if (error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: const Color(0xFFFFF0F0), borderRadius: BorderRadius.circular(10)),
                              child: Text(error!, style: const TextStyle(color: Colors.red)),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 50,
                            child: FilledButton(
                              onPressed: busy ? null : submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0878F9),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                              ),
                              child: Text(
                                busy
                                    ? 'Đang xử lý…'
                                    : registering
                                    ? 'Đăng ký và tiếp tục'
                                    : 'Đăng nhập vào quán',
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: TextButton(
                              onPressed: busy
                                  ? null
                                  : () => setState(() {
                                      registering = !registering;
                                      error = null;
                                    }),
                              child: Text(registering ? 'Đã có tài khoản? Đăng nhập' : 'Chưa có tài khoản chủ? Đăng ký'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextButton(
                    onPressed: configureServer,
                    child: const Text('Chỉ cài địa chỉ này khi chạy trên điện thoại thật', textAlign: TextAlign.center, style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
