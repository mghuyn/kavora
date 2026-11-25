import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart';

// Chỉ giữ bản nháp order. Thanh toán và xác nhận tồn kho vẫn phải qua server.
class OfflineDrafts {
  OfflineDrafts(this.shopId, this.userId);
  final String shopId, userId;
  String get storageKey => 'kavora_order_drafts_${shopId}_$userId';

  Future<List<Json>> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null) {
      return [];
    }
    return (jsonDecode(raw) as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  Future<void> write(List<Json> rows) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(storageKey, jsonEncode(rows))) {
      throw const ApiException('Không lưu được bản nháp trên thiết bị.');
    }
  }

  Future<void> add(Json body, String label) async {
    final rows = await read();
    if (rows.length >= 100) {
      throw const ApiException('Tối đa 100 bản nháp. Gửi hoặc xóa bớt trước.');
    }
    rows.add({'key': const Uuid().v4(), 'body': body, 'label': label, 'createdAt': DateTime.now().toIso8601String(), 'error': null});
    await write(rows);
  }

  Future<void> remove(String key) async => write((await read()).where((r) => r['key'] != key).toList());

  Future<int> sync(Api api) async {
    final rows = await read();
    var count = 0;
    for (final draft in List<Json>.from(rows)) {
      try {
        // Luôn dùng lại cùng key sau khi mất phản hồi để server không tạo order thứ hai.
        await api.request('/api/operations/commands/edge.order', body: Map<String, dynamic>.from(draft['body'] as Map), key: draft['key'] as String);
        rows.removeWhere((r) => r['key'] == draft['key']);
        count++;
      } catch (e) {
        draft['error'] = e.toString();
        if (e is ApiException && e.status == 0) {
          break;
        }
      }
      await write(rows);
    }
    await write(rows);
    return count;
  }
}
