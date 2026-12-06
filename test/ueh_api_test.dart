import 'dart:async';
import 'dart:convert';

import 'package:flutter_application_1/services/token_store.dart';
import 'package:flutter_application_1/services/ueh_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object? body, [int status = 200]) => http.Response.bytes(
      utf8.encode(body == null ? '' : jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

const student = {
  'mssv': '31221020001',
  'hoVaTen': 'Nguyễn Văn A',
  'ngaySinh': '2004-05-06',
  'gioiTinh': true,
  'nienKhoa': 'K48',
  'noiSinh': 'TP.HCM',
  'heDaoTao': 'Đại học chính quy',
  'nienHoc': '2022-2026',
  'hinhDaiDien': '',
};

String session(String access, String refresh) =>
    jsonEncode({'token': access, 'refresh_token': refresh});

UehApi api(MockClient client, MemoryTokenStore store, {Duration? timeout}) => UehApi(
      client: client,
      store: store,
      baseUrl: Uri.parse('https://api.test'),
      timeout: timeout ?? const Duration(seconds: 5),
    );

void main() {
  test('Login lưu cặp token, không lưu mật khẩu, gửi Bearer khi gọi API', () async {
    final store = MemoryTokenStore();
    final requests = <http.Request>[];
    final client = MockClient((r) async {
      requests.add(r);
      if (r.url.path == '/api/login') {
        expect(jsonDecode(r.body), {'mssv': '31221020001', 'mat_khau': 'secret'});
        return jsonResponse({'token': 'A1', 'refresh_token': 'R1', 'expires_in': 3600});
      }
      expect(r.headers['Authorization'], 'Bearer A1');
      return jsonResponse(student);
    });
    final ueh = api(client, store);

    await ueh.login(' 31221020001 ', 'secret');
    final info = await ueh.getStudent();

    expect(info.name, 'Nguyễn Văn A');
    expect(info.birthDateText, '06/05/2004');
    expect(store.value, isNot(contains('secret')));
    expect(jsonDecode(store.value!)['refresh_token'], 'R1');
    expect(await ueh.hasSession(), isTrue);
  });

  test('Khôi phục phiên đã lưu khi mở lại app', () async {
    final store = MemoryTokenStore(session('A1', 'R1'));
    final client = MockClient((r) async {
      expect(r.headers['Authorization'], 'Bearer A1');
      return jsonResponse(student);
    });
    final ueh = api(client, store);
    expect(await ueh.hasSession(), isTrue);
    expect((await ueh.getStudent()).mssv, '31221020001');
  });

  test('Phiên lưu bị hỏng thì bị xoá', () async {
    final store = MemoryTokenStore('{không phải json');
    final ueh = api(MockClient((_) async => jsonResponse(student)), store);
    expect(await ueh.hasSession(), isFalse);
    expect(store.value, isNull);
  });

  test('Nhiều request cùng gặp 401 chỉ refresh một lần rồi gọi lại bằng token mới', () async {
    final store = MemoryTokenStore(session('OLD', 'R1'));
    var refreshCalls = 0;
    final client = MockClient((r) async {
      if (r.url.path == '/api/refresh-token') {
        refreshCalls++;
        expect(jsonDecode(r.body), {'refresh_token': 'R1'});
        // Cặp cũ phải được xoá khỏi bộ nhớ trước khi refresh token bị dùng.
        expect(store.value, isNull);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return jsonResponse({'token': 'NEW', 'refresh_token': 'R2'});
      }
      return r.headers['Authorization'] == 'Bearer NEW' ? jsonResponse(student) : jsonResponse(null, 401);
    });
    final ueh = api(client, store);

    final results = await Future.wait([ueh.getStudent(), ueh.getStudent(), ueh.getStudent()]);

    expect(results, hasLength(3));
    expect(refreshCalls, 1);
    expect(jsonDecode(store.value!), {'token': 'NEW', 'refresh_token': 'R2'});
  });

  test('Vẫn 401 sau khi refresh thì không lặp vô hạn, xoá phiên', () async {
    final store = MemoryTokenStore(session('A1', 'R1'));
    var calls = 0, refreshCalls = 0;
    var expiredCallback = 0;
    final client = MockClient((r) async {
      calls++;
      if (r.url.path == '/api/refresh-token') {
        refreshCalls++;
        return jsonResponse({'token': 'A2', 'refresh_token': 'R2'});
      }
      return jsonResponse(null, 401);
    });
    final ueh = api(client, store)..onSessionExpired = () => expiredCallback++;

    await expectLater(ueh.getStudent(), throwsA(isA<SessionExpiredException>()));
    expect(refreshCalls, 1);
    expect(calls, 3); // request, refresh, retry một lần
    expect(store.value, isNull);
    expect(await ueh.hasSession(), isFalse);
    expect(expiredCallback, 1);
  });

  test('Refresh lỗi mạng thì bắt đăng nhập lại, không gửi lại refresh token cũ', () async {
    final store = MemoryTokenStore(session('A1', 'R1'));
    var refreshCalls = 0;
    final client = MockClient((r) async {
      if (r.url.path == '/api/refresh-token') {
        refreshCalls++;
        throw http.ClientException('mất mạng');
      }
      return jsonResponse(null, 401);
    });
    final ueh = api(client, store);

    await expectLater(ueh.getStudent(), throwsA(isA<SessionExpiredException>()));
    await expectLater(ueh.getStudent(), throwsA(isA<SessionExpiredException>()));
    expect(refreshCalls, 1);
    expect(store.value, isNull);
  });

  test('Đăng xuất trong lúc đang refresh không làm phiên sống lại', () async {
    final store = MemoryTokenStore(session('A1', 'R1'));
    final refreshStarted = Completer<void>();
    final releaseRefresh = Completer<void>();
    final client = MockClient((r) async {
      if (r.url.path == '/api/refresh-token') {
        refreshStarted.complete();
        await releaseRefresh.future;
        return jsonResponse({'token': 'A2', 'refresh_token': 'R2'});
      }
      return jsonResponse(null, 401);
    });
    final ueh = api(client, store);

    final pending = ueh.getStudent();
    await refreshStarted.future;
    await ueh.logout();
    releaseRefresh.complete();

    await expectLater(pending, throwsA(isA<SessionExpiredException>()));
    expect(await ueh.hasSession(), isFalse);
    expect(store.value, isNull);
  });

  test('Sai mật khẩu: hiện thông báo, không tạo phiên', () async {
    final store = MemoryTokenStore();
    final ueh = api(MockClient((_) async => jsonResponse(null, 401)), store);
    await expectLater(
      ueh.login('1', 'x'),
      throwsA(isA<UehApiException>().having((e) => e.message, 'message', 'MSSV hoặc mật khẩu không đúng.')),
    );
    expect(store.value, isNull);
    expect(await ueh.hasSession(), isFalse);
  });

  test('Lỗi validation lấy câu đầu tiên trong errors', () async {
    final ueh = api(
      MockClient((_) async => jsonResponse({
            'errors': {
              'mssv': ['MSSV không được để trống.'],
            },
          }, 422)),
      MemoryTokenStore(),
    );
    await expectLater(
      ueh.login('', 'x'),
      throwsA(isA<UehApiException>()
          .having((e) => e.message, 'message', 'MSSV không được để trống.')
          .having((e) => e.fields, 'fields', {'mssv'})),
    );
  });

  test('Điểm danh: chuẩn hoá mã, gửi toạ độ, giữ thông báo nghiệp vụ của server', () async {
    final bodies = <Map<String, dynamic>>[];
    final client = MockClient((r) async {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      bodies.add(body);
      if (body['code'] == 'DUP123') return jsonResponse({'message': 'Bạn đã điểm danh đợt này.'}, 409);
      return jsonResponse({
        'message': 'Điểm danh thành công',
        'sessionName': 'Lớp Mobile',
        'checkInNumber': 1,
        'checkedInAt': '2026-10-01T15:54:16',
        'distanceMeters': 12.34,
      });
    });
    final ueh = api(client, MemoryTokenStore(session('A1', 'R1')));

    final result = await ueh.attendance(' abc123 ', latitude: 10.7, longitude: 106.6);
    expect(bodies.single, {'code': 'ABC123', 'latitude': 10.7, 'longitude': 106.6});
    expect(result.checkedInAtText, '01/10/2026 15:54:16');

    await expectLater(
      ueh.attendance('dup123'),
      throwsA(isA<UehApiException>()
          .having((e) => e.status, 'status', 409)
          .having((e) => e.message, 'message', 'Bạn đã điểm danh đợt này.')),
    );
    expect(bodies.last.containsKey('latitude'), isFalse);
  });

  test('Hết thời gian chờ thì báo lỗi dễ hiểu', () async {
    final client = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return jsonResponse([]);
    });
    final ueh = api(client, MemoryTokenStore(), timeout: const Duration(milliseconds: 30));
    await expectLater(
      ueh.featuredNews(),
      throwsA(isA<UehApiException>()
          .having((e) => e.status, 'status', 0)
          .having((e) => e.message, 'message', contains('quá thời gian chờ'))),
    );
  });

  test('Chưa đăng nhập thì API cần xác thực không gửi request', () async {
    var calls = 0;
    final ueh = api(MockClient((_) async {
      calls++;
      return jsonResponse(student);
    }), MemoryTokenStore());
    await expectLater(ueh.getStudent(), throwsA(isA<SessionExpiredException>()));
    expect(calls, 0);
  });

  test('Chỉ chấp nhận địa chỉ API HTTPS', () {
    expect(() => UehApi(baseUrl: Uri.parse('http://api.test'), store: MemoryTokenStore()), throwsArgumentError);
  });

  group('Nhận biết đợt điểm danh cần GPS', () {
    test('qua tên trường trong errors', () {
      expect(UehApiException('Thiếu dữ liệu', status: 400, fields: {'latitude'}).requiresLocation, isTrue);
    });
    test('qua nội dung thông báo', () {
      expect(UehApiException('Đợt này yêu cầu latitude, longitude', status: 400).requiresLocation, isTrue);
      expect(UehApiException('Vui lòng gửi vị trí hiện tại', status: 400).requiresLocation, isTrue);
    });
    test('không nhầm với lỗi khác', () {
      expect(UehApiException('Mã điểm danh không đúng', status: 400).requiresLocation, isFalse);
      expect(UehApiException('Ngoài phạm vi vị trí cho phép', status: 403).requiresLocation, isFalse);
    });
  });
}
