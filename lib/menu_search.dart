// Tìm kiếm tiếng Việt có dấu hoặc không dấu, không thêm thư viện.
String menuSearchKey(Object? value) {
  var text = (value ?? '').toString().toLowerCase();
  const groups = <String, String>{
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
    'd': 'đ',
  };
  for (final entry in groups.entries) {
    for (final letter in entry.value.split('')) {
      text = text.replaceAll(letter, entry.key);
    }
  }
  return text.replaceAll(RegExp(r'[\u0300-\u036f]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool menuMatches(Object? name, Object? id, String query) {
  final haystack = menuSearchKey('$name $id');
  return menuSearchKey(query).split(' ').every(haystack.contains);
}
