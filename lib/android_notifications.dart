import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AndroidNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _shopKey = 'kavora_notification_shop';
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const _channels = <String, String>{
    'chat': 'Chat nội bộ', 'service': 'Bếp và phục vụ',
    'stock': 'Kho nguyên liệu', 'payment': 'Thanh toán',
  };
  static String? category(Object? type) => switch (type) {
    'shop_chat' => 'chat',
    'order_new' || 'item_ready' || 'order_cancelled' => 'service',
    'stock_low' => 'stock', 'payment_paid' => 'payment', _ => null,
  };
  static String channelId(String category) => 'kavora_${category}_v2';
  // Stable positive integer, not Dart's process-specific hashCode.
  static int notificationId(String event) {
    var h = 2166136261;
    for (final c in event.codeUnits) { h = ((h ^ c) * 16777619) & 0xffffffff; }
    return h & 0x7fffffff;
  }
  static Future<void> initialize({void Function(Map<String, dynamic>)? onTap}) async {
    if (!supported) return;
    await _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('ic_kavora_notification')),
      onDidReceiveNotificationResponse: onTap == null ? null : (response) => _decode(response.payload, onTap),
    );
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final entry in _channels.entries) {
      await android?.createNotificationChannel(AndroidNotificationChannel(
        channelId(entry.key), entry.value, importance: Importance.high,
        description: 'Thông báo ${entry.value} của Kavora', playSound: true, enableVibration: true,
      ));
    }
    if (onTap != null) {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _decode(launch?.notificationResponse?.payload, onTap);
    }
  }
  static void _decode(String? payload, void Function(Map<String, dynamic>) onTap) {
    if (payload == null) return;
    try {
      final value = jsonDecode(payload);
      if (value is Map<String, dynamic>) onTap(value);
    } catch (_) { /* Invalid or outdated payload. */ }
  }
  static Future<void> bindShop(String shopId) async {
    if (!supported) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (prefs.getString(_shopKey) != shopId) await _plugin.cancelAll();
    await prefs.setString(_shopKey, shopId);
  }
  static Future<void> unbind() async {
    if (!supported) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_shopKey);
    await _plugin.cancelAll();
  }
  static Future<void> show(RemoteMessage message) async {
    if (!supported) return;
    final data = message.data;
    final group = category(data['type']);
    final event = data['eventId']?.toString() ?? message.messageId;
    final shop = data['shopId'];
    if (group == null || event == null || event.isEmpty || shop is! String) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (prefs.getString(_shopKey) != shop) return;
    final title = data['title']?.toString() ?? message.notification?.title ?? 'KAVORA';
    final body = data['body']?.toString() ?? message.notification?.body ?? '';
    await _plugin.show(notificationId(event), title, body, NotificationDetails(
      android: AndroidNotificationDetails(channelId(group), _channels[group]!,
        importance: Importance.high, priority: Priority.high, playSound: true,
        enableVibration: true, autoCancel: true, onlyAlertOnce: true,
        tag: event, styleInformation: BigTextStyleInformation(body),
        visibility: NotificationVisibility.private,
      ),
    ), payload: jsonEncode({'type': data['type'], 'shopId': shop}));
  }
}
