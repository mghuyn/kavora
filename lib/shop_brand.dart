import 'package:flutter/material.dart';
import 'app_image.dart';
import 'state.dart';

const shopPalettes = <String, String>{
  '#28634F': 'Xanh lá', '#245F92': 'Xanh biển', '#66519A': 'Tím',
  '#9A4F65': 'Hồng đất', '#A65430': 'Cam đất', '#795548': 'Nâu cà phê',
  '#3D5364': 'Xanh xám', '#942F3C': 'Đỏ rượu',
};

String validBrandHex(dynamic value) {
  final text = value?.toString().toUpperCase() ?? '';
  return RegExp(r'^#[0-9A-F]{6}$').hasMatch(text) ? text : '#28634F';
}
Color brandSeed(dynamic value) => Color(int.parse(validBrandHex(value).substring(1), radix: 16) | 0xFF000000);
// Giữ độ tương phản chữ trắng trên màu nút, kể cả khi API nhận màu sáng.
Color brandPrimary(dynamic value) {
  var color = brandSeed(value);
  while (color.computeLuminance() > .18) {
    color = Color.lerp(color, Colors.black, .10)!;
  }
  return color;
}
Color brandBackground(dynamic value) => Color.alphaBlend(brandSeed(value).withValues(alpha: .085), const Color(0xFFFAFAF8));

class ShopLogo extends StatelessWidget {
  const ShopLogo({super.key, required this.state, required this.path, required this.name, this.size = 46, this.color});
  final AppState state;
  final String path, name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? 'K' : name.trim().characters.first.toUpperCase();
    final primary = color ?? Theme.of(context).colorScheme.primary;
    Widget fallback() => ColoredBox(color: primary, child: Center(child: Text(initial, style: TextStyle(color: Colors.white, fontSize: size * .52, fontWeight: FontWeight.w800))));
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: SizedBox.square(
        dimension: size,
        child: path.trim().isEmpty ? fallback() : Image.network(state.api.imageUrl(path), fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback()),
      ),
    );
  }
}

class ShopBanner extends StatelessWidget {
  const ShopBanner({super.key, required this.state, required this.path, required this.name, this.height = 140, this.color});
  final AppState state;
  final String path, name;
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final primary = color ?? Theme.of(context).colorScheme.primary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Container(height: height, width: double.infinity, decoration: BoxDecoration(gradient: LinearGradient(colors: [primary, Color.lerp(primary, Colors.black, .27)!])), child: const Center(child: Icon(Icons.storefront_rounded, color: Colors.white54, size: 48))),
          if (path.isNotEmpty) AppImage(state: state, path: path, height: height, icon: Icons.storefront_outlined, borderRadius: BorderRadius.zero),
          Positioned(left: 0, right: 0, bottom: 0, child: Container(padding: const EdgeInsets.fromLTRB(12, 18, 12, 10), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black54])), child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)))),
        ],
      ),
    );
  }
}
