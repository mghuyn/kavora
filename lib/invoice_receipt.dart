import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'api.dart';
import 'ui.dart';

String _receiptMoney(dynamic value) => '${NumberFormat('#,##0', 'vi_VN').format(value ?? 0)} đ';

Future<Uint8List> _receiptPdf(Json invoice, String shopName) async {
  // Nhúng Roboto vào file để dấu tiếng Việt không bị mất khi in.
  final regular = await PdfGoogleFonts.robotoRegular();
  final bold = await PdfGoogleFonts.robotoBold();
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  final createdAt = DateTime.tryParse(invoice['createdAt']?.toString() ?? '');
  final items = (invoice['items'] as List? ?? []).map((item) => Map<String, dynamic>.from(item)).toList();

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(24),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Text(shopName, style: pw.TextStyle(font: bold, fontSize: 19)),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text('HÓA ĐƠN THANH TOÁN', style: pw.TextStyle(font: bold, fontSize: 13)),
          ),
          pw.SizedBox(height: 8),
          pw.Center(child: pw.Text('Mã hóa đơn: ${invoice['number'] ?? ''}')),
          pw.Center(child: pw.Text('${invoice['tableName'] ?? 'Mang đi'} · ${createdAt == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(createdAt.toLocal())}')),
          if ((invoice['cashierName']?.toString() ?? '').isNotEmpty) pw.Center(child: pw.Text('Thu ngân: ${invoice['cashierName']}')),
          pw.Divider(height: 22),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text('Món', style: pw.TextStyle(font: bold)),
              ),
              pw.SizedBox(
                width: 38,
                child: pw.Text(
                  'SL',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: bold),
                ),
              ),
              pw.SizedBox(
                width: 88,
                child: pw.Text(
                  'Thành tiền',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(font: bold),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 7),
          ...items.map((item) {
            final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
            final price = (item['price'] as num?)?.toInt() ?? 0;
            return pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              child: pw.Row(
                children: [
                  pw.Expanded(child: pw.Text(item['name']?.toString() ?? '')),
                  pw.SizedBox(width: 38, child: pw.Text('$quantity', textAlign: pw.TextAlign.center)),
                  pw.SizedBox(width: 88, child: pw.Text(_receiptMoney(price * quantity), textAlign: pw.TextAlign.right)),
                ],
              ),
            );
          }),
          pw.Divider(height: 22),
          _pdfAmount('Tạm tính', invoice['subtotal']),
          pw.SizedBox(height: 5),
          _pdfAmount('Giảm giá', invoice['discount']),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text('Khách thanh toán', style: pw.TextStyle(font: bold, fontSize: 12)),
              ),
              pw.Text(_receiptMoney(invoice['total']), style: pw.TextStyle(font: bold, fontSize: 14)),
            ],
          ),
          pw.SizedBox(height: 7),
          pw.Text(
            invoice['method'] == 'cash'
                ? 'Tiền mặt · Khách đưa ${_receiptMoney(invoice['received'])} · Trả lại ${_receiptMoney(invoice['change'])}'
                : 'Chuyển khoản · Đã xác nhận nhận tiền',
          ),
          pw.SizedBox(height: 24),
          pw.Center(child: pw.Text('Cảm ơn quý khách, hẹn gặp lại!')),
        ],
      ),
    ),
  );

  return pdf.save();
}

pw.Widget _pdfAmount(String label, dynamic value) => pw.Row(
  children: [
    pw.Expanded(child: pw.Text(label)),
    pw.Text(_receiptMoney(value)),
  ],
);

Future<void> showInvoiceReceipt(BuildContext context, Json invoice, {String shopName = 'KAVORA'}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF15946E), size: 42),
              const SizedBox(height: 8),
              Text(
                shopName,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 3),
              const Text(
                'HÓA ĐƠN THANH TOÁN',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                'Mã: ${invoice['number'] ?? ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                '${invoice['tableName'] ?? 'Mang đi'} · ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(invoice['createdAt']).toLocal())}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              if ((invoice['cashierName']?.toString() ?? '').isNotEmpty)
                Text(
                  'Thu ngân: ${invoice['cashierName']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              const Divider(height: 26),
              ...(invoice['items'] as List? ?? []).map((raw) {
                final item = Map<String, dynamic>.from(raw);
                final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
                final price = (item['price'] as num?)?.toInt() ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('$quantity × ${money(price)}', style: const TextStyle(color: muted, fontSize: 11)),
                          ],
                        ),
                      ),
                      Text(money(price * quantity), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                );
              }),
              const Divider(height: 24),
              _amountRow('Tạm tính', invoice['subtotal']),
              const SizedBox(height: 8),
              _amountRow('Giảm giá', invoice['discount']),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text('Khách thanh toán', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  Text(
                    money(invoice['total']),
                    style: const TextStyle(color: blue, fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                invoice['method'] == 'cash' ? 'Tiền mặt · Đưa ${money(invoice['received'])} · Trả lại ${money(invoice['change'])}' : 'Chuyển khoản · Đã xác nhận nhận tiền',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              const SizedBox(height: 18),
              const Text(
                'Cảm ơn quý khách, hẹn gặp lại!',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Đóng')),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              final bytes = await _receiptPdf(invoice, shopName);
              await Printing.sharePdf(bytes: bytes, filename: '${invoice['number'] ?? 'KAVORA'}.pdf');
            } catch (e) {
              if (dialogContext.mounted) showError(dialogContext, e);
            }
          },
          icon: const Icon(Icons.ios_share_outlined),
          label: const Text('Xuất PDF'),
        ),
        FilledButton.icon(
          onPressed: () async {
            try {
              final bytes = await _receiptPdf(invoice, shopName);
              await Printing.layoutPdf(name: '${invoice['number'] ?? 'KAVORA'}.pdf', onLayout: (_) async => bytes);
            } catch (e) {
              if (dialogContext.mounted) showError(dialogContext, e);
            }
          },
          icon: const Icon(Icons.print_outlined),
          label: const Text('In hóa đơn'),
        ),
      ],
    ),
  );
}

Widget _amountRow(String label, dynamic value) => Row(
  children: [
    Expanded(child: Text(label)),
    Text(money(value)),
  ],
);
