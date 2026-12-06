import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../models/ueh_models.dart';
import '../services/attendance_location.dart';
import '../services/ueh_api.dart';
import 'app_drawer.dart';
import 'common_ui.dart';
import 'scan_code_screen.dart';

/// Chưa đăng nhập: sang tab Tài khoản, đăng nhập xong quay lại Điểm danh.
const _loginForAttendance = '/account?next=/attendance';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.api, this.location, this.scanCode});

  /// Có thể truyền vào khi test; mặc định dùng API thật.
  final UehApi? api;
  final AttendanceLocation? location;
  final Future<String?> Function(BuildContext context)? scanCode;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _working = false;
  AttendanceResult? _result;
  String? _error;

  UehApi get _api => widget.api ?? UehApi.instance;

  @override
  void initState() {
    super.initState();
    _requireLogin();
  }

  Future<void> _requireLogin() async {
    if (!await _api.hasSession() && mounted) context.go(_loginForAttendance);
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _scan() async {
    final scan = widget.scanCode ??
        (ctx) => Navigator.of(ctx).push<String>(
              MaterialPageRoute(builder: (_) => const ScanCodeScreen()),
            );
    final code = await scan(context);
    if (!mounted || code == null) return;
    setState(() {
      _code.text = code;
      _result = null;
      _error = null;
    });
    _message('Đã đọc mã. Nhấn Điểm danh để xác nhận.');
  }

  Future<void> _submit() async {
    if (_working) return;
    final code = normalizeAttendanceCode(_code.text);
    if (code == null) {
      _codeFocus.requestFocus();
      _message('Mã điểm danh phải gồm đúng 6 chữ cái hoặc chữ số.');
      return;
    }
    _codeFocus.unfocus();
    setState(() {
      _working = true;
      _error = null;
      _result = null;
    });
    try {
      AttendanceResult result;
      try {
        result = await _api.attendance(code);
      } on UehApiException catch (e) {
        // Không có API xem cấu hình đợt: chỉ xin GPS khi server báo đợt này cần vị trí.
        // Không tự gửi lại khi timeout; server sẽ trả 409 nếu lần trước đã ghi nhận.
        if (!e.requiresLocation) rethrow;
        final position = await (widget.location ?? const AttendanceLocation()).current();
        if (!mounted) return;
        result = await _api.attendance(
          code,
          latitude: position.latitude,
          longitude: position.longitude,
        );
      }
      if (mounted) setState(() => _result = result);
    } on SessionExpiredException catch (e) {
      if (mounted) {
        _message(e.message);
        context.go(_loginForAttendance);
      }
    } on UehApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể hoàn tất điểm danh. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: uehAppBar('Điểm danh'),
        drawer: const AppDrawer(),
        backgroundColor: const Color(0xFFFCF8FD),
        bottomNavigationBar: const UehBottomNav(index: 2),
        body: SafeArea(child: LayoutBuilder(builder: (context, constraints) {
          // Giữ tỷ lệ theo màn hình điện thoại, giới hạn độ rộng trên tablet.
          final width = math.min(constraints.maxWidth, 480.0);
          final scale = width / 393;
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(width * .1, 36 * scale, width * .1, 40 * scale),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(
                      'Vui lòng nhập hoặc quét mã để điểm danh',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: uehTeal,
                        fontSize: 17 * scale,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 50 * scale),
                    Text(
                      'Nhập mã điểm danh',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: const Color(0xFF858285),
                        fontSize: 14 * scale,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextField(
                      controller: _code,
                      focusNode: _codeFocus,
                      enabled: !_working,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _submit(),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]'))],
                      cursorColor: uehTeal,
                      decoration: const InputDecoration(
                        hintText: 'Nhập mã ở đây',
                        counterText: '',
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFF858285)),
                        ),
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: uehTeal, width: 2),
                        ),
                      ),
                    ),
                    SizedBox(height: 30 * scale),
                    const Text(
                      'Hoặc',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFBDBABD), fontSize: 16),
                    ),
                    SizedBox(height: 18 * scale),
                    _scanButton('Quét mã QR Code', const Icon(Icons.qr_code_scanner), _scan),
                    SizedBox(height: 12 * scale),
                    _scanButton('Quét mã Barcode', const FaIcon(FontAwesomeIcons.barcode, size: 20), _scan),
                    SizedBox(height: 12 * scale),
                    _scanButton('Xác thực khuôn mặt', const FaIcon(FontAwesomeIcons.solidUser, size: 18), null),
                    const SizedBox(height: 6),
                    const Text(
                      'Xác thực khuôn mặt chưa có API, sẽ được hỗ trợ sau.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      ),
                    if (_result != null) _ResultCard(result: _result!),
                    SizedBox(height: 32 * scale),
                    FilledButton(
                      onPressed: _working ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: uehTeal,
                        minimumSize: const Size.fromHeight(50),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                        ),
                      ),
                      child: _working
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('ĐIỂM DANH'),
                    ),
                  ]),
                ),
              ),
            ),
          );
        })),
      );

  Widget _scanButton(String label, Widget icon, VoidCallback? onPressed) => OutlinedButton(
        onPressed: _working ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: uehTeal,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          side: BorderSide(color: onPressed == null ? Colors.grey.shade300 : uehTeal),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 15, letterSpacing: 1),
        ),
        child: Stack(alignment: Alignment.center, children: [
          Align(alignment: Alignment.centerLeft, child: icon),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Text(label, textAlign: TextAlign.center),
          ),
        ]),
      );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});
  final AttendanceResult result;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFE3F3EB),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Semantics(
          liveRegion: true,
          child: Column(children: [
            const Icon(Icons.check_circle, color: Color(0xFF167044), size: 32),
            const SizedBox(height: 6),
            Text(
              result.message.isEmpty ? 'Điểm danh thành công.' : result.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (result.sessionName.isNotEmpty) Text(result.sessionName, textAlign: TextAlign.center),
            if (result.name.isNotEmpty) Text('${result.name} (${result.mssv})', textAlign: TextAlign.center),
            if (result.checkedInAtText != null)
              Text('Thời gian (giờ Việt Nam): ${result.checkedInAtText}', textAlign: TextAlign.center),
            Text('Lần điểm danh: ${result.checkInNumber}'),
            if (result.distanceMeters != null)
              Text('Khoảng cách: ${result.distanceMeters!.toStringAsFixed(1)} m'),
          ]),
        ),
      );
}
