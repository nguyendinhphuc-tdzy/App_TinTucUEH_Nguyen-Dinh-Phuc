import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/ueh_models.dart';
import 'ueh_api.dart';

class MenuCache {
  MenuCache._();
  static final MenuCache instance = MenuCache._();

  /// Menu hiển thị khi SQLite chưa có dữ liệu (lần đầu mở app, chưa đăng nhập
  /// hoặc không có mạng). Sau khi gọi được `/api/menu`, dữ liệu API thay thế.
  static const defaultMenu = <MenuNavItem>[
    MenuNavItem(id: 1, iconName: 'newspaper', name: 'Tin tức UEH', url: 'https://ueh.edu.vn/tintucmobile', ordering: 1),
    MenuNavItem(id: 2, iconName: 'calendarDays', name: 'Sự kiện UEH', url: '', ordering: 2),
    MenuNavItem(id: 3, iconName: 'graduationCap', name: 'Xem điểm', url: '', ordering: 3),
    MenuNavItem(id: 4, iconName: 'idBadge', name: 'Định danh khuôn mặt', url: '', ordering: 4),
    MenuNavItem(id: 5, iconName: 'calendarWeek', name: 'Thời khóa biểu', url: '', ordering: 5),
    MenuNavItem(id: 6, iconName: 'filePen', name: 'Lịch thi', url: '', ordering: 6),
    MenuNavItem(id: 7, iconName: 'heartPulse', name: 'Chăm sóc sức khỏe', url: '', ordering: 7),
    MenuNavItem(id: 8, iconName: 'leaf', name: 'UEH Go Green Station', url: '', ordering: 8),
    MenuNavItem(id: 9, iconName: 'headset', name: 'Liên hệ trực tiếp UEH', url: '', ordering: 9),
    MenuNavItem(id: 10, iconName: 'coins', name: 'UEH Green Coin', url: '', ordering: 10),
    MenuNavItem(id: 11, iconName: 'clipboardCheck', name: 'Đã điểm danh', url: '', ordering: 11),
  ];

  Future<Database>? _database;

  Future<Database> get database => _database ??= _open();

  Future<Database> _open() async {
    try {
      final root = await getDatabasesPath();
      return await openDatabase(
        p.join(root, 'ueh_student_cache.db'),
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE menu_items (id INTEGER PRIMARY KEY, ordering INTEGER NOT NULL, payload TEXT NOT NULL)',
          );
        },
      );
    } catch (_) {
      _database = null; // cho phép thử mở lại lần sau
      rethrow;
    }
  }

  Future<List<MenuNavItem>> read() async {
    final db = await database;
    final rows = await db.query('menu_items', orderBy: 'ordering ASC, id ASC');
    return rows
        .map((r) => MenuNavItem.fromMap(jsonDecode(r['payload']! as String) as Map<String, dynamic>))
        .toList();
  }

  /// Menu trong SQLite, hoặc menu mặc định nếu SQLite đang trống.
  Future<List<MenuNavItem>> readOrDefault() async {
    final items = await read();
    return items.isEmpty ? defaultMenu : items;
  }

  Future<void> save(List<MenuNavItem> items) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('menu_items');
      for (final item in items) {
        await txn.insert('menu_items', {'id': item.id, 'ordering': item.ordering, 'payload': item.encode()});
      }
    });
  }

  /// Đồng bộ từ API rồi lưu SQLite. API trả rỗng thì giữ cache cũ.
  Future<List<MenuNavItem>> refresh() async {
    final items = await UehApi.instance.getMenu();
    if (items.isEmpty) return readOrDefault();
    items.sort((a, b) => a.ordering.compareTo(b.ordering));
    await save(items);
    return items;
  }
}
