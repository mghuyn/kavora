import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/push_notifications.dart';
import 'package:kavora/android_notifications.dart';

void main() {
  test('Android notifications have separate channels and stable IDs', () {
    expect(AndroidNotifications.category('shop_chat'), 'chat');
    expect(AndroidNotifications.category('item_ready'), 'service');
    expect(AndroidNotifications.category('stock_low'), 'stock');
    expect(AndroidNotifications.category('payment_paid'), 'payment');
    expect(AndroidNotifications.category('unknown'), isNull);
    expect(AndroidNotifications.channelId('chat'), isNot(AndroidNotifications.channelId('service')));
    expect(AndroidNotifications.notificationId('msg-1'), AndroidNotifications.notificationId('msg-1'));
    expect(AndroidNotifications.notificationId('msg-1'), isNot(AndroidNotifications.notificationId('msg-2')));
  });
  test('FCM notification types resolve only to known pages', () {
    expect(PushNotifications.pageForType('shop_chat'), 'chat');
    for (final type in ['order_new', 'item_ready', 'order_cancelled']) {
      expect(PushNotifications.pageForType(type), 'kitchen');
    }
    expect(PushNotifications.pageForType('stock_low'), 'stock');
    expect(PushNotifications.pageForType('payment_paid'), 'invoices');
    expect(PushNotifications.pageForType('admin'), isNull);
    expect(PushNotifications.pageForType(null), isNull);
  });
}
