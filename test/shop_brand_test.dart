import 'package:flutter_test/flutter_test.dart';
import '../lib/shop_brand.dart';

void main() {
  test('Màu nền đổi theo gian hàng và màu nút có độ tương phản', () {
    expect(brandBackground('#28634F'), isNot(brandBackground('#66519A')));
    expect(validBrandHex('#66519a'), '#66519A');
    expect(validBrandHex('wrong'), '#28634F');
    for (final color in [...shopPalettes.keys, '#FFFFFF']) {
      expect(brandPrimary(color).computeLuminance(), lessThanOrEqualTo(.18));
    }
  });
}
