import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

class PaymentSourcesPage extends StatefulWidget {
  const PaymentSourcesPage({super.key, required this.state});

  final AppState state;

  @override
  State<PaymentSourcesPage> createState() => _PaymentSourcesPageState();
}

class _PaymentSourcesPageState extends State<PaymentSourcesPage> {
  final form = GlobalKey<FormState>();
  final bank = TextEditingController(), account = TextEditingController();
  final holder = TextEditingController(), secret = TextEditingController();
  final password = TextEditingController();
  Json? source;
  String authType = 'hmac', error = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final controller in [bank, account, holder, secret, password]) controller.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = Map<String, dynamic>.from(await widget.state.api.request('/api/payment-source') as Map);
      if (!mounted) return;
      bank.text = result['bankCode']?.toString() ?? '';
      account.text = result['accountNumber']?.toString() ?? '';
      holder.text = result['accountName']?.toString() ?? '';
      setState(() {
        source = result;
        authType = result['authType']?.toString() ?? 'hmac';
        error = '';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = Map<String, dynamic>.from(
        await widget.state.api.request(
          '/api/payment-source',
          body: {
            'bankCode': bank.text.trim(),
            'accountNumber': account.text.trim(),
            'accountName': holder.text.trim(),
            'authType': authType,
            if (secret.text.isNotEmpty) 'credential': secret.text.trim(),
            'password': password.text,
          },
        ) as Map,
      );
      if (!mounted) return;
      secret.clear();
      password.clear();
      setState(() => source = result);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu nguồn nhận tiền của gian hàng.')));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> copyWebhook(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép webhook.')));
  }

  @override
  Widget build(BuildContext context) {
    final configured = source?['configured'] == true;
    final live = source?['mode'] == 'sepay_live';
    final webhook = source?['webhookUrl']?.toString() ?? '';
    final name = source?['accountName']?.toString() ?? 'Chưa có tài khoản';
    final number = source?['accountNumber']?.toString() ?? '';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PageTitle('Nguồn nhận tiền'),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF18594E), Color(0xFF2F8F70)]),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.account_balance_rounded, color: Colors.white, size: 31),
                      const SizedBox(height: 18),
                      Text(
                        name,
                        style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800),
                      ),
                      if (number.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${source?['bankCode'] ?? ''} · $number', style: const TextStyle(color: Color(0xFFE0F1E8))),
                        ),
                      const SizedBox(height: 15),
                      Tag(live && configured ? 'SePay đang hoạt động' : 'Chưa hoàn tất SePay', color: live && configured ? const Color(0xFF103D32) : const Color(0xFFC87932)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tài khoản ngân hàng', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 18),
                      Form(
                        key: form,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: bank,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(labelText: 'Mã ngân hàng', hintText: 'VCB, MB, ACB…'),
                              validator: (value) => RegExp(r'^[A-Za-z0-9]{2,20}$').hasMatch(value?.trim() ?? '') ? null : 'Nhập mã ngân hàng hợp lệ',
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: account,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Số tài khoản nhận tiền'),
                              validator: (value) => RegExp(r'^\d{6,19}$').hasMatch(value?.trim() ?? '') ? null : 'Số tài khoản cần 6–19 chữ số',
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: holder,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(labelText: 'Tên chủ tài khoản'),
                              validator: (value) => (value?.trim().length ?? 0) >= 3 ? null : 'Nhập tên chủ tài khoản',
                            ),
                            const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Divider()),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Xác thực SePay', style: Theme.of(context).textTheme.titleMedium),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: authType,
                              decoration: const InputDecoration(labelText: 'Cách xác thực webhook'),
                              items: const [
                                DropdownMenuItem(value: 'hmac', child: Text('HMAC-SHA256')),
                                DropdownMenuItem(value: 'api_key', child: Text('API Key')),
                              ],
                              onChanged: (value) => setState(() => authType = value ?? 'hmac'),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: secret,
                              obscureText: true,
                              autocorrect: false,
                              decoration: InputDecoration(labelText: configured ? 'Khóa webhook mới (để trống nếu giữ nguyên)' : 'Khóa webhook SePay'),
                              validator: (value) => value != null && value.isNotEmpty && value.length < 32 ? 'Khóa cần ít nhất 32 ký tự' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: password,
                              obscureText: true,
                              autocorrect: false,
                              decoration: const InputDecoration(labelText: 'Mật khẩu để xác nhận'),
                              validator: (value) => value?.isNotEmpty == true ? null : 'Nhập mật khẩu',
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: busy ? null : save,
                                icon: const Icon(Icons.save_outlined),
                                label: Text(busy ? 'Đang lưu…' : 'Lưu nguồn nhận tiền'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (webhook.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Webhook riêng của gian hàng', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 9),
                        SelectableText(webhook),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(onPressed: () => copyWebhook(webhook), icon: const Icon(Icons.copy_outlined), label: const Text('Sao chép webhook')),
                      ],
                    ),
                  ),
                ],
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(error, style: const TextStyle(color: Color(0xFFAA3023))),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
