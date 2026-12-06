import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../services/ueh_api.dart';
import 'common_ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.api, this.onLoggedIn});

  /// Có thể truyền vào khi test; mặc định dùng API thật.
  final UehApi? api;

  /// Mặc định chuyển sang `/home`.
  final VoidCallback? onLoggedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _mssv = TextEditingController(), _password = TextEditingController();
  bool _working = false, _obscure = true;
  String? _error;

  @override
  void dispose() {
    _mssv.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_working || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await (widget.api ?? UehApi.instance).login(_mssv.text, _password.text);
      if (!mounted) return;
      _password.clear();
      TextInput.finishAutofillContext(shouldSave: false);
      (widget.onLoggedIn ?? () => context.go('/home'))();
    } on UehApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể đăng nhập. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _unavailable(String method) {
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('$method chưa được hỗ trợ. Vui lòng đăng nhập bằng MSSV và mật khẩu.'),
      ));
  }

  Widget _outlineButton(String label, String method) => OutlinedButton(
        onPressed: _working ? null : () => _unavailable(method),
        style: OutlinedButton.styleFrom(
          foregroundColor: uehOrange,
          backgroundColor: Colors.white,
          side: const BorderSide(color: uehOrange),
          minimumSize: const Size.fromHeight(50),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        child: Text(label, textAlign: TextAlign.center),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFFCF8FD),
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Image.asset(
                    'assets/img/ueh_splash.png',
                    height: (constraints.maxHeight * .29).clamp(135.0, 230.0),
                    fit: BoxFit.cover,
                    semanticLabel: 'Đại học UEH',
                    errorBuilder: (_, _, _) => const SizedBox(
                      height: 160,
                      child: ColoredBox(color: uehTeal, child: Center(child: Icon(Icons.school, size: 80, color: Colors.white))),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                      child: AutofillGroup(
                        child: Form(
                          key: _form,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const Text(
                              'Chào mừng đến với UEH',
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Nơi đào tạo nhà quản lý và doanh nhân thành đạt',
                              style: TextStyle(fontSize: 15, color: Color(0xFF727076), height: 1.5),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _mssv,
                              enabled: !_working,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.username],
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Mã số sinh viên',
                                hintText: 'Nhập MSSV',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Vui lòng nhập mã số sinh viên.' : null,
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _password,
                              enabled: !_working,
                              obscureText: _obscure,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _login(),
                              decoration: InputDecoration(
                                labelText: 'Mật khẩu',
                                hintText: 'Nhập mật khẩu',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                ),
                              ),
                              validator: (v) => (v?.isEmpty ?? true) ? 'Vui lòng nhập mật khẩu.' : null,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 16),
                              Semantics(
                                liveRegion: true,
                                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                              ),
                            ],
                            const SizedBox(height: 28),
                            FilledButton(
                              onPressed: _working ? null : _login,
                              style: FilledButton.styleFrom(
                                backgroundColor: uehOrange,
                                minimumSize: const Size.fromHeight(52),
                              ),
                              child: _working
                                  ? const SizedBox.square(
                                      dimension: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('ĐĂNG NHẬP', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(height: 14),
                            _outlineButton('ĐĂNG NHẬP BẰNG EMAIL UEH', 'Đăng nhập bằng email UEH'),
                            const SizedBox(height: 14),
                            _outlineButton('ĐĂNG NHẬP BẰNG EMAIL KHÁCH', 'Đăng nhập bằng email khách'),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: _working ? null : () => _unavailable('Đăng nhập bằng Apple'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size.fromHeight(50),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                FaIcon(FontAwesomeIcons.apple, size: 24),
                                SizedBox(width: 10),
                                Flexible(
                                  child: Text('Sign in with Apple', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                                ),
                              ]),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Mật khẩu không được lưu trên thiết bị.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
