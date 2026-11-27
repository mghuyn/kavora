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
  Timer? _refreshDebounce;
  int? _pendingRevision;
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
      // Không dùng địa chỉ máy chủ do người dùng nhập ở các phiên bản cũ.
      // Chỉ khôi phục phiên nếu máy chủ không thay đổi.
      final previousBase = prefs.getString('kavora_session_api') ?? prefs.getString('kavora_api_base');
      await prefs.remove('kavora_api_base');
      if (previousBase != null && previousBase.replaceAll(RegExp(r'/+$'), '') != api.base) {
        for (final key in ['token', 'id', 'code', 'name', 'type', 'logo', 'banner', 'description', 'color']) {
          await prefs.remove('kavora_shop_$key');
        }
        return;
      }
      if (token != null && id != null && code != null && name != null) {
        api.shopToken = token;
        api.selectedShop = {'id': id, 'code': code, 'name': name, 'type': type ?? 'other', 'logoUrl': prefs.getString('kavora_shop_logo') ?? '', 'bannerUrl': prefs.getString('kavora_shop_banner') ?? '', 'description': prefs.getString('kavora_shop_description') ?? '', 'brandColor': prefs.getString('kavora_shop_color') ?? '#28634F'};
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
    await prefs.setString('kavora_session_api', api.base);
    await prefs.setString('kavora_shop_token', token);
    await prefs.setString('kavora_shop_id', shop['id'].toString());
    await prefs.setString('kavora_shop_code', shop['code'].toString());
    await prefs.setString('kavora_shop_name', shop['name'].toString());
    await prefs.setString('kavora_shop_type', shop['type'].toString());
    await prefs.setString('kavora_shop_logo', shop['logoUrl']?.toString() ?? '');
    await prefs.setString('kavora_shop_banner', shop['bannerUrl']?.toString() ?? '');
    await prefs.setString('kavora_shop_description', shop['description']?.toString() ?? '');
    await prefs.setString('kavora_shop_color', shop['brandColor']?.toString() ?? '#28634F');
  }

  Future<void> selectShop(String code, String password) async {
    await api.loginShop(code, password);
    await _rememberShop();
    adminLogin = false;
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
    for (final key in ['logo', 'banner', 'description', 'color']) {
      await prefs.remove('kavora_shop_$key');
    }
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

  Future<void> updateShop(String name, String type, Json profile) => _saveShop(() => api.updateShop(name, type, profile));

  Future<void> changeShopPassword(String currentPassword, String newPassword) => _saveShop(() => api.changeShopPassword(currentPassword, newPassword));

  Future<void> _saveShop(Future<Json> Function() action) async {
    if (busy) throw const ApiException('Đang xử lý thao tác trước.');
    busy = true;
    notifyListeners();
    try {
      await action();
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
    await _syncShopProfile();
    error = null;
    online = true;
    _failedRefreshes = 0;
    updatedAt = DateTime.now();
    _connect();
    // Đăng ký mã nhận thông báo sau khi biết nhân viên đang ở gian hàng nào.
    PushNotifications.attach(api, shopId: data?['shop']?['id']?.toString());
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
    notifyListeners();
  }

  Future<void> _syncShopProfile() async {
    final shop = data?['shop'];
    final previous = api.selectedShop;
    if (shop is! Map || previous == null || previous['id'] != shop['id']) return;
    final changed = ['name', 'type', 'logoUrl', 'bannerUrl', 'description', 'brandColor'].any((key) => previous[key] != shop[key]);
    api.selectedShop = Map<String, dynamic>.from(shop);
    if (changed) {
      try { await _rememberShop(); } catch (_) { /* Cache is optional. */ }
    }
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

  void _scheduleLiveRefresh(int revision) {
    if (_disposed || data == null || revision == data?['revision']) return;
    _pendingRevision = revision;
    if (_refreshing || _refreshDebounce?.isActive == true) return;
    _refreshDebounce = Timer(const Duration(milliseconds: 120), () {
      _refreshDebounce = null;
      if (_disposed || data == null || _refreshing) return;
      final pending = _pendingRevision;
      _pendingRevision = null;
      if (pending != null && pending != data?['revision']) unawaited(refresh());
    });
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
        if (_disposed || data == null) return;
        final changed = !live;
        live = true;
        _scheduleLiveRefresh(revision);
        if (changed) notifyListeners();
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
      await _syncShopProfile();
      online = true;
      _failedRefreshes = 0;
      updatedAt = DateTime.now();
      error = null;
    } on ApiException catch (e) {
      if (session != _session || _disposed) return;
      if (e.status == 401) {
        await PushNotifications.detach(api);
        if (session != _session || _disposed) return;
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
      if (session == _session && !_disposed) {
        final pending = _pendingRevision;
        _pendingRevision = null;
        if (pending != null && pending != data?['revision']) _scheduleLiveRefresh(pending);
        notifyListeners();
      }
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
    _refreshDebounce?.cancel();
    _pendingRevision = null;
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
    _refreshDebounce?.cancel();
    _pendingRevision = null;
    _events?.cancel();
    api.dispose();
    super.dispose();
  }
}
