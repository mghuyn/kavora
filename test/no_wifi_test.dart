import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kavora/main.dart';
import 'package:kavora/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Bỏ IP cũ và không hiển thị nút kết nối Wi-Fi', (tester) async {
    SharedPreferences.setMockInitialValues({
      'kavora_api_base': 'http://192.168.0.99:3000',
      'kavora_shop_token': 'old-token',
      'kavora_shop_id': 'old-shop',
      'kavora_shop_code': 'OLD',
      'kavora_shop_name': 'Old shop',
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(KavoraApp(appState: state));
    await tester.pump(const Duration(seconds: 1));
    expect(state.api.base, isNot('http://192.168.0.99:3000'));
    expect(state.hasShop, isFalse);
    expect(find.text('Kết nối Wi-Fi'), findsNothing);
  });
}
