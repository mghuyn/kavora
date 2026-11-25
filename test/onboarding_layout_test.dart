import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/auth_pages.dart';
import 'package:kavora/customers.dart';
import 'package:kavora/cashbook.dart';
import 'package:kavora/state.dart';

void main() {
  for (final width in [360.0, 1440.0]) {
    testWidgets('Đăng ký chủ và tạo gian hàng ở $width px', (tester) async {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(Size(width, 760));
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = AppState();
      addTearDown(state.dispose);
      await tester.pumpWidget(MaterialApp(home: ShopAccessPage(state: state)));
      await tester.tap(find.text('Đăng ký gian hàng mới'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng ký gian hàng'), findsOneWidget);
      expect(find.text('TÀI KHOẢN CHỦ GIAN HÀNG'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Khách hàng và sổ quỹ ở $width px', (tester) async {
      tester.view.physicalSize = Size(width, 760);
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(Size(width, 760));
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = AppState()
        ..data = {
          'shop': {'name': 'Cà phê Sáng', 'type': 'cafe', 'ownerId': 'u1'},
          'user': {'id': 'u1', 'name': 'Quản lý', 'role': 'manager'},
          'permissions': ['order', 'report', 'cashbook', 'cashbook_write'],
          'customers': <Map<String, dynamic>>[],
        };
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CustomersPage(state: state)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Khách hàng'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CashbookPage(state: state)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sổ quỹ'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
