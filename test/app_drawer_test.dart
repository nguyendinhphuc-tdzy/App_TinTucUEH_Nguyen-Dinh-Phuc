import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/ueh_models.dart';
import 'package:flutter_application_1/services/menu_cache.dart';
import 'package:flutter_application_1/widgets/account_screen.dart';
import 'package:flutter_application_1/widgets/app_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

Future<void> openDrawer(WidgetTester tester, AppDrawer drawer) async {
  final key = GlobalKey<ScaffoldState>();
  await tester.pumpWidget(MaterialApp(home: Scaffold(key: key, drawer: drawer, body: const SizedBox())));
  key.currentState!.openDrawer();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Không có mạng vẫn hiện menu mặc định và cho thử lại', (tester) async {
    var remoteCalls = 0;
    await openDrawer(
      tester,
      AppDrawer(
        loadCached: () async => MenuCache.defaultMenu,
        loadRemote: () async {
          remoteCalls++;
          throw Exception('offline');
        },
      ),
    );

    expect(find.text('Tin tức UEH'), findsOneWidget);
    expect(find.text('Thời khóa biểu'), findsOneWidget);
    expect(find.textContaining('Đang dùng menu đã lưu'), findsOneWidget);
    expect(remoteCalls, 1);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(remoteCalls, 2);
  });

  testWidgets('Menu từ API thay thế menu đã lưu', (tester) async {
    await openDrawer(
      tester,
      AppDrawer(
        loadCached: () async => MenuCache.defaultMenu,
        loadRemote: () async => const [
          MenuNavItem(id: 99, iconName: 'coins', name: 'Mục từ API', url: '', ordering: 1),
        ],
      ),
    );
    expect(find.text('Mục từ API'), findsOneWidget);
    expect(find.text('Tin tức UEH'), findsNothing);
  });

  testWidgets('Mục chưa có liên kết báo chưa khả dụng', (tester) async {
    await openDrawer(
      tester,
      AppDrawer(loadCached: () async => MenuCache.defaultMenu, loadRemote: () async => MenuCache.defaultMenu),
    );
    await tester.tap(find.text('Lịch thi'));
    await tester.pumpAndSettle();
    expect(find.text('Lịch thi: chức năng hiện chưa khả dụng.'), findsOneWidget);
  });

  test('Mỗi mục menu mặc định đều có icon riêng', () {
    for (final item in MenuCache.defaultMenu) {
      expect(menuIcon(item.iconName), isNot(FontAwesomeIcons.circleQuestion), reason: item.iconName);
    }
    expect(menuIcon('ID_BADGE'), FontAwesomeIcons.idBadge);
  });

  testWidgets('Thẻ sinh viên hiển thị thông tin từ API', (tester) async {
    final semantics = tester.ensureSemantics();
    // Kích thước điện thoại thật (393x852) để cả thẻ nằm trong màn hình.
    tester.view.physicalSize = const Size(393 * 3, 1000 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final info = StudentInfo.fromJson(const {
      'mssv': '31221020001',
      'hoVaTen': 'Nguyễn Văn A',
      'ngaySinh': '2004-05-06',
      'gioiTinh': false,
      'nienKhoa': 'K48',
      'noiSinh': '',
      'heDaoTao': 'Đại học chính quy',
      'nienHoc': '2022-2026',
      'hinhDaiDien': '',
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StudentCard(student: info))));

    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.text('MSSV: 31221020001'), findsOneWidget);
    expect(find.text('06/05/2004'), findsOneWidget);
    expect(find.text('Nữ'), findsOneWidget);
    expect(find.text('Chưa cập nhật'), findsOneWidget); // nơi sinh trống
    expect(find.bySemanticsLabel('Mã QR sinh viên 31221020001'), findsOneWidget);
    semantics.dispose();
  });

  test('Chuẩn hoá mã điểm danh', () {
    expect(normalizeAttendanceCode(' ab12cd '), 'AB12CD');
    expect(normalizeAttendanceCode('AB12'), isNull);
    expect(normalizeAttendanceCode('AB-12C'), isNull);
    expect(normalizeAttendanceCode(null), isNull);
  });

  test('Giờ điểm danh có múi giờ UTC được đổi sang giờ Việt Nam', () {
    final r = AttendanceResult.fromJson(const {'checkedInAt': '2026-10-01T08:54:16Z'});
    expect(r.checkedInAtText, '01/10/2026 15:54:16');
  });
}
