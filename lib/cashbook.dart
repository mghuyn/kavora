import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'detail_sheet.dart';
import 'management_legacy.dart' show Field, editForm;
import 'state.dart';
import 'ui.dart';
import 'design_widgets.dart';

class CashbookPage extends StatefulWidget {
  final AppState state;
  const CashbookPage({super.key, required this.state});

  @override
  State<CashbookPage> createState() => _CashbookPageState();
}

class _CashbookPageState extends State<CashbookPage> {
  late final from = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
  late final to = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
  Json? result;
  String? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final data = await widget.state.api.request('/api/cashbook?from=${from.text}&to=${to.text}');
      if (mounted) {
        setState(() {
          result = Map<String, dynamic>.from(data);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> add() async {
    final data = await editForm(context, 'Thêm phiếu thu / chi', [
      const Field('kind', 'Loại giao dịch', options: {'income': 'Phiếu thu', 'expense': 'Phiếu chi'}),
      const Field('category', 'Danh mục (ví dụ: điện, nước, thu khác)'),
      const Field('amount', 'Số tiền VNĐ', type: 'int'),
      const Field('method', 'Phương thức', options: {'cash': 'Tiền mặt', 'bank_transfer': 'Chuyển khoản'}),
      const Field('note', 'Nội dung'),
    ]);
    if (data == null || !mounted) return;
    final saved = await guarded(context, () => widget.state.mutate('cash.record', data));
    if (saved != null && mounted) await load();
  }

  Future<void> showEntry(Json entry) async {
    final income = entry['kind'] == 'income';
    final date = DateTime.tryParse(entry['createdAt']?.toString() ?? '');
    await showAppDetail(
      context,
      title: income ? 'Chi tiết phiếu thu' : 'Chi tiết phiếu chi',
      subtitle: entry['category']?.toString(),
      child: Column(
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: income ? Colors.green.shade50 : Colors.red.shade50,
            child: Icon(income ? Icons.south_west_rounded : Icons.north_east_rounded, color: income ? Colors.green : Colors.red, size: 30),
          ),
          DetailSection(
            title: 'Thông tin chứng từ',
            children: [
              DetailRow('Loại phiếu', income ? 'Phiếu thu' : 'Phiếu chi'),
              DetailRow('Danh mục', entry['category']?.toString() ?? ''),
              DetailRow('Số tiền', '${income ? '+' : '-'}${money(entry['amount'])}', valueColor: income ? Colors.green.shade700 : Colors.red.shade700),
              DetailRow('Phương thức', entry['method'] == 'cash' ? 'Tiền mặt' : 'Chuyển khoản'),
              DetailRow('Thời gian', date == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal())),
              DetailRow('Nội dung', entry['note']?.toString() ?? ''),
              DetailRow('Mã giao dịch', shortCode(entry['id'])),
            ],
          ),
        ],
      ),
    );
  }

  Widget metric(String title, dynamic amount, Color color) => SizedBox(
    width: 210,
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: muted)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money(amount),
              style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final entries = (result?['entries'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(
          'Sổ quỹ',

          action: widget.state.can('cashbook_write')
              ? FilledButton.icon(onPressed: widget.state.busy ? null : add, icon: const Icon(Icons.add), label: const Text('Tạo phiếu'))
              : null,
        ),
        CollapsibleFilters(
          key: const ValueKey('cashbook-filters'),
          title: 'Khoảng thời gian',
          summary: '${entries.length} phiếu',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 166,
                    child: TextField(
                      controller: from,
                      decoration: const InputDecoration(labelText: 'Từ YYYY-MM-DD'),
                    ),
                  ),
                  SizedBox(
                    width: 166,
                    child: TextField(
                      controller: to,
                      decoration: const InputDecoration(labelText: 'Đến YYYY-MM-DD'),
                    ),
                  ),
                  OutlinedButton.icon(onPressed: loading ? null : load, icon: const Icon(Icons.search), label: const Text('Xem')),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            metric('Tổng thu', result?['income'] ?? 0, Colors.green.shade700),
            metric('Tổng chi', result?['expense'] ?? 0, Colors.red.shade600),
            metric('Chênh lệch kỳ này', result?['balance'] ?? 0, blue),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('Chưa có giao dịch trong khoảng ngày này.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final e = entries[index];
                    final income = e['kind'] == 'income';
                    final date = DateTime.tryParse(e['createdAt']?.toString() ?? '');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(
                        padding: const EdgeInsets.all(8),
                        child: ListTile(
                          onTap: () => showEntry(e),
                          leading: CircleAvatar(
                            backgroundColor: income ? Colors.green.shade50 : Colors.red.shade50,
                            child: Icon(income ? Icons.south_west : Icons.north_east, color: income ? Colors.green : Colors.red),
                          ),
                          title: Text('${e['category']} · ${e['note']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${date == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal())}'
                            ' · ${e['method'] == 'cash' ? 'Tiền mặt' : 'Chuyển khoản'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${income ? '+' : '-'}${money(e['amount'])}',
                                style: TextStyle(fontWeight: FontWeight.w800, color: income ? Colors.green.shade700 : Colors.red.shade700),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
