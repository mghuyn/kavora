// Ảnh minh họa nguyên liệu theo tên mẫu chính xác. Không ghi đè ảnh riêng.
import 'api.dart';

const _ingredientPhotos = <String, (String, String)>{
  "cà phê hạt rang": ('assets/menu/nl001.webp', 'https://images.unsplash.com/photo-1447933601403-0c6688de566e?auto=format&fit=crop&w=900&q=80'),
  "sữa đặc": ('assets/menu/nl002.webp', 'https://images.unsplash.com/photo-1550583724-b2692b85b150?auto=format&fit=crop&w=900&q=80'),
  "sữa tươi": ('assets/menu/nl003.webp', 'https://images.unsplash.com/photo-1550583724-b2692b85b150?auto=format&fit=crop&w=900&q=80'),
  "đường cát": ('assets/menu/nl004.webp', 'https://images.unsplash.com/photo-1581441363689-1f3c3c414635?auto=format&fit=crop&w=900&q=80'),
  "đá viên": ('assets/menu/nl005.webp', 'https://images.unsplash.com/photo-1499933374294-4584851497cc?auto=format&fit=crop&w=900&q=80'),
  "syrup cam": ('assets/menu/nl006.webp', 'https://images.unsplash.com/photo-1600271886742-f049cd451bba?auto=format&fit=crop&w=900&q=80'),
  "cam tươi": ('assets/menu/nl007.webp', 'https://images.unsplash.com/photo-1547514701-42782101795e?auto=format&fit=crop&w=900&q=80'),
  "trà đen": ('assets/menu/nl008.webp', 'https://images.unsplash.com/photo-1594631252845-29fc4cc8cde9?auto=format&fit=crop&w=900&q=80'),
  "đào miếng": ('assets/menu/nl009.webp', 'https://images.unsplash.com/photo-1595743825637-cdafc8ad4173?auto=format&fit=crop&w=900&q=80'),
  "sả tươi": ('assets/menu/nl010.webp', 'https://images.unsplash.com/photo-1594971973117-051ceea8b9c7?auto=format&fit=crop&w=900&q=80'),
  "syrup vải": ('assets/menu/nl011.webp', 'https://images.unsplash.com/photo-1622597467836-f3285f2131b8?auto=format&fit=crop&w=900&q=80'),
  "tắc tươi": ('assets/menu/nl012.webp', 'https://images.unsplash.com/photo-1590502593747-42a996133562?auto=format&fit=crop&w=900&q=80'),
  "mật ong": ('assets/menu/nl013.webp', 'https://images.unsplash.com/photo-1587049352851-8d4e89133924?auto=format&fit=crop&w=900&q=80'),
  "nha đam": ('assets/menu/nl014.webp', 'https://images.unsplash.com/photo-1596547609652-9cf5d8d76921?auto=format&fit=crop&w=900&q=80'),
  "trà ô long": ('assets/menu/nl015.webp', 'https://images.unsplash.com/photo-1594631252845-29fc4cc8cde9?auto=format&fit=crop&w=900&q=80'),
  "syrup hibiscus": ('assets/menu/nl016.webp', 'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&q=80'),
  "bột matcha": ('assets/menu/nl017.webp', 'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&q=80'),
  "trân châu đen": ('assets/menu/nl018.webp', 'https://images.unsplash.com/photo-1571934811356-5cc061b6821f?auto=format&fit=crop&w=900&q=80'),
  "bột cacao": ('assets/menu/nl019.webp', 'https://images.unsplash.com/photo-1511381939415-e44015466834?auto=format&fit=crop&w=900&q=80'),
  "bánh cookie": ('assets/menu/nl020.webp', 'https://images.unsplash.com/photo-1499636136210-6f4ee915583e?auto=format&fit=crop&w=900&q=80'),
  "sữa chua": ('assets/menu/nl021.webp', 'https://images.unsplash.com/photo-1488477181946-6428a0291777?auto=format&fit=crop&w=900&q=80'),
  "việt quất": ('assets/menu/nl022.webp', 'https://images.unsplash.com/photo-1425934398893-310a009a77f9?auto=format&fit=crop&w=900&q=80'),
  "chanh dây": ('assets/menu/nl023.webp', 'https://images.unsplash.com/photo-1604495772376-9657f0035eb5?auto=format&fit=crop&w=900&q=80'),
  "bánh croissant": ('assets/menu/nl024.webp', 'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=900&q=80'),
  "cốt bánh ngọt": ('assets/menu/nl025.webp', 'https://images.unsplash.com/photo-1578985545062-69928b1d9587?auto=format&fit=crop&w=900&q=80'),
  "khoai tây": ('assets/menu/nl026.webp', 'https://images.unsplash.com/photo-1518977676601-b53f82aba655?auto=format&fit=crop&w=900&q=80'),
  "gà viên": ('assets/menu/nl027.webp', 'https://images.unsplash.com/photo-1562967914-608f82629710?auto=format&fit=crop&w=900&q=80'),
  "thịt bò": ('assets/menu/nl028.webp', 'https://images.unsplash.com/photo-1602470520998-f4a52199a3d6?auto=format&fit=crop&w=900&q=80'),
  "mì ý": ('assets/menu/nl029.webp', 'https://images.unsplash.com/photo-1551183053-bf91a1d81141?auto=format&fit=crop&w=900&q=80'),
  "gạo": ('assets/menu/nl030.webp', 'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=900&q=80'),
  "thịt gà": ('assets/menu/nl031.webp', 'https://images.unsplash.com/photo-1604503468506-a8da13d82791?auto=format&fit=crop&w=900&q=80'),
  "cá hồi": ('assets/menu/nl032.webp', 'https://images.unsplash.com/photo-1467003909585-2f8a72700288?auto=format&fit=crop&w=900&q=80'),
  "rau củ": ('assets/menu/nl033.webp', 'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=900&q=80'),
  "phô mai": ('assets/menu/nl034.webp', 'https://images.unsplash.com/photo-1486297678162-eb2a19b0a32d?auto=format&fit=crop&w=900&q=80'),
  "trứng gà": ('assets/menu/nl035.webp', 'https://images.unsplash.com/photo-1582722872445-44dc5f7e3c8f?auto=format&fit=crop&w=900&q=80'),
  "bánh mì": ('assets/menu/nl036.webp', 'https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=900&q=80'),
  "soda": ('assets/menu/nl037.webp', 'https://images.unsplash.com/photo-1560508180-03f285f67ded?auto=format&fit=crop&w=900&q=80'),
  "sốt dâu": ('assets/menu/nl038.webp', 'https://images.unsplash.com/photo-1464965911861-746a04b4bca6?auto=format&fit=crop&w=900&q=80'),
  "dưa hấu": ('assets/menu/nl039.webp', 'https://images.unsplash.com/photo-1563114773-84221bd62daa?auto=format&fit=crop&w=900&q=80'),
  "sốt cà chua": ('assets/menu/nl040.webp', 'https://images.unsplash.com/photo-1561136594-7f68413baa99?auto=format&fit=crop&w=900&q=80'),
};

(String, String)? _ingredientPhoto(dynamic name) => _ingredientPhotos[name?.toString().trim().toLowerCase()];
String? ingredientDemoPhoto(dynamic name) => _ingredientPhoto(name)?.$1;
String ingredientImagePath(Json row) {
  final path = row['imageUrl']?.toString().trim() ?? '';
  final photo = _ingredientPhoto(row['name']);
  // Bỏ qua đúng URL demo cũ; ảnh được tải riêng vẫn ưu tiên.
  return photo != null && path == photo.$2 ? '' : path;
}
