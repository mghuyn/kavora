import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kavora/catalog_page.dart';
import 'package:kavora/app_image.dart';
import 'package:kavora/inventory_pages.dart' show StockPage;
import 'package:kavora/main.dart';
import 'package:kavora/operations.dart';
import 'package:kavora/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  for (final size in [const Size(390, 844), const Size(1440, 960)]) {
    testWidgets('UI mới: menu, chi tiết, kho, bếp ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.binding.setSurfaceSize(size);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = AppState();
      await state.restoreShop();
      state.data = Map<String, dynamic>.from(jsonDecode(File('test/ui_fixture.json').readAsStringSync()));
      addTearDown(state.dispose);

      // Ảnh chụp từ widget Flutter thật với dữ liệu kiểm thử, không phải mockup HTML.
      final fontRoot = Platform.environment['KAVORA_TEST_FONT_DIR'];
      if (fontRoot != null) {
        final loader = FontLoader('Roboto');
        for (final name in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
          loader.addFont(Future.value(ByteData.sublistView(File('$fontRoot/$name').readAsBytesSync())));
        }
        await loader.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(Future.value(ByteData.sublistView(File('$fontRoot/MaterialIcons-Regular.otf').readAsBytesSync())));
        await icons.load();
        // Flutter test dùng Ahem mặc định ở một vài trạng thái nút.
        final fallback = FontLoader('Ahem');
        fallback.addFont(Future.value(ByteData.sublistView(File('$fontRoot/Roboto-Regular.ttf').readAsBytesSync())));
        await fallback.load();
      }
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: KavoraApp(appState: state),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        for (final product in state.data!['products'] as List) {
          final asset = demoFoodPhoto(product['name'] as String?);
          if (asset != null) {
            await precacheImage(AssetImage(asset), boundary.currentContext!);
          }
        }
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bàn 02').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      Future<void> capture(String name) async {
        final output = Platform.environment['KAVORA_SCREENSHOTS'];
        if (output == null) return;
        await tester.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(output).createSync(recursive: true);
          File('$output/${name}_${size.width.toInt()}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('ban_hang');

      // Chuyển từng màn qua host có cùng theme, kiểm tra overflow trên cả 2 kích thước.
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      Future<void> open(Widget page) async {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: app.theme,
              home: Scaffold(
                body: SafeArea(
                  child: Padding(padding: const EdgeInsets.all(20), child: page),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await open(CatalogPage(state: state));
      await capture('thuc_don');
      await tester.tap(find.text('Cà phê sữa đá').first);
      await tester.pumpAndSettle();
      expect(find.text('Công thức cho 1 suất'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      await open(StockPage(state: state));
      await capture('kho');
      await open(KitchenPage(state: state));
      await capture('bep');
    });
  }
}
