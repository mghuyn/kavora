import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'state.dart';
import 'ui.dart';

// Ảnh mẫu chỉ dùng khi món chưa có ảnh riêng do gian hàng tải lên.
// Use a local illustrative photo only when the product has no custom image.
// Exact product names prevent a shared generic picture from being attached to unrelated food.
const _menuPhotos = <String, String>{
  'cà phê đen đá': 'assets/menu/sp001.webp',
  'bạc xỉu': 'assets/menu/sp003.webp',
  'americano': 'assets/menu/sp004.webp',
  'espresso': 'assets/menu/sp005.webp',
  'cappuccino': 'assets/menu/sp006.webp',
  'latte': 'assets/menu/sp007.webp',
  'mocha': 'assets/menu/sp008.webp',
  'cold brew cam': 'assets/menu/sp009.webp',
  'cold brew sữa tươi': 'assets/menu/sp010.webp',
  'trà vải hoa hồng': 'assets/menu/sp012.webp',
  'trà tắc mật ong': 'assets/menu/sp013.webp',
  'trà chanh nha đam': 'assets/menu/sp014.webp',
  'trà ô long sen': 'assets/menu/sp015.webp',
  'trà hibiscus berry': 'assets/menu/sp016.webp',
  'trà sữa truyền thống': 'assets/menu/sp017.webp',
  'trà sữa trân châu đường đen': 'assets/menu/sp018.webp',
  'matcha latte': 'assets/menu/sp019.webp',
  'matcha dâu': 'assets/menu/sp020.webp',
  'chocolate latte': 'assets/menu/sp021.webp',
  'sữa tươi trân châu đường đen': 'assets/menu/sp022.webp',
  'cà phê đá xay': 'assets/menu/sp023.webp',
  'cookies & cream': 'assets/menu/sp024.webp',
  'matcha đá xay': 'assets/menu/sp025.webp',
  'việt quất yogurt': 'assets/menu/sp026.webp',
  'nước ép cam': 'assets/menu/sp027.webp',
  'nước ép dưa hấu': 'assets/menu/sp028.webp',
  'soda chanh dây': 'assets/menu/sp029.webp',
  'soda việt quất': 'assets/menu/sp030.webp',
  'tiramisu': 'assets/menu/sp032.webp',
  'cheesecake chanh dây': 'assets/menu/sp033.webp',
  'brownie chocolate': 'assets/menu/sp034.webp',
  'khoai tây chiên': 'assets/menu/sp035.webp',
  'gà viên sốt cay': 'assets/menu/sp036.webp',
  'bánh mì bò trứng': 'assets/menu/sp037.webp',
  'cơm gà teriyaki': 'assets/menu/sp039.webp',
  'cá hồi áp chảo': 'assets/menu/sp040.webp',
  'cà phê sữa đá': 'assets/menu/ca-phe-sua-da.webp',
  'trà đào cam sả': 'assets/menu/tra-dao-cam-sa.webp',
  'bánh croissant bơ': 'assets/menu/croissant-bo.webp',
  'mì ý sốt bò bằm': 'assets/menu/mi-y-bo-bam.webp',
  'croissant bơ': 'assets/menu/croissant-bo.webp',
  'mì ý bò bằm': 'assets/menu/mi-y-bo-bam.webp',
  'trà đào nhiệt đới': 'assets/menu/tra-nhiet-doi.webp',
  'phở bò': 'assets/menu/pho-bo-hero.webp',
};

String? demoFoodPhoto(String? name) => _menuPhotos[name?.trim().toLowerCase()];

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

  Widget localFallback() => placeholderAsset == null
      ? fallback()
      : Image.asset(placeholderAsset!, height: height, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback());

  @override
  Widget build(BuildContext context) {
    if (path.trim().isEmpty) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: localFallback(),
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: Image.network(
        state.api.imageUrl(path),
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) => progress == null ? child : localFallback(),
        errorBuilder: (_, _, _) => localFallback(),
      ),
    );
  }
}

class DeviceImageField extends StatefulWidget {
  const DeviceImageField({super.key, required this.state, required this.value, required this.onChanged, this.scope = 'product', this.icon = Icons.restaurant_rounded, this.placeholderAsset});

  final AppState state;
  final String value;
  final ValueChanged<String> onChanged;
  final String scope;
  final IconData icon;
  final String? placeholderAsset;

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
        AppImage(state: widget.state, path: widget.value, height: 190, icon: widget.icon, placeholderAsset: widget.placeholderAsset),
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
