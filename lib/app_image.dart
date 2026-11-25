import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'state.dart';
import 'ui.dart';

// Ảnh mẫu chỉ dùng khi món chưa có ảnh riêng do gian hàng tải lên.
String? demoFoodPhoto(String? name) {
  return switch (name) {
    'Cà phê sữa đá' => 'assets/menu/ca-phe-sua-da.png',
    'Trà đào nhiệt đới' => 'assets/menu/tra-nhiet-doi.png',
    'Trà đào cam sả' => 'assets/menu/tra-dao-cam-sa.png',
    'Mì Ý bò bằm' => 'assets/menu/mi-y-bo-bam.png',
    'Croissant bơ' => 'assets/menu/croissant-bo.png',
    'Phở bò' => 'assets/menu/pho-bo-hero.png',
    _ => null,
  };
}

class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    required this.state,
    required this.path,
    this.height = 150,
    this.icon = Icons.restaurant_rounded,
    this.placeholderAsset,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  final AppState state;
  final String path;
  final double height;
  final IconData icon;
  final String? placeholderAsset;
  final BorderRadius borderRadius;

  Widget fallback() => Container(
    height: height,
    width: double.infinity,
    decoration: const BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF0F0E7), Color(0xFFE4EADf)]),
    ),
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 36, color: const Color(0xFF89998A)),
        const SizedBox(height: 9),
        const Text(
          'CHƯA CÓ ẢNH',
          style: TextStyle(color: Color(0xFF89998A), fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (path.trim().isEmpty) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: placeholderAsset == null
            ? fallback()
            : Image.asset(placeholderAsset!, height: height, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback()),
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: Image.network(state.api.imageUrl(path), height: height, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback()),
    );
  }
}

class DeviceImageField extends StatefulWidget {
  const DeviceImageField({super.key, required this.state, required this.value, required this.onChanged, this.scope = 'product', this.icon = Icons.restaurant_rounded});

  final AppState state;
  final String value;
  final ValueChanged<String> onChanged;
  final String scope;
  final IconData icon;

  @override
  State<DeviceImageField> createState() => _DeviceImageFieldState();
}

class _DeviceImageFieldState extends State<DeviceImageField> {
  final picker = ImagePicker();
  bool uploading = false;

  String mimeType(XFile file) {
    final reported = file.mimeType?.toLowerCase();
    if (reported != null && reported.isNotEmpty) return reported;
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> chooseImage() async {
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 92, maxWidth: 2400);
    if (file == null || !mounted) return;

    setState(() => uploading = true);
    try {
      final path = await widget.state.api.uploadImage(await file.readAsBytes(), file.name, mimeType(file), scope: widget.scope);
      if (mounted) widget.onChanged(path);
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ảnh minh họa', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        AppImage(state: widget.state, path: widget.value, height: 190, icon: widget.icon),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: uploading ? null : chooseImage,
              icon: uploading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.photo_library_outlined),
              label: Text(uploading ? 'Đang tải ảnh…' : 'Chọn từ thiết bị'),
            ),
            if (widget.value.isNotEmpty)
              TextButton.icon(onPressed: uploading ? null : () => widget.onChanged(''), icon: const Icon(Icons.delete_outline), label: const Text('Bỏ ảnh')),
          ],
        ),
        const SizedBox(height: 4),
        const Text('JPG, PNG, WEBP · tối đa 20 MB', style: TextStyle(color: muted, fontSize: 11)),
      ],
    );
  }
}
