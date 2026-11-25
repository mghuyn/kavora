import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'firebase_options.dart';

// Android gọi hàm này khi app nhận tin nhắn ở nền.
// Hàm phải nằm ngoài class để Flutter gọi được khi cần.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
}

class PushNotifications {
  static final messenger = GlobalKey<ScaffoldMessengerState>();

  static bool ready = false;
  static final status = ValueNotifier<String>('Đang chuẩn bị thông báo');
  static final openChat = ValueNotifier<int>(0);

  static String? openChatShopId;
  static String? _deviceToken;

  static StreamSubscription<String>? _tokens;
  static StreamSubscription<RemoteMessage>? _foreground;
  static StreamSubscription<RemoteMessage>? _opened;

  static void _requestChat(RemoteMessage message) {
    if (message.data['type'] != 'shop_chat') return;

    openChatShopId = message.data['shopId'];
    openChat.value++;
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

      ready = true;
      status.value = 'Sẵn sàng nhận thông báo chat';

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);

      await _opened?.cancel();
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_requestChat);

      final firstMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (firstMessage != null) {
        _requestChat(firstMessage);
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

      status.value = 'Đã bật thông báo chat trên thiết bị này';
    } catch (error) {
      status.value = 'Chưa đăng ký được thiết bị nhận thông báo';
      debugPrint('Chưa đăng ký mã thiết bị: $error');
    }
  }

  // Chỉ gọi sau khi nhân viên đã đăng nhập và API đã có token.
  static void attach(Api api) {
    if (!ready || api.token == null) return;

    _tokens?.cancel();
    _foreground?.cancel();

    final messaging = FirebaseMessaging.instance;

    unawaited(() async {
      try {
        final permission = await messaging.requestPermission();

        if (permission.authorizationStatus == AuthorizationStatus.denied) {
          status.value = 'Bạn chưa cấp quyền thông báo cho KAVORA';
          return;
        }

        final token = await messaging.getToken();
        if (token != null && api.token != null) {
          await _register(api, token);
        }
      } catch (error) {
        status.value = 'Không lấy được mã thông báo của thiết bị';
        debugPrint('Chưa đăng ký thông báo: $error');
      }
    }());

    _tokens = messaging.onTokenRefresh.listen((token) {
      final oldToken = _deviceToken;

      if (api.token != null && oldToken != null && oldToken != token) {
        unawaited(api.unregisterDevice(oldToken).catchError((_) {}));
      }

      if (api.token != null) {
        unawaited(_register(api, token));
      }
    });

    _foreground = FirebaseMessaging.onMessage.listen((message) {
      final title = message.notification?.title ?? 'KAVORA';
      final body = message.notification?.body ?? 'Có tin mới';

      messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text('$title: $body'),
          action: SnackBarAction(label: 'Mở', textColor: Colors.white, onPressed: () => _requestChat(message)),
        ),
      );
    });
  }

  static Future<void> detach(Api api) async {
    await _tokens?.cancel();
    await _foreground?.cancel();

    _tokens = null;
    _foreground = null;
    openChatShopId = null;
    openChat.value = 0;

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
      status.value = 'Đã ngừng nhận thông báo cho tài khoản này';
    }
  }
}
