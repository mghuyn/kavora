import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/app_image.dart';
import 'package:kavora/design_widgets.dart';

void main() {
  testWidgets('Mobile filter collapses and keeps search text', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: CollapsibleFilters(
      title: 'Bộ lọc', summary: '40 món', child: TextField(),
    ))));
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Bộ lọc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'matcha');
    await tester.tap(find.text('Bộ lọc'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Bộ lọc'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text ?? tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'matcha');
  });

  testWidgets('All 40 menu items have a valid local asset', (tester) async {
    const names = [
      'Cà phê đen đá',
      'Cà phê sữa đá',
      'Bạc xỉu',
      'Americano',
      'Espresso',
      'Cappuccino',
      'Latte',
      'Mocha',
      'Cold brew cam',
      'Cold brew sữa tươi',
      'Trà đào cam sả',
      'Trà vải hoa hồng',
      'Trà tắc mật ong',
      'Trà chanh nha đam',
      'Trà ô long sen',
      'Trà hibiscus berry',
      'Trà sữa truyền thống',
      'Trà sữa trân châu đường đen',
      'Matcha latte',
      'Matcha dâu',
      'Chocolate latte',
      'Sữa tươi trân châu đường đen',
      'Cà phê đá xay',
      'Cookies & Cream',
      'Matcha đá xay',
      'Việt quất yogurt',
      'Nước ép cam',
      'Nước ép dưa hấu',
      'Soda chanh dây',
      'Soda việt quất',
      'Bánh croissant bơ',
      'Tiramisu',
      'Cheesecake chanh dây',
      'Brownie chocolate',
      'Khoai tây chiên',
      'Gà viên sốt cay',
      'Bánh mì bò trứng',
      'Mì Ý sốt bò bằm',
      'Cơm gà teriyaki',
      'Cá hồi áp chảo',
    ];
    final paths = <String>{};
    for (final name in names) {
      final path = demoFoodPhoto(name);
      expect(path, isNotNull, reason: name);
      paths.add(path!);
      final bytes = await rootBundle.load(path);
      expect(bytes.lengthInBytes, greaterThan(0), reason: name);
    }
    expect(paths.length, 40);
    expect(demoFoodPhoto('Món chưa đăng ký'), isNull);
  });
}
