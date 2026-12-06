import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/services/attendance_location.dart';
import 'package:flutter_application_1/services/token_store.dart';
import 'package:flutter_application_1/services/ueh_api.dart';
import 'package:flutter_application_1/widgets/attendance_screen.dart';
import 'package:flutter_application_1/widgets/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object? body, [int status = 200]) => http.Response.bytes(
      utf8.encode(body == null ? '' : jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

UehApi fakeApi(Future<http.Response> Function(http.Request) handler, {String? session}) => UehApi(
      client: MockClient(handler),
      store: MemoryTokenStore(session),
      baseUrl: Uri.parse('https://api.test'),
    );

class FakeLocation extends AttendanceLocation {
  FakeLocation({this.deny = false});
  final bool deny;
  int calls = 0;

  @override
  Future<({double latitude, double longitude})> current() async {
    calls++;
    if (deny) throw UehApiException('Cần quyền vị trí để điểm danh đợt này.', status: 0);
    return (latitude: 10.76, longitude: 106.69);
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  const session = '{"token":"A1","refresh_token":"R1"}';

  group('Đăng nhập', () {
    testWidgets('Bỏ trống thì báo lỗi và không gọi API', (tester) async {
      var calls = 0;
      final api = fakeApi((_) async {
        calls++;
        return jsonResponse({});
      });
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginForm(login: api.login, onLoggedIn: () {}))));

      await tapVisible(tester, find.text('ĐĂNG NHẬP'));
      await tester.pump();

      expect(find.text('Vui lòng nhập mã số sinh viên.'), findsOneWidget);
      expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('Hiện/ẩn mật khẩu', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginForm(login: fakeApi((_) async => jsonResponse({})).login, onLoggedIn: () {}))));
      expect(find.byTooltip('Hiện mật khẩu'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Hiện mật khẩu'));
      await tester.pump();
      expect(find.byTooltip('Ẩn mật khẩu'), findsOneWidget);
    });

    testWidgets('Sai mật khẩu hiện thông báo của server ngay dưới ô nhập', (tester) async {
      final api = fakeApi((_) async => jsonResponse({'message': 'Sai mật khẩu.'}, 401));
      var loggedIn = false;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginForm(login: api.login, onLoggedIn: () => loggedIn = true))));

      await tester.enterText(find.byType(TextFormField).first, '31221020001');
      await tester.enterText(find.byType(TextFormField).last, 'sai');
      await tapVisible(tester, find.text('ĐĂNG NHẬP'));
      await tester.pumpAndSettle();

      expect(find.text('Sai mật khẩu.'), findsOneWidget);
      expect(loggedIn, isFalse);
    });

    testWidgets('Đăng nhập đúng thì chuyển màn hình và xoá ô mật khẩu', (tester) async {
      final api = fakeApi((_) async => jsonResponse({'token': 'A1', 'refresh_token': 'R1'}));
      var loggedIn = false;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginForm(login: api.login, onLoggedIn: () => loggedIn = true))));

      await tester.enterText(find.byType(TextFormField).first, '31221020001');
      await tester.enterText(find.byType(TextFormField).last, 'dung');
      await tapVisible(tester, find.text('ĐĂNG NHẬP'));
      await tester.pumpAndSettle();

      expect(loggedIn, isTrue);
      expect(await api.hasSession(), isTrue);
      final password = tester.widget<EditableText>(find.byType(EditableText).last);
      expect(password.controller.text, isEmpty);
    });

    testWidgets('Các cách đăng nhập chưa có API báo chưa hỗ trợ', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LoginForm(login: fakeApi((_) async => jsonResponse({})).login, onLoggedIn: () {}))));
      await tapVisible(tester, find.text('ĐĂNG NHẬP BẰNG EMAIL UEH'));
      await tester.pump();
      expect(find.textContaining('chưa được hỗ trợ'), findsOneWidget);
    });
  });

  group('Điểm danh', () {
    testWidgets('Mã sai định dạng không gửi API', (tester) async {
      var calls = 0;
      final api = fakeApi((_) async {
        calls++;
        return jsonResponse({});
      }, session: session);
      await tester.pumpWidget(MaterialApp(home: AttendanceScreen(api: api)));

      await tester.enterText(find.byType(TextField), 'AB1');
      await tapVisible(tester, find.text('ĐIỂM DANH'));
      await tester.pump();

      expect(find.text('Mã điểm danh phải gồm đúng 6 chữ cái hoặc chữ số.'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('Đợt cần GPS: lấy vị trí rồi gửi lại kèm toạ độ, hiện giờ điểm danh', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      final api = fakeApi((r) async {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        bodies.add(body);
        if (!body.containsKey('latitude')) {
          return jsonResponse({'message': 'Đợt điểm danh này yêu cầu latitude, longitude.'}, 400);
        }
        return jsonResponse({
          'message': 'Điểm danh thành công',
          'sessionName': 'Lớp Mobile',
          'checkedInAt': '2026-10-01T15:54:16',
          'distanceMeters': 8.5,
        });
      }, session: session);
      final location = FakeLocation();
      await tester.pumpWidget(MaterialApp(home: AttendanceScreen(api: api, location: location)));

      await tester.enterText(find.byType(TextField), 'abc123');
      await tapVisible(tester, find.text('ĐIỂM DANH'));
      await tester.pumpAndSettle();

      expect(location.calls, 1);
      expect(bodies, hasLength(2));
      expect(bodies.last, {'code': 'ABC123', 'latitude': 10.76, 'longitude': 106.69});
      expect(find.text('Điểm danh thành công'), findsOneWidget);
      expect(find.text('Thời gian (giờ Việt Nam): 01/10/2026 15:54:16'), findsOneWidget);
      expect(find.text('Khoảng cách: 8.5 m'), findsOneWidget);
    });

    testWidgets('Từ chối quyền vị trí: báo lý do, không gửi lại điểm danh', (tester) async {
      var calls = 0;
      final api = fakeApi((_) async {
        calls++;
        return jsonResponse({'message': 'Đợt này yêu cầu vị trí.'}, 400);
      }, session: session);
      await tester.pumpWidget(MaterialApp(home: AttendanceScreen(api: api, location: FakeLocation(deny: true))));

      await tester.enterText(find.byType(TextField), 'ABC123');
      await tapVisible(tester, find.text('ĐIỂM DANH'));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text('Cần quyền vị trí để điểm danh đợt này.'), findsOneWidget);
    });

    testWidgets('Lỗi khác (sai mã) không xin GPS', (tester) async {
      final location = FakeLocation();
      final api = fakeApi((_) async => jsonResponse({'message': 'Mã điểm danh không đúng.'}, 400), session: session);
      await tester.pumpWidget(MaterialApp(home: AttendanceScreen(api: api, location: location)));

      await tester.enterText(find.byType(TextField), 'ABC123');
      await tapVisible(tester, find.text('ĐIỂM DANH'));
      await tester.pumpAndSettle();

      expect(location.calls, 0);
      expect(find.text('Mã điểm danh không đúng.'), findsOneWidget);
    });

    testWidgets('Quét mã điền vào ô nhập, chưa tự gửi', (tester) async {
      var calls = 0;
      final api = fakeApi((_) async {
        calls++;
        return jsonResponse({});
      }, session: session);
      await tester.pumpWidget(MaterialApp(
        home: AttendanceScreen(api: api, scanCode: (_) async => 'XYZ789'),
      ));

      await tapVisible(tester, find.text('Quét mã QR Code'));
      await tester.pump();

      expect(find.text('XYZ789'), findsOneWidget);
      expect(calls, 0);
    });
  });
}
