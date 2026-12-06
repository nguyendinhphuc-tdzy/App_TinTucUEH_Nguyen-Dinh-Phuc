# UEH Student

Ứng dụng Flutter cho sinh viên UEH: tin tức, thẻ sinh viên, điểm danh QR/Barcode/GPS,
menu động và thông báo Firebase. Dữ liệu lấy từ Student App API theo
**API_GUIDE.pdf ngày 13/10/2026**. Base URL mặc định: `https://api.ngoisaoviet.info`.

## Trạng thái

| Tính năng | Code | Test tự động | Kiểm chứng với server thật |
|---|---|---|---|
| Đăng nhập MSSV, lưu phiên trong secure storage | Có | Có | Chưa |
| Refresh token 1 lần, chống refresh song song, retry tối đa 1 lần | Có | Có | Chưa |
| Thẻ sinh viên + QR MSSV | Có | Có | Chưa |
| Điểm danh: nhập mã, quét QR/Barcode, GPS khi đợt yêu cầu | Có | Có | Chưa |
| Menu từ `/api/menu` + SQLite (có menu mặc định khi chưa có dữ liệu) | Có | Có | Chưa |
| Mục menu có `menu_url` mở bằng WebView trong app | Có | Không | Chưa |
| Tin nổi bật, tin theo danh mục (tải dần), chi tiết HTML | Có | Có | Chưa |
| Firebase Cloud Messaging + lịch sử thông báo SQLite | Có (Android) | Một phần | Cần làm theo [FIREBASE_SETUP.md](FIREBASE_SETUP.md) |
| Đăng nhập Email UEH/Email khách/Apple, xác thực khuôn mặt | Chỉ có nút, báo "chưa hỗ trợ" | Có | API Guide không có endpoint |

"Chưa" nghĩa là chưa gọi thử với tài khoản thật. Cần chạy Postman (mục 3) và chạy trên điện thoại
trước khi coi là hoàn tất.

## 1. Chạy ứng dụng

Yêu cầu Flutter 3.47.x / Dart `^3.13.2`.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d "<ANDROID_DEVICE_ID>"
```

Đổi máy chủ API (phải là HTTPS):

```powershell
flutter run --dart-define=UEH_API_URL=https://your-api.example
```

Sau khi đổi ảnh/cấu hình splash trong `pubspec.yaml`, tạo lại splash gốc và khởi động lại hẳn app
(hot reload không cập nhật splash gốc):

```powershell
dart run flutter_native_splash:create
```

Android 12 trở lên chỉ cho phép nền màu + một ảnh nhỏ ở giữa; màn splash Flutter ngay sau đó
hiển thị ảnh UEH tràn màn hình.

**iOS:** thư mục `ios/` đã có, kèm quyền camera và vị trí trong `Info.plist`. Chưa build/kiểm thử
(cần macOS + Xcode). Firebase cho iOS chưa cấu hình; muốn dùng thì chạy
`flutterfire configure --platforms=ios`.

## Luồng màn hình

```text
Splash (2 giây) -> Trang chủ (tin tức, không cần đăng nhập)
Tab Tài khoản: chưa có phiên -> form đăng nhập; có phiên -> thẻ sinh viên
Tab Điểm danh: chưa có phiên -> /account?next=/attendance, đăng nhập xong quay lại Điểm danh
Phiên hết hạn ở bất kỳ đâu -> /login (chuyển hướng sang tab Tài khoản)
Nút Back ở các tab khác -> về Trang chủ; khi Drawer đang mở -> đóng Drawer
```

## 2. Phiên đăng nhập và token

`lib/services/ueh_api.dart`:

- `POST /api/login` với `mssv`, `mat_khau`. Cặp `token` + `refresh_token` được lưu **cùng nhau**
  trong `flutter_secure_storage`; mật khẩu không bao giờ được lưu.
- Request cần xác thực gửi `Authorization: Bearer ...`. Khi gặp 401:
  1. Xoá cặp token cũ khỏi bộ nhớ **trước khi** dùng refresh token (refresh token chỉ dùng một lần,
     app bị tắt giữa chừng cũng không gửi lại token cũ).
  2. Gọi `POST /api/refresh-token` **một lần**; các request đồng thời chờ chung kết quả.
  3. Lưu cặp mới, gọi lại request ban đầu **một lần**. Vẫn 401 thì xoá phiên, về màn đăng nhập.
- Refresh thất bại vì bất kỳ lý do gì (kể cả mất mạng/timeout) thì yêu cầu đăng nhập lại,
  vì không biết server đã thu hồi token cũ hay chưa.
- Đăng xuất trong lúc đang refresh: kết quả refresh về muộn bị bỏ qua, phiên không "sống lại".
- Chỉ chấp nhận URL HTTPS, không tự đi theo redirect, timeout 25 giây.
- Đăng xuất chỉ xoá token trên máy (API Guide không có endpoint thu hồi token).
- Android tắt `allowBackup` để token không bị sao lưu sang máy khác.

## 3. Postman (để xác minh backend)

Import 2 file trong `postman/`, chọn Environment **UEH Student - Local Testing**, điền:

- `password`: chỉ nhập trên máy cá nhân, **không commit, không gửi cho AI**.
- `attendance_code`: mã đợt đang mở do giảng viên cấp.
- `latitude`, `longitude`: toạ độ GPS **thực tế** nếu đợt yêu cầu vị trí.
- `news_uid`: lấy `uid` từ response Featured hoặc Category.

Thứ tự: Login → Student Info → Menu → Featured News → Category News (offset 0, 20, 40...) →
News Detail → Attendance → Refresh Token. **Không bấm Send 2 lần liên tiếp cho Refresh Token**
với cùng một refresh token.

Cần ghi lại để đối chiếu với app: **câu thông báo lỗi 400 khi đợt điểm danh yêu cầu vị trí**.
App xin GPS khi lỗi 400 có trường `latitude`/`longitude` trong `errors`, hoặc thông báo chứa
"latitude", "longitude", "vị trí", "tọa độ" hay "GPS".

## 4. Điểm danh

- Mã gồm đúng 6 chữ cái/chữ số (tự viết hoa). Quét QR/Barcode chỉ nhận mã đúng định dạng và
  chỉ điền vào ô, người dùng phải nhấn **ĐIỂM DANH** để gửi.
- App gửi mã trước; chỉ khi server báo đợt cần vị trí mới xin quyền và lấy GPS rồi gửi lại.
  Không có ô nhập toạ độ, không hardcode toạ độ.
- Không tự gửi lại khi timeout; server trả 409 nếu lần trước đã được ghi nhận.
- Kết quả hiển thị tên đợt, thời gian theo giờ Việt Nam, khoảng cách (nếu có).

## 5. Cấu trúc mã nguồn

| File | Vai trò |
|---|---|
| `lib/services/ueh_api.dart` | Gọi API, quản lý token |
| `lib/services/token_store.dart` | Lưu phiên (secure storage; bản trong RAM cho test) |
| `lib/services/attendance_location.dart` | Xin quyền và lấy vị trí GPS |
| `lib/services/menu_cache.dart` | Menu SQLite + menu mặc định |
| `lib/services/notification_service.dart`, `notification_history.dart` | FCM + lịch sử SQLite |
| `lib/widgets/login_screen.dart` | Form đăng nhập (`LoginForm`) hiển thị trong tab Tài khoản |
| `lib/widgets/home_screen.dart`, `news_screens.dart` | Tin tức |
| `lib/widgets/attendance_screen.dart`, `scan_code_screen.dart` | Điểm danh, quét mã |
| `lib/widgets/account_screen.dart` | Thẻ sinh viên |
| `lib/widgets/app_drawer.dart`, `web_page_screen.dart` | Menu trái, WebView |
| `assets/img/` | Logo, ảnh splash; `assets/img/sdg/` là biểu tượng SDG 1-17 |

## 6. Kiểm thử

```powershell
flutter analyze
flutter test
```

- `test/ueh_api_test.dart`: login, khôi phục phiên, refresh đồng thời, giới hạn retry, refresh mất
  mạng, đăng xuất trong lúc refresh, lỗi đăng nhập/validation, điểm danh, timeout, HTTPS,
  nhận biết đợt cần GPS.
- `test/auth_flow_test.dart`: validation đăng nhập, hiện/ẩn mật khẩu, lỗi server, đăng nhập thành
  công, nút chưa hỗ trợ; điểm danh: mã sai, cần GPS, từ chối GPS, lỗi khác, quét mã.
- `test/app_drawer_test.dart`: menu offline/thử lại/menu API, icon, thẻ sinh viên, chuẩn hoá mã,
  đổi giờ.
- Các test tin tức, mô hình dữ liệu, lịch sử thông báo, splash.

Kiểm tra thủ công trên điện thoại: mở tab Tài khoản → đăng nhập → xem thẻ → tắt/mở lại app (giữ phiên) → mở menu →
điểm danh bằng mã thật → đăng xuất.

## Firebase Messaging

Xem [FIREBASE_SETUP.md](FIREBASE_SETUP.md).
