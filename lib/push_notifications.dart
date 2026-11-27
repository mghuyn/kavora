import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'android_notifications.dart';
import 'firebase_options.dart';

// Android gọi hàm này khi app nhận tin nhắn ở nền.
// Hàm phải nằm ngoài class để Flutter gọi được khi cần.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  DartPluginRegistrant.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  // Old notification payloads are already displayed by Android in background.
  if (AndroidNotifications.supported && message.notification == null) {
    await AndroidNotifications.initialize();
    await AndroidNotifications.show(message);
  }
}

class PushNotifications {
  static final messenger = GlobalKey<ScaffoldMessengerState>();

  static bool ready = false;
  static final status = ValueNotifier<String>('Đang chuẩn bị thông báo');
  static final openPage = ValueNotifier<int>(0);

  static String? openShopId;
  static String? targetPage;
  static String? _activeShopId;
  static int _session = 0;
  static String? _deviceToken;

  static StreamSubscription<String>? _tokens;
  static StreamSubscription<RemoteMessage>? _foreground;
  static StreamSubscription<RemoteMessage>? _opened;

  static String? pageForType(Object? type) => switch (type) {
    'shop_chat' => 'chat',
    'order_new' || 'item_ready' || 'order_cancelled' => 'kitchen',
    'stock_low' => 'stock',
    'payment_paid' => 'invoices',
    _ => null,
  };

  static void _requestPage(RemoteMessage message) {
    _requestData(message.data);
  }

  static void _requestData(Map<String, dynamic> data) {
    final page = pageForType(data['type']);
    final shopId = data['shopId'];
    if (page == null || shopId is! String || shopId.isEmpty) return;
    if (_activeShopId != null && _activeShopId != shopId) return;
    openShopId = shopId;
    targetPage = page;
    openPage.value++;
  }

  static Future<void> initialize() async {
    // Windows vẫn dùng KAVORA bình thường, chỉ không nhận được FCM.
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      status.value = 'FCM chỉ hoạt động trên Android/iOS';
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }

      await AndroidNotifications.initialize(onTap: _requestData);

      ready = true;
      status.value = 'Sẵn sàng nhận thông báo';

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);

      await _opened?.cancel();
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_requestPage);

      final firstMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (firstMessage != null) {
        _requestPage(firstMessage);
      }
    } catch (error) {
      status.value = 'Firebase chưa khởi tạo được';
      debugPrint('Firebase chưa khởi tạo: $error');
    }
  }

  static Future<void> _register(Api api, String token) async {
    _deviceToken = token;

    try {
      await api.request('/api/chat/device', body: {'token': token});

      status.value = 'Đã bật thông báo trên thiết bị này';
    } catch (error) {
      status.value = 'Chưa đăng ký được thiết bị nhận thông báo';
      debugPrint('Chưa đăng ký mã thiết bị: $error');
    }
  }

  // Chỉ gọi sau khi nhân viên đã đăng nhập và API đã có token.
  static void attach(Api api, {required String? shopId}) {
    if (!ready || api.token == null || shopId == null) return;
    _activeShopId = shopId;
    final session = ++_session;
    final authToken = api.token;
    bool current() => session == _session && api.token == authToken;
    if (openShopId != shopId) {
      openShopId = null;
      targetPage = null;
    }

    _tokens?.cancel();
    _foreground?.cancel();

    final messaging = FirebaseMessaging.instance;

    unawaited(() async {
      try {
        await AndroidNotifications.bindShop(shopId);
        if (!current()) return;
        final permission = await messaging.requestPermission();

        if (permission.authorizationStatus == AuthorizationStatus.denied) {
          status.value = 'Bạn chưa cấp quyền thông báo cho KAVORA';
          return;
        }

        final token = await messaging.getToken();
        if (token != null && current()) {
          await _register(api, token);
        }
      } catch (error) {
        status.value = 'Không lấy được mã thông báo của thiết bị';
        debugPrint('Chưa đăng ký thông báo: $error');
      }
    }());

    _tokens = messaging.onTokenRefresh.listen((token) {
      if (!current()) return;
      final oldToken = _deviceToken;

      if (api.token != null && oldToken != null && oldToken != token) {
        unawaited(api.unregisterDevice(oldToken).catchError((_) {}));
      }

      if (api.token != null) {
        unawaited(_register(api, token));
      }
    });

    _foreground = FirebaseMessaging.onMessage.listen((message) {
      if (!current() || message.data['shopId'] != shopId || pageForType(message.data['type']) == null) return;
      if (AndroidNotifications.supported) {
        unawaited(AndroidNotifications.show(message).catchError((Object error) {
          debugPrint('Không hiện được thông báo Android: $error');
        }));
        return;
      }
      final title = message.data['title']?.toString() ?? message.notification?.title ?? 'KAVORA';
      final body = message.data['body']?.toString() ?? message.notification?.body ?? 'Có tin mới';

      messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text('$title: $body'),
          action: SnackBarAction(label: 'Mở', textColor: Colors.white, onPressed: () { if (current()) _requestPage(message); }),
        ),
      );
    });
  }

  static Future<void> detach(Api api) async {
    _session++;
    _activeShopId = null;
    try { await AndroidNotifications.unbind(); } catch (_) {}
    await _tokens?.cancel();
    await _foreground?.cancel();

    _tokens = null;
    _foreground = null;
    openShopId = null;
    targetPage = null;

    final token = _deviceToken;
    _deviceToken = null;

    if (ready && api.token != null && token != null) {
      try {
        await api.unregisterDevice(token);
      } catch (_) {
        // Có thể mất mạng lúc nhân viên đăng xuất.
      }
    }

    if (ready) {
      // Also invalidate the device token locally if logout could not reach API.
      try { await FirebaseMessaging.instance.deleteToken(); } catch (_) {}
      status.value = 'Đã ngừng nhận thông báo cho tài khoản này';
    }
  }
}
