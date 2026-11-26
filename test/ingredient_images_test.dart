import 'package:flutter_test/flutter_test.dart';
import '../lib/ingredient_images.dart';

void main() {
  test('Nguyên liệu có ảnh mẫu đúng tên và không thay ảnh người dùng', () {
    expect(ingredientDemoPhoto(' Cà phê hạt rang '), 'assets/menu/nl001.webp');
    expect(ingredientDemoPhoto('Sốt cà chua'), 'assets/menu/nl040.webp');
    expect(ingredientDemoPhoto('Nguyên liệu mới'), isNull);
    expect(ingredientImagePath({'name':'Cà phê hạt rang','imageUrl':'/media/custom.jpg'}), '/media/custom.jpg');
    expect(ingredientImagePath({'name':'Cà phê hạt rang','imageUrl':'https://images.unsplash.com/photo-1447933601403-0c6688de566e?auto=format&fit=crop&w=900&q=80'}), '');
  });
}
