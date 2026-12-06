import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/notification_history.dart';
import '../services/notification_service.dart';
import 'app_drawer.dart';
import 'common_ui.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen>
    with WidgetsBindingObserver {
  late Future<List<UehNotification>> _notifications;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notifications = NotificationHistory.instance.getAll();
    NotificationHistory.instance.revision.addListener(_reload);
    // Android 13+ cần người dùng cho phép thì thông báo FCM mới hiện.
    NotificationService.instance.ensurePermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationHistory.instance.revision.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _notifications = NotificationHistory.instance.getAll();
    });
  }

  /// Chỉ dùng ở bản debug để gửi thử từ Firebase Console.
  /// Không dán token/ID này vào nơi công khai hay commit lên Git.
  Future<void> _copyId(String label, Future<String?> Function() read) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final value = await read();
      if (value == null || value.isEmpty) throw StateError('$label chưa sẵn sàng.');
      await Clipboard.setData(ClipboardData(text: value));
      // In ra Debug console của Android Studio để copy từ máy tính.
      debugPrint('[UEH debug] $label: $value');
      messenger.showSnackBar(SnackBar(
        content: Text('Đã sao chép $label (xem thêm ở Debug console).'),
      ));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Không lấy được $label: $error')));
    }
  }

  Widget _debugTools(NotificationService service) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  final status = await service.requestPermission();
                  messenger.showSnackBar(SnackBar(content: Text('Quyền thông báo: ${status.name}')));
                } catch (error) {
                  messenger.showSnackBar(SnackBar(content: Text('$error')));
                }
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Cho phép thông báo'),
            ),
            OutlinedButton.icon(
              onPressed: () => _copyId('FCM token', service.getToken),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Sao chép FCM token'),
            ),
            OutlinedButton.icon(
              onPressed: () => _copyId('Installation ID', service.getInstallationId),
              icon: const Icon(Icons.fingerprint),
              label: const Text('Sao chép Installation ID'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final service = NotificationService.instance;
    return Scaffold(
      appBar: uehAppBar('Thông báo', actions: [reloadAction(_reload)]),
      drawer: const AppDrawer(),
      bottomNavigationBar: const UehBottomNav(index: 1),
      body: Column(
        children: [
          if (!service.isReady)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                service.setupError ?? 'Firebase chưa được cấu hình.',
                style: const TextStyle(color: uehOrange),
                textAlign: TextAlign.center,
              ),
            ),
          if (kDebugMode && service.isReady) _debugTools(service),
          Expanded(
            child: FutureBuilder<List<UehNotification>>(
              future: _notifications,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ErrorMessage(
                    message: 'Không đọc được SQLite: ${snapshot.error}',
                    retry: _reload,
                  );
                }
                final items = snapshot.data ?? [];
                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _notifications;
                  },
                  child: items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 115),
                            Icon(Icons.notifications_none_outlined,
                                size: 70, color: uehTeal),
                            SizedBox(height: 14),
                            Center(child: Text('Chưa có thông báo nào.')),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return ListTile(
                              leading: Icon(
                                item.isRead
                                    ? Icons.notifications_none
                                    : Icons.notifications_active,
                                color: uehTeal,
                              ),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(item.body),
                              trailing: Text(
                                '${item.receivedAt.day}/${item.receivedAt.month}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onTap: () async {
                                await NotificationHistory.instance.markRead(item.id);
                              },
                            );
                          },
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
