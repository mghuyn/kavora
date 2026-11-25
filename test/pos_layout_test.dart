import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/pos.dart';
import 'package:kavora/state.dart';

AppState fixture() => AppState()
  ..data = {
    'user': {'id': 'u1', 'name': 'Phục vụ', 'role': 'waiter'},
    'permissions': ['order', 'serve'],
    'tables': [
      {'id': 't1', 'name': 'Bàn 01', 'area': 'Tầng 1', 'active': true, 'capacity': 4, 'status': 'available'},
    ],
    'categories': [
      {'id': 'c1', 'name': 'Cà phê'},
    ],
    'products': [
      {'id': 'p1', 'categoryId': 'c1', 'name': 'Bạc xỉu M', 'price': 35000, 'active': true, 'available': true, 'icon': 'coffee', 'imageUrl': ''},
    ],
    'orders': [],
  };
void main() {
  for (final size in [const Size(360, 640), const Size(768, 1024), const Size(1440, 900)]) {
    testWidgets('Chọn bàn, gọi món và xem phiếu ở ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = fixture();
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(14),
              child: PosPage(state: state),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Bàn 01').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bàn 01').first);
      await tester.pumpAndSettle();
      expect(find.text('Bạc xỉu M'), findsOneWidget);
      await tester.ensureVisible(find.text('Bạc xỉu M'));
      await tester.tap(find.text('Bạc xỉu M'));
      await tester.pumpAndSettle();
      if (size.width < 878) {
        await tester.tap(find.widgetWithIcon(FilledButton, Icons.shopping_bag_outlined));
        await tester.pumpAndSettle();
      }
      expect(find.text('Gửi order'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
