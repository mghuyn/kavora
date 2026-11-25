import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/api.dart';
import 'package:kavora/main.dart';
import 'package:kavora/state.dart';

void main() {
  test('App Windows mặc định gọi API trên máy', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final api = Api();
    addTearDown(api.dispose);
    expect(api.base, 'http://localhost:3000');
  });

  testWidgets('KAVORA mở màn hình đăng nhập gian hàng', (tester) async {
    final state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(KavoraApp(appState: state));
    // State khôi phục gian hàng chạy bất đồng bộ; một số animation nền
    // không kết thúc nên test chỉ đợi khung đăng nhập hiển thị.
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Vào gian hàng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
