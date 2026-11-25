import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/main.dart';
import 'package:kavora/auth_pages.dart';
import 'package:kavora/operations.dart';
import 'package:kavora/state.dart';

import 'pos_layout_test.dart' show fixture;

void main() {
  for (final size in [const Size(360, 640), const Size(1440, 900)]) {
    testWidgets('Đăng nhập không tràn ở ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = AppState();
      addTearDown(state.dispose);
      await tester.pumpWidget(MaterialApp(home: ShopAccessPage(state: state)));
      await tester.pumpAndSettle();
      expect(find.text('Vào gian hàng'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('Workspace phục vụ mở POS và chỉ hiện menu có quyền ở ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = fixture();
      addTearDown(state.dispose);
      await tester.pumpWidget(MaterialApp(home: Workspace(state: state)));
      await tester.pumpAndSettle();
      expect(find.text('Phòng / bàn'), findsOneWidget);
      if (size.width < 900) {
        await tester.tap(find.text('Thêm'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Bếp & phục vụ'), findsOneWidget);
      expect(find.text('Nhân viên'), findsNothing);
      expect(find.text('Kho nguyên liệu'), findsNothing);
      expect(tester.takeException(), isNull);
    });
    testWidgets('Màn bếp với tên món dài không tràn ở ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = fixture();
      addTearDown(state.dispose);
      state.data!['permissions'] = ['prepare'];
      state.data!['orders'] = [
        {
          'id': 'o1',
          'tableId': 't1',
          'tableName': 'Bàn 01',
          'createdAt': '2026-10-05T12:00:00.000Z',
          'version': 1,
          'items': [
            {'id': 'i1', 'name': 'Trà đào cam sả ít đường không đá size lớn', 'quantity': 3, 'note': 'Cho thêm ly riêng để mang đi', 'status': 'pending'},
          ],
        },
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(14),
              child: KitchenPage(state: state),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bắt đầu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('Thanh toán số tiền lớn không tràn ở ${size.width} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = fixture();
      state.data!['permissions'] = ['pay', 'discount'];
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentDialog(state: state, order: {'id': 'o1', 'tableName': 'Bàn 01', 'subtotal': 999000000, 'version': 1}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tiền mặt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
