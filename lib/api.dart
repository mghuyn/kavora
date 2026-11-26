import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  final String message;
  final int status;

  const ApiException(this.message, [this.status = 0]);

  @override
  String toString() => message;
}

class Api {
  static const _configuredBase = String.fromEnvironment('API_URL');
  static bool get hasConfiguredBase => _configuredBase.isNotEmpty;

  String base = _configuredBase.isNotEmpty
      ? _configuredBase
      : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:3000'
      : 'http://localhost:3000';

  String? token, shopToken;
  Json? selectedShop;

  final http.Client _client = http.Client();
  final Map<String, String> _retryKeys = {};

  bool _isLocalHost(String host) {
    if (host == 'localhost' || host == '127.0.0.1') return true;

    final parts = host.split('.');
    if (parts.length != 4 || parts.any((part) => int.tryParse(part) == null)) return false;

    final first = int.parse(parts[0]);
    final second = int.parse(parts[1]);
    return first == 10 || first == 192 && second == 168 || first == 172 && second >= 16 && second <= 31;
  }

  // Thử kết nối trước khi chuyển thiết bị sang một API khác.
  Future<void> checkServer(String address) async {
    final uri = Uri.tryParse(address.trim());
    if (uri == null) {
      throw const ApiException('Nhập địa chỉ HTTPS hoặc IP mạng Wi‑Fi nội bộ, ví dụ http://192.168.1.5:3000.');
    }

    final host = uri.host.toLowerCase();
    final local = _isLocalHost(host);
    final invalid =
        host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && local));
    if (invalid) {
      throw const ApiException('Nhập địa chỉ HTTPS hoặc IP mạng Wi‑Fi nội bộ, ví dụ http://192.168.1.5:3000.');
    }
    try {
      final url = '${address.replaceAll(RegExp(r'/+$'), '')}/health';
      final response = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      final result = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200 || result is! Map || result['ok'] != true) {
        throw const ApiException('Địa chỉ này không phải máy chủ KAVORA.');
      }
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Máy chủ phản hồi quá chậm. Nếu dùng Render, hãy chờ dịch vụ khởi động rồi thử lại.');
    } on http.ClientException {
      throw const ApiException('Không gặp máy chủ. Kiểm tra cùng Wi-Fi, IP, cổng 3000 và Windows Firewall.');
    } catch (_) {
      throw const ApiException('Không kiểm tra được máy chủ. Kiểm tra lại địa chỉ API.');
    }
  }

  // Ảnh API lưu có đường dẫn dạng /media/ten-anh.jpg.
  // Hàm này ghép thêm địa chỉ API để điện thoại hiển thị được ảnh.
  String imageUrl(dynamic value) {
    final path = value?.toString().trim() ?? '';
    if (path.isEmpty) return '';

    final uri = Uri.tryParse(path);
    if (uri?.hasScheme == true) return path;

    return '$base${path.startsWith('/') ? '' : '/'}$path';
  }

  Map<String, String> get headers => {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};

  Future<dynamic> request(String path, {Json? body, String? key, Duration timeout = const Duration(seconds: 12)}) async {
    try {
      final requestHeaders = {...headers};

      if (key != null) {
        requestHeaders['Idempotency-Key'] = key;
      }

      final url = Uri.parse('$base$path');

      final http.Response response;
      if (body == null) {
        response = await _client.get(url, headers: requestHeaders).timeout(timeout);
      } else {
        final encoded = jsonEncode(body);
        response = await _client.post(url, headers: requestHeaders, body: encoded).timeout(timeout);
      }

      final data = jsonDecode(utf8.decode(response.bodyBytes));

      if (response.statusCode >= 400) {
        throw ApiException(data is Map ? data['error']?.toString() ?? 'Yêu cầu thất bại' : 'Yêu cầu thất bại', response.statusCode);
      }

      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Máy chủ phản hồi quá chậm. Giữ nguyên dữ liệu rồi thử lại.', 408);
    } on http.ClientException {
      throw const ApiException('Không gặp được máy chủ API. Kiểm tra địa chỉ đã kết nối và mạng Internet/Wi-Fi.');
    } on FormatException {
      throw const ApiException('Máy chủ trả về dữ liệu không hợp lệ. Hãy kiểm tra log backend.');
    } catch (_) {
      throw const ApiException(
        'Mất kết nối hoặc chưa biết kết quả thao tác. '
        'Giữ nguyên dữ liệu và thử lại để dùng cùng mã yêu cầu.',
      );
    }
  }

  Future<void> unregisterDevice(String deviceToken) async {
    if (token == null || deviceToken.isEmpty) return;

    final body = jsonEncode({'token': deviceToken});
    await _client.delete(Uri.parse('$base/api/chat/device'), headers: headers, body: body).timeout(const Duration(seconds: 5));
  }

  // Đăng nhập tài khoản nhân viên sau khi đã chọn gian hàng.
  Future<void> login(String username, String password) async {
    if (shopToken == null) {
      throw const ApiException('Hãy đăng nhập gian hàng trước.');
    }

    final data = await request('/api/auth/login', body: {'shopToken': shopToken, 'username': username, 'password': password});

    token = data['token'];
    _retryKeys.clear();
  }

  // Đăng nhập vào một gian hàng trước khi chọn nhân viên.
  Future<Json> loginShop(String code, String password) async {
    final data = Map<String, dynamic>.from(await request('/api/auth/shop', body: {'shopCode': code, 'password': password}) as Map);

    shopToken = data['shopToken']?.toString();
    selectedShop = Map<String, dynamic>.from(data['shop'] as Map);

    token = null;
    return selectedShop!;
  }

  // Đăng ký gian hàng mới.
  Future<Json> registerShop(Json form) async {
    final data = Map<String, dynamic>.from(await request('/api/auth/register-shop', body: form) as Map);

    shopToken = data['shopToken']?.toString();
    selectedShop = Map<String, dynamic>.from(data['shop'] as Map);

    token = null;
    return selectedShop!;
  }

  // Quản trị viên hệ thống đăng nhập bằng luồng riêng.
  Future<void> adminLogin(String username, String password) async {
    final data = await request('/api/auth/admin-login', body: {'username': username, 'password': password});

    token = data['token'];
    _retryKeys.clear();
  }

  Future<void> register(String name, String username, String password) async {
    final data = await request('/api/auth/register', body: {'name': name, 'username': username, 'password': password});

    token = data['token'];
    _retryKeys.clear();
  }

  Future<void> createShop(String name, String type, String password) async {
    await request('/api/shops', body: {'name': name, 'type': type, 'password': password});
  }

  Future<Json> updateShop(String name, String type, Json profile) => _saveShop({
    'name': name, 'type': type, ...profile,
  });

  Future<Json> changeShopPassword(String currentPassword, String newPassword) => _saveShop({
    'currentPassword': currentPassword, 'newPassword': newPassword,
  });

  Future<Json> _saveShop(Json body) async {
    final data = Map<String, dynamic>.from(
      await request('/api/shops/current', body: body) as Map,
    );
    shopToken = data['shopToken']?.toString();
    selectedShop = Map<String, dynamic>.from(data['shop'] as Map);
    return selectedShop!;
  }

  Future<Json> bootstrap() async {
    // Render có thể mất hơn 12 giây ở lần đánh thức đầu tiên.
    final data = await request('/api/bootstrap', timeout: const Duration(seconds: 25));
    return Map<String, dynamic>.from(data);
  }

  // Gửi ảnh về API dưới dạng base64.
  // API lưu ảnh rồi trả về đường dẫn /media/...
  Future<String> uploadImage(Uint8List bytes, String fileName, String mimeType, {String scope = 'product'}) async {
    const maxSize = 20 * 1024 * 1024;

    if (bytes.length > maxSize) {
      throw const ApiException('Dung lượng ảnh tối đa là 20 MB.');
    }

    final result = await request(
      '/api/uploads/images',
      body: {'fileName': fileName, 'mimeType': mimeType, 'scope': scope, 'data': base64Encode(bytes)},
      timeout: const Duration(seconds: 60),
    );

    return result['path']?.toString() ?? '';
  }

  Future<dynamic> command(String name, Json body) async {
    final fingerprint = jsonEncode([name, body]);

    final key = _retryKeys.putIfAbsent(fingerprint, () => const Uuid().v4());

    try {
      final result = await request('/api/commands/$name', body: body, key: key);

      _retryKeys.remove(fingerprint);
      return result;
    } on ApiException catch (error) {
      if (error.status >= 400 && error.status < 500) {
        _retryKeys.remove(fingerprint);
      }

      rethrow;
    }
  }

  // Giữ mã yêu cầu khi mất mạng để thử lại không tạo hai phiên hoặc hai sự kiện.
  Future<Json> postOnce(String path, Json body) async {
    final fingerprint = jsonEncode(['post', path, body]);
    final key = _retryKeys.putIfAbsent(fingerprint, () => const Uuid().v4());
    try {
      final result = await request(path, body: body, key: key);
      _retryKeys.remove(fingerprint);
      return Map<String, dynamic>.from(result as Map);
    } on ApiException catch (error) {
      if (error.status >= 400 && error.status < 500) {
        _retryKeys.remove(fingerprint);
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await request('/api/auth/logout', body: {});
    } finally {
      token = null;
      _retryKeys.clear();
    }
  }

  // Backend nhận thay đổi từ Firebase rồi báo cho ứng dụng qua SSE.
  // Mật khẩu SQL và Firebase Admin không được đưa vào ứng dụng Flutter.
  Stream<int> events() async* {
    final client = http.Client();

    try {
      final request = http.Request('GET', Uri.parse('$base/api/events'));

      request.headers.addAll(headers);
      final response = await client.send(request);

      if (response.statusCode != 200) return;

      await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (!line.startsWith('data: ')) continue;

        final data = jsonDecode(line.substring(6));
        yield data['revision'] as int;
      }
    } finally {
      client.close();
    }
  }

  void dispose() {
    _client.close();
  }
}
