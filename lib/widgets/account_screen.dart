import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/ueh_models.dart';
import '../services/ueh_api.dart';
import 'app_drawer.dart';
import 'common_ui.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, this.loadStudent, this.onLogout});

  /// Có thể truyền vào khi test; mặc định gọi `/api/student-info`.
  final Future<StudentInfo> Function()? loadStudent;
  final Future<void> Function()? onLogout;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<StudentInfo> _future;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<StudentInfo> _fetch() => (widget.loadStudent ?? UehApi.instance.getStudent)();

  void _reload() => setState(() => _future = _fetch());

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await (widget.onLogout ?? UehApi.instance.logout)();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Không thể xóa phiên đã lưu trên thiết bị. Vui lòng thử đăng xuất lại.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Tài khoản'),
          centerTitle: true,
          backgroundColor: uehTeal,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout),
              onPressed: _loggingOut ? null : _logout,
            ),
          ],
        ),
        drawer: const AppDrawer(),
        backgroundColor: Colors.white,
        bottomNavigationBar: const UehBottomNav(index: 3),
        body: FutureBuilder<StudentInfo>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              if (snapshot.error is SessionExpiredException) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) context.go('/login');
                });
              }
              return ErrorMessage(message: '${snapshot.error}', retry: _reload);
            }
            return RefreshIndicator(
              onRefresh: () async {
                _reload();
                try {
                  await _future;
                } catch (_) {/* FutureBuilder hiển thị lỗi */}
              },
              child: StudentCard(student: snapshot.data!),
            );
          },
        ),
      );
}

/// Thẻ sinh viên: ảnh chân dung tròn đè lên mép thẻ, nền xanh UEH, QR chứa MSSV.
class StudentCard extends StatelessWidget {
  const StudentCard({super.key, required this.student});
  final StudentInfo student;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 480.0);
        final s = width / 393; // tỷ lệ theo màn hình mẫu
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Center(
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12 * s, 0, 12 * s, 16 * s),
                  child: Stack(children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        width: 196 * s,
                        height: 196 * s,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE1EFF0)),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: 112 * s),
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(14 * s, 76 * s, 14 * s, 20 * s),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16 * s),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [uehTeal, uehTealDark],
                          ),
                        ),
                        child: DefaultTextStyle(
                          style: TextStyle(color: Colors.white, fontSize: 16 * s),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text('SINH VIÊN',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13 * s, letterSpacing: 1.5)),
                            SizedBox(height: 10 * s),
                            Text(student.name,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 20 * s, fontWeight: FontWeight.w700)),
                            SizedBox(height: 8 * s),
                            Text('MSSV: ${student.mssv}', textAlign: TextAlign.center),
                            SizedBox(height: 26 * s),
                            _row(_field('NGÀY SINH', student.birthDateText, s),
                                _field('GIỚI TÍNH', student.isMale ? 'Nam' : 'Nữ', s), s),
                            SizedBox(height: 24 * s),
                            _row(_field('KHÓA', student.cohort, s), _field('NƠI SINH', student.birthPlace, s), s),
                            SizedBox(height: 24 * s),
                            _field('HỆ ĐÀO TẠO - NIÊN HỌC',
                                '${_or(student.program)}\nNiên học: ${_or(student.schoolYear)}', s),
                            SizedBox(height: 22 * s),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [_logo(s), _qr(s)],
                            ),
                          ]),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.topCenter,
                      child: Padding(padding: EdgeInsets.only(top: 8 * s), child: _portrait(s)),
                    ),
                  ]),
                ),
              ),
            ),
          ],
        );
      });

  static String _or(String v) => v.trim().isEmpty ? 'Chưa cập nhật' : v;

  Widget _row(Widget a, Widget b, double s) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: a), SizedBox(width: 14 * s), Expanded(child: b)],
      );

  Widget _field(String label, String value, double s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10 * s, color: const Color(0xFFD7E8EA))),
          SizedBox(height: 8 * s),
          Text(_or(value == '—' ? '' : value),
              style: TextStyle(fontSize: 16 * s, height: 1.4, fontWeight: FontWeight.w700)),
        ],
      );

  Widget _logo(double s) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Colors.white, uehOrange, uehOrange],
          stops: [0, .72, .72, 1],
        ).createShader(bounds),
        child: Image.asset(
          'assets/img/logo-primary.png',
          width: 102 * s,
          semanticLabel: 'UEH University',
          errorBuilder: (_, _, _) => Text('UEH\nUNIVERSITY',
              style: TextStyle(fontSize: 20 * s, fontWeight: FontWeight.w900)),
        ),
      );

  Widget _portrait(double s) {
    Widget placeholder() => Center(child: Icon(Icons.person, size: 96 * s, color: uehTeal));
    final url = Uri.tryParse(student.avatarUrl);
    final valid = url != null && url.hasAuthority && (url.scheme == 'https' || url.scheme == 'http');
    return SizedBox.square(
      dimension: 176 * s,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
        ),
        child: Padding(
          padding: EdgeInsets.all(3 * s),
          child: ClipOval(
            child: SizedBox.expand(
              child: valid
                  ? Image.network(
                      student.avatarUrl,
                      fit: BoxFit.cover,
                      semanticLabel: 'Ảnh sinh viên ${student.name}',
                      errorBuilder: (_, _, _) => placeholder(),
                    )
                  : placeholder(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _qr(double s) => Container(
        width: 94 * s,
        height: 94 * s,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5 * s),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 4))],
        ),
        child: Semantics(
          label: 'Mã QR sinh viên ${student.mssv}',
          container: true,
          image: true,
          excludeSemantics: true,
          child: QrImageView(
            data: student.mssv,
            padding: EdgeInsets.all(6 * s),
            backgroundColor: Colors.white,
          ),
        ),
      );
}
