import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Nơi lưu phiên đăng nhập (cặp token) dưới dạng một chuỗi JSON duy nhất.
///
/// Tách thành interface để test có thể thay bằng bộ nhớ tạm thay vì
/// Keystore/Keychain thật.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  static const _key = 'ueh_student_tokens_v1';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Dùng cho test: lưu trong RAM.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.value]);
  String? value;
  int writes = 0, clears = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    writes++;
    this.value = value;
  }

  @override
  Future<void> clear() async {
    clears++;
    value = null;
  }
}
