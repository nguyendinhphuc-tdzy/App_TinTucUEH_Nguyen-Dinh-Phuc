import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../models/ueh_models.dart';
import '../services/menu_cache.dart';
import '../services/ueh_api.dart';
import 'common_ui.dart';
import 'web_page_screen.dart';

/// Icon Font Awesome theo `icon_name` của API (không phân biệt hoa thường).
FaIconData menuIcon(String name) => switch (name.toLowerCase().replaceAll(RegExp(r'[-_ ]'), '')) {
      'newspaper' => FontAwesomeIcons.newspaper,
      'calendardays' || 'calendar' => FontAwesomeIcons.calendarDays,
      'calendarweek' => FontAwesomeIcons.calendarWeek,
      'graduationcap' => FontAwesomeIcons.graduationCap,
      'idbadge' => FontAwesomeIcons.idBadge,
      'filepen' => FontAwesomeIcons.filePen,
      'heartpulse' => FontAwesomeIcons.heartPulse,
      'leaf' => FontAwesomeIcons.leaf,
      'headset' => FontAwesomeIcons.headset,
      'coins' => FontAwesomeIcons.coins,
      'clipboardcheck' => FontAwesomeIcons.clipboardCheck,
      'chartline' => FontAwesomeIcons.chartLine,
      'user' => FontAwesomeIcons.user,
      'qrcode' => FontAwesomeIcons.qrcode,
      'bell' => FontAwesomeIcons.bell,
      'map' => FontAwesomeIcons.map,
      'facesmile' => FontAwesomeIcons.faceSmile,
      'filelines' => FontAwesomeIcons.fileLines,
      'phone' => FontAwesomeIcons.phone,
      'circlecheck' => FontAwesomeIcons.circleCheck,
      _ => FontAwesomeIcons.circleQuestion,
    };

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key, this.loadCached, this.loadRemote, this.onLogout});

  /// Đọc menu đã lưu (mặc định: SQLite, hoặc menu mặc định khi SQLite trống).
  final Future<List<MenuNavItem>> Function()? loadCached;

  /// Đồng bộ menu từ API (mặc định: `/api/menu` rồi lưu SQLite).
  final Future<List<MenuNavItem>> Function()? loadRemote;

  final Future<void> Function()? onLogout;

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  List<MenuNavItem> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // SQLite hiển thị ngay, sau đó đồng bộ từ API khi có mạng.
    try {
      final local = await (widget.loadCached ?? MenuCache.instance.readOrDefault)();
      if (mounted) setState(() => _items = local);
    } catch (_) {
      if (mounted) setState(() => _items = MenuCache.defaultMenu);
    }
    try {
      final remote = await (widget.loadRemote ?? MenuCache.instance.refresh)();
      if (mounted) setState(() => _items = remote);
    } on SessionExpiredException {
      // Chưa đăng nhập/hết phiên: vẫn dùng menu đã lưu, không chặn người dùng.
      if (mounted) setState(() => _error = 'Đăng nhập ở tab Tài khoản để cập nhật menu.');
    } catch (e) {
      if (mounted) setState(() => _error = 'Đang dùng menu đã lưu (chưa cập nhật được: $e).');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(MenuNavItem item) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    navigator.pop(); // đóng drawer
    final name = item.name.toLowerCase();
    if (name.contains('tin tức')) {
      context.go('/home');
      return;
    }
    final link = Uri.tryParse(item.url);
    if (link != null && link.hasAuthority && (link.scheme == 'http' || link.scheme == 'https')) {
      navigator.push(MaterialPageRoute(builder: (_) => WebPageScreen(title: item.name, url: link)));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${item.name}: chức năng hiện chưa khả dụng.')));
  }

  Future<void> _logout() async {
    Navigator.of(context).pop();
    await (widget.onLogout ?? UehApi.instance.logout)();
    if (mounted) context.go('/login');
  }

  // Nút Back của Android đóng Drawer thay vì thoát ứng dụng.
  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Scaffold.of(context).closeDrawer();
        },
        child: _drawer(),
      );

  Widget _drawer() => Drawer(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        child: Column(children: [
          DrawerHeader(
            margin: EdgeInsets.zero,
            decoration: const BoxDecoration(color: uehTeal),
            child: Center(
              child: Image.asset(
                'assets/img/logo-header.png',
                fit: BoxFit.contain,
                semanticLabel: 'Logo UEH',
                errorBuilder: (_, _, _) => const Text(
                  'UEH STUDENT',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(children: [
                Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12, color: Colors.grey))),
                TextButton(onPressed: _loading ? null : _load, child: const Text('Thử lại')),
              ]),
            ),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: _items.length,
              itemBuilder: (context, i) {
                final item = _items[i];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                  leading: SizedBox(
                    width: 28,
                    child: Center(child: FaIcon(menuIcon(item.iconName), size: 20, color: uehTeal)),
                  ),
                  title: Text(item.name, style: const TextStyle(color: Colors.black87, fontSize: 16)),
                  onTap: () => _select(item),
                );
              },
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: ListTile(
              leading: const Icon(Icons.logout, color: uehTeal),
              title: const Text('Đăng xuất'),
              onTap: _logout,
            ),
          ),
        ]),
      );
}
