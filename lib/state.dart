import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'push_notifications.dart';

class AppState extends ChangeNotifier {
  final Api api = Api();
  Json? data;
  bool initialized = false;
  bool adminLogin = false;
  bool busy = false;
  bool online = true;
  bool live = false;
  String? error;
  DateTime? updatedAt;
  StreamSubscription<int>? _events;
  Timer? _poll;
  Timer? _reconnect;
  bool _refreshing = false;
  bool _disposed = false;
  int _session = 0;
  int _failedRefreshes = 0;
  AppState() {
    restoreShop();
  }

  Json? get selectedShop => api.selectedShop;
  bool get hasShop => api.shopToken != null && api.selectedShop != null;
  List<Json> rows(String name) => (data?[name] as List? ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  bool can(String name) => (data?['permissions'] as List? ?? []).contains(name);
  Json get user => Map<String, dynamic>.from(data?['user'] ?? {});

  Future<void> restoreShop() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('kavora_shop_token');
      final id = prefs.getString('kavora_shop_id');
      final code = prefs.getString('kavora_shop_code');
      final name = prefs.getString('kavora_shop_name');
      final type = prefs.getString('kavora_shop_type');
      final apiBase = prefs.getString('kavora_api_base');
      // URL truyền khi chạy app phải thắng địa chỉ Wi-Fi cũ đã lưu. Nếu không,
      // máy từng chạy localhost sẽ luôn báo mất kết nối dù đã truyền API_URL mới.
      if (!Api.hasConfiguredBase && apiBase != null && apiBase.isNotEmpty) {
        api.base = apiBase;
      }
      if (token != null && id != null && code != null && name != null) {
        api.shopToken = token;
        api.selectedShop = {'id': id, 'code': code, 'name': name, 'type': type ?? 'other'};
      }
    } catch (_) {
      // Widget test hoặc thiết bị chưa sẵn sàng vẫn mở được màn đăng nhập.
    } finally {
      initialized = true;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _rememberShop() async {
    final shop = api.selectedShop;
    final token = api.shopToken;
    if (shop == null || token == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kavora_shop_token', token);
    await prefs.setString('kavora_shop_id', shop['id'].toString());
    await prefs.setString('kavora_shop_code', shop['code'].toString());
    await prefs.setString('kavora_shop_name', shop['name'].toString());
    await prefs.setString('kavora_shop_type', shop['type'].toString());
  }

  Future<void> selectShop(String code, String password) async {
    await api.loginShop(code, password);
    await _rememberShop();
    adminLogin = false;
    notifyListeners();
  }

  Future<void> setApiBase(String value) async {
    final next = value.trim().replaceAll(RegExp(r'/+$'), '');
    await api.checkServer(next);
    if (next != api.base) await forgetShop();
    api.base = next;
    _failedRefreshes = 0;
    online = true;
    error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kavora_api_base', api.base);
    notifyListeners();
  }

  Future<void> registerNewShop(Json form) async {
    await api.registerShop(form);
    await _rememberShop();
    adminLogin = false;
    notifyListeners();
  }

  Future<void> loginAdmin(String username, String password) async {
    await api.adminLogin(username, password);
    adminLogin = false;
    await _enter();
  }

  void showAdminLogin() {
    adminLogin = true;
    notifyListeners();
  }

  void closeAdminLogin() {
    adminLogin = false;
    notifyListeners();
  }

  Future<void> forgetShop() async {
    await PushNotifications.detach(api);
    clear();
    api.shopToken = null;
    api.selectedShop = null;
    adminLogin = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('kavora_shop_token');
    await prefs.remove('kavora_shop_id');
    await prefs.remove('kavora_shop_code');
    await prefs.remove('kavora_shop_name');
    await prefs.remove('kavora_shop_type');
    if (!_disposed) notifyListeners();
  }

  Future<void> login(String username, String password) async {
    await api.login(username, password);
    await _enter();
  }

  Future<void> register(String name, String username, String password) async {
    await api.register(name, username, password);
    await _enter();
  }

  Future<void> createShop(String name, String type, String password) async {
    if (busy) throw const ApiException('Đang xử lý thao tác trước.');
    busy = true;
    notifyListeners();
    try {
      await api.createShop(name, type, password);
      data = await api.bootstrap();
      updatedAt = DateTime.now();
      error = null;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> updateShop(String name, String type, String password, [String? newPassword]) async {
    if (busy) throw const ApiException('Đang xử lý thao tác trước.');
    busy = true;
    notifyListeners();
    try {
      await api.updateShop(name, type, password, newPassword);
      await _rememberShop();
      data = await api.bootstrap();
      updatedAt = DateTime.now();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _enter() async {
    _session++;
    data = await _bootstrapWithRetry();
    error = null;
    online = true;
    _failedRefreshes = 0;
    updatedAt = DateTime.now();
    _connect();
    // Đăng ký mã nhận thông báo sau khi biết nhân viên đang ở gian hàng nào.
    PushNotifications.attach(api);
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
    notifyListeners();
  }

  Future<Json> _bootstrapWithRetry() async {
    try {
      return await api.bootstrap();
    } on ApiException catch (error) {
      // Không thử lại lỗi đăng nhập/kiểm tra dữ liệu. Chỉ bù cho mạng chập chờn
      // hoặc lần Render vừa thức dậy.
      if (error.status > 0 && error.status < 500) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 900));
      return api.bootstrap();
    }
  }

  void _connect() {
    _events?.cancel();
    _reconnect?.cancel();
    void ended() {
      live = false;
      if (!_disposed) notifyListeners();
      if (data != null && !_disposed) {
        _reconnect = Timer(const Duration(seconds: 4), _connect);
      }
    }

    _events = api.events().listen(
      (revision) {
        live = true;
        if (revision != data?['revision']) refresh();
        if (!_disposed) notifyListeners();
      },
      onError: (_) => ended(),
      onDone: ended,
    );
  }

  Future<void> refresh() async {
    if (_refreshing || data == null || _disposed) return;
    final session = _session;
    _refreshing = true;
    try {
      final next = await _bootstrapWithRetry();
      if (session != _session || _disposed) return;
      data = next;
      online = true;
      _failedRefreshes = 0;
      updatedAt = DateTime.now();
      error = null;
    } on ApiException catch (e) {
      if (session != _session || _disposed) return;
      if (e.status == 401) {
        clear();
        return;
      }
      _failedRefreshes++;
      // Một lượt polling rớt không có nghĩa thiết bị đã offline. Chỉ báo sau
      // hai lượt lỗi liên tiếp để trạng thái không chớp liên tục.
      if (_failedRefreshes >= 2) {
        online = false;
        error = e.message;
      }
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<dynamic> mutate(String name, Json body) async {
    if (busy) throw const ApiException('Đang xử lý thao tác trước.');
    busy = true;
    notifyListeners();
    try {
      final result = await api.command(name, body);
      await refresh();
      return result;
    } on ApiException catch (e) {
      if (e.status == 0 || e.status >= 500) {
        online = false;
        error = e.message;
      }
      rethrow;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> logout() async {
    try {
      await PushNotifications.detach(api);
      await api.logout();
    } finally {
      clear();
    }
  }

  void clear() {
    _session++;
    _poll?.cancel();
    _reconnect?.cancel();
    _events?.cancel();
    _events = null;
    data = null;
    api.token = null;
    live = false;
    _failedRefreshes = 0;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _poll?.cancel();
    _reconnect?.cancel();
    _events?.cancel();
    api.dispose();
    super.dispose();
  }
}
