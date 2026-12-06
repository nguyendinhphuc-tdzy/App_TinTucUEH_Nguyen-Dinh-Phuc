import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/ueh_models.dart';
import 'token_store.dart';

class UehApiException implements Exception {
  UehApiException(this.message, {required this.status, this.fields = const {}});

  final String message;

  /// Mã HTTP; 0 khi lỗi mạng/timeout (chưa có phản hồi từ server).
  final int status;

  /// Tên các trường bị server báo lỗi trong `errors` (nếu có).
  final Set<String> fields;

  /// Server từ chối điểm danh vì đợt này yêu cầu vị trí GPS.
  ///
  /// Không có API xem cấu hình đợt, nên app chỉ biết điều này qua lỗi 400.
  /// Kiểm tra cả tên trường lẫn nội dung thông báo để không phụ thuộc
  /// vào đúng một câu chữ của server.
  bool get requiresLocation {
    if (status != 400) return false;
    if (fields.contains('latitude') || fields.contains('longitude')) return true;
    final text = message.toLowerCase();
    return text.contains('latitude') ||
        text.contains('longitude') ||
        text.contains('vị trí') ||
        text.contains('tọa độ') ||
        text.contains('toạ độ') ||
        text.contains('gps');
  }

  @override
  String toString() => message;
}

class SessionExpiredException extends UehApiException {
  SessionExpiredException([
    super.message = 'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.',
  ]) : super(status: 401);
}

class _Tokens {
  const _Tokens(this.access, this.refresh, this.expiresAt);

  final String access, refresh;
  final DateTime? expiresAt;

  bool get expiresSoon =>
      expiresAt != null &&
      DateTime.now().isAfter(expiresAt!.subtract(const Duration(seconds: 20)));

  /// Phản hồi của `/api/login` và `/api/refresh-token`.
  factory _Tokens.fromResponse(Map<String, dynamic> json) {
    final access = json['token'];
    final refresh = json['refresh_token'];
    if (access is! String || access.isEmpty || refresh is! String || refresh.isEmpty) {
      throw UehApiException('Server không trả về đủ token.', status: 500);
    }
    final seconds = int.tryParse('${json['expires_in'] ?? ''}');
    return _Tokens(
      access,
      refresh,
      seconds == null ? null : DateTime.now().add(Duration(seconds: seconds)),
    );
  }

  /// Dữ liệu đã lưu trong bộ nhớ an toàn.
  factory _Tokens.decode(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final access = json['token'], refresh = json['refresh_token'];
    if (access is! String || access.isEmpty || refresh is! String || refresh.isEmpty) {
      throw const FormatException('Phiên lưu không hợp lệ.');
    }
    return _Tokens(access, refresh, DateTime.tryParse('${json['expires_at'] ?? ''}'));
  }

  String encode() => jsonEncode({
        'token': access,
        'refresh_token': refresh,
        if (expiresAt != null) 'expires_at': expiresAt!.toIso8601String(),
      });
}

/// Client cho Student App API.
///
/// Quy tắc phiên đăng nhập:
/// * Cặp token luôn được ghi/xoá cùng nhau, mật khẩu không bao giờ được lưu.
/// * Refresh token chỉ dùng được một lần: xoá cặp cũ khỏi bộ nhớ **trước khi**
///   gửi refresh để app bị tắt giữa chừng cũng không gửi lại token đã dùng.
/// * Nhiều request cùng gặp 401 chỉ tạo ra một lần refresh.
/// * Mỗi request được thử lại tối đa một lần sau refresh.
/// * Refresh thất bại vì bất kỳ lý do gì (kể cả mất mạng/timeout) thì xoá phiên
///   và yêu cầu đăng nhập lại, vì không biết server đã thu hồi token cũ chưa.
/// * Đăng xuất/đăng nhập tăng `_generation`, nên kết quả refresh về muộn
///   không thể khôi phục một phiên đã đăng xuất.
class UehApi {
  UehApi({
    http.Client? client,
    TokenStore? store,
    Uri? baseUrl,
    this.timeout = const Duration(seconds: 25),
  })  : _client = client ?? http.Client(),
        _store = store ?? SecureTokenStore(),
        baseUrl = baseUrl ?? Uri.parse(defaultBaseUrl) {
    if (this.baseUrl.scheme != 'https' || !this.baseUrl.hasAuthority) {
      throw ArgumentError('UEH_API_URL phải là địa chỉ HTTPS.');
    }
  }

  static final UehApi instance = UehApi();

  /// Đổi máy chủ khi chạy: `flutter run --dart-define=UEH_API_URL=https://...`
  static const defaultBaseUrl = String.fromEnvironment(
    'UEH_API_URL',
    defaultValue: 'https://api.ngoisaoviet.info',
  );

  final Uri baseUrl;
  final Duration timeout;
  final http.Client _client;
  final TokenStore _store;

  _Tokens? _tokens;
  Future<void>? _restoring;
  Future<void>? _refreshing;
  Future<void> _storageQueue = Future.value();
  int _generation = 0;

  /// Gọi khi phiên bị server từ chối và đã bị xoá khỏi thiết bị.
  void Function()? onSessionExpired;

  // ---------------------------------------------------------------- phiên

  Future<bool> hasSession() async {
    await _ensureRestored();
    return _tokens != null;
  }

  Future<void> _ensureRestored() => _restoring ??= _restore();

  Future<void> _restore() async {
    final generation = _generation;
    String? raw;
    try {
      raw = await _store.read();
    } catch (_) {
      // Keystore hỏng (vd. sau khi khôi phục máy): bỏ phiên, đăng nhập lại.
      await _discardBrokenSession();
      return;
    }
    if (raw == null || generation != _generation) return;
    try {
      _tokens = _Tokens.decode(raw);
    } catch (_) {
      await _discardBrokenSession();
    }
  }

  Future<void> _discardBrokenSession() async {
    try {
      await logout();
    } catch (_) {
      // Không xoá được thì vẫn coi như chưa đăng nhập; lần đăng nhập sau ghi đè.
    }
  }

  /// Ghi/xoá bộ nhớ tuần tự, để thao tác về muộn không ghi đè thao tác mới hơn.
  Future<void> _persist(Future<void> Function() operation) {
    final result = _storageQueue.then((_) => operation());
    _storageQueue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> login(String mssv, String password) async {
    final generation = ++_generation;
    _restoring ??= Future.value();
    final response = await _send(
      'POST',
      '/api/login',
      body: {'mssv': mssv.trim(), 'mat_khau': password},
    );
    final tokens = _Tokens.fromResponse(_asMap(_decode(response, isLogin: true)));
    if (generation != _generation) return;
    await _persist(() => _store.write(tokens.encode()));
    if (generation == _generation) _tokens = tokens;
  }

  Future<void> logout() async {
    ++_generation;
    _tokens = null;
    _restoring = Future.value();
    await _persist(_store.clear);
  }

  Future<void> _expire(int generation) async {
    if (generation != _generation) return;
    await logout();
    onSessionExpired?.call();
  }

  Future<void> _refreshOnce(int generation) async {
    final pending = _refreshing ??= _refresh(generation);
    try {
      await pending;
    } finally {
      if (identical(_refreshing, pending)) _refreshing = null;
    }
  }

  Future<void> _refresh(int generation) async {
    final tokens = _tokens;
    if (tokens == null) throw SessionExpiredException();
    try {
      await _persist(_store.clear);
      if (generation != _generation) throw SessionExpiredException();
      final response = await _send(
        'POST',
        '/api/refresh-token',
        body: {'refresh_token': tokens.refresh},
      );
      final replacement = _Tokens.fromResponse(_asMap(_decode(response)));
      if (generation != _generation) throw SessionExpiredException();
      await _persist(() => _store.write(replacement.encode()));
      if (generation == _generation) _tokens = replacement;
    } catch (_) {
      await _expire(generation);
      throw SessionExpiredException(
        'Phiên đăng nhập đã hết hạn hoặc bị gián đoạn. Vui lòng đăng nhập lại.',
      );
    }
  }

  // -------------------------------------------------------------- request

  Future<dynamic> _authorized(String method, String path, {Map<String, dynamic>? body}) async {
    await _ensureRestored();
    final generation = _generation;
    var tokens = _tokens;
    if (tokens == null) throw SessionExpiredException('Vui lòng đăng nhập để tiếp tục.');

    if (tokens.expiresSoon) {
      await _refreshOnce(generation);
      tokens = _tokens;
      if (generation != _generation || tokens == null) throw SessionExpiredException();
    }

    var response = await _send(method, path, body: body, token: tokens.access);
    if (generation != _generation) throw SessionExpiredException();

    if (response.statusCode == 401) {
      // Nếu request khác đã refresh xong thì dùng luôn token mới,
      // không gửi lại refresh token đã bị dùng.
      if (_tokens?.access == tokens.access) await _refreshOnce(generation);
      final fresh = _tokens;
      if (generation != _generation || fresh == null) throw SessionExpiredException();
      response = await _send(method, path, body: body, token: fresh.access);
      if (generation != _generation) throw SessionExpiredException();
      if (response.statusCode == 401) {
        await _expire(generation);
        throw SessionExpiredException();
      }
    }
    return _decode(response);
  }

  Future<dynamic> _public(String path) async => _decode(await _send('GET', path));

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    try {
      final request = http.Request(method, baseUrl.resolve(path))
        ..followRedirects = false
        ..headers.addAll({
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        });
      if (body != null) request.body = jsonEncode(body);
      return await (() async => http.Response.fromStream(await _client.send(request)))()
          .timeout(timeout);
    } on TimeoutException {
      throw UehApiException(
        'Kết nối quá thời gian chờ. Vui lòng kiểm tra mạng và thử lại.',
        status: 0,
      );
    } on http.ClientException {
      throw UehApiException('Không thể kết nối máy chủ. Vui lòng kiểm tra mạng.', status: 0);
    } on UehApiException {
      rethrow;
    } on Exception {
      // SocketException/HandshakeException... tuỳ nền tảng.
      throw UehApiException('Không thể kết nối máy chủ. Vui lòng kiểm tra mạng.', status: 0);
    }
  }

  dynamic _decode(http.Response response, {bool isLogin = false}) {
    dynamic parsed;
    try {
      parsed = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      parsed = null; // 401 rỗng hoặc trang lỗi HTML của gateway.
    }
    final code = response.statusCode;
    if (code >= 200 && code < 300) {
      if (parsed == null) {
        throw UehApiException('Máy chủ trả về dữ liệu không hợp lệ.', status: code);
      }
      return parsed;
    }

    var fields = <String>{};
    String? message;
    if (parsed is Map) {
      final serverMessage = parsed['message']?.toString().trim();
      if (serverMessage != null && serverMessage.isNotEmpty) message = serverMessage;
      final errors = parsed['errors'];
      if (errors is Map) {
        fields = errors.keys.map((k) => '$k').toSet();
        final first = errors.isEmpty ? null : errors.values.first;
        message ??= first is List && first.isNotEmpty
            ? first.first.toString()
            : 'Dữ liệu chưa hợp lệ. Vui lòng kiểm tra các trường đã nhập.';
      }
    }
    message ??= code == 401 && isLogin
        ? 'MSSV hoặc mật khẩu không đúng.'
        : 'Máy chủ chưa xử lý được yêu cầu (HTTP $code). Vui lòng thử lại.';
    throw UehApiException(message, status: code, fields: fields);
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    throw UehApiException('Cấu trúc phản hồi API không hợp lệ.', status: 500);
  }

  static List<Map<String, dynamic>> _asList(dynamic value) {
    if (value is List) return value.map(_asMap).toList();
    throw UehApiException('Cấu trúc phản hồi API không hợp lệ.', status: 500);
  }

  // ------------------------------------------------------------- endpoint

  Future<StudentInfo> getStudent() async {
    final json = _asMap(await _authorized('GET', '/api/student-info'));
    if ('${json['mssv'] ?? ''}'.trim().isEmpty) {
      throw UehApiException('Thông tin sinh viên trả về chưa đầy đủ.', status: 500);
    }
    return StudentInfo.fromJson(json);
  }

  Future<List<MenuNavItem>> getMenu() async =>
      _asList(await _authorized('GET', '/api/menu')).map(MenuNavItem.fromMap).toList();

  Future<List<NewsArticle>> featuredNews() async =>
      _asList(await _public('/api/news/featured')).map(NewsArticle.fromJson).toList();

  Future<NewsPage> categoryNews(int category, {int limit = 20, int offset = 0}) async =>
      NewsPage.fromJson(_asMap(await _public(
          '/api/news?cat_uid=$category&limit=$limit&offset=$offset')));

  Future<NewsArticle> newsDetail(int uid) async =>
      NewsArticle.fromJson(_asMap(await _public('/api/news/$uid')));

  Future<AttendanceResult> attendance(String code, {double? latitude, double? longitude}) async {
    final body = <String, dynamic>{
      'code': code.trim().toUpperCase(),
      if (latitude != null && longitude != null) ...{
        'latitude': latitude,
        'longitude': longitude,
      },
    };
    return AttendanceResult.fromJson(_asMap(await _authorized('POST', '/api/attendance', body: body)));
  }

  void close() {
    ++_generation;
    _client.close();
  }
}
