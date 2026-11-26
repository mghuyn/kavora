import 'package:flutter/material.dart';

import 'auth_pages.dart';
import 'state.dart';
import 'push_notifications.dart';
import 'ui.dart';
import 'shop_brand.dart';
import 'workspace_shell.dart';

export 'workspace_shell.dart' show Workspace;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PushNotifications.initialize();
  runApp(const KavoraApp());
}

class KavoraApp extends StatefulWidget {
  const KavoraApp({super.key, this.appState});

  final AppState? appState;

  @override
  State<KavoraApp> createState() => _KavoraAppState();
}

class _KavoraAppState extends State<KavoraApp> {
  late final AppState state = widget.appState ?? AppState();

  @override
  void dispose() {
    if (widget.appState == null) state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) {
      final shop = state.data == null ? state.selectedShop : state.data?['shop'];
      final brand = shop is Map ? shop['brandColor'] : null;
      final primary = brandPrimary(brand);
      final background = brandBackground(brand);
      return MaterialApp(
    scaffoldMessengerKey: PushNotifications.messenger,
    debugShowCheckedModeBanner: false,
    title: 'KAVORA',
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme.fromSeed(brightness: Brightness.light, seedColor: brandSeed(brand), primary: primary, onPrimary: Colors.white, secondary: gold, surface: Colors.white),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(color: ink, fontSize: 26, fontWeight: FontWeight.w800),
        titleLarge: TextStyle(color: ink, fontSize: 21, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700),
        bodyMedium: TextStyle(color: ink, fontSize: 14, height: 1.4),
        bodyLarge: TextStyle(color: ink, fontSize: 15, height: 1.4),
        labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: ink, elevation: 0),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: line),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: line),
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
      listTileTheme: ListTileThemeData(iconColor: primary, textColor: ink),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, showDragHandle: true),
      iconTheme: IconThemeData(color: primary),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: primary.withValues(alpha: .13),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(fontSize: 11, fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: primary.withValues(alpha: .12),
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    home: state.data == null ? AccessGate(state: state) : Workspace(state: state),
      );
    },
  );
}
