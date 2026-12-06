import 'package:geolocator/geolocator.dart';

import 'ueh_api.dart';

/// Lấy vị trí hiện tại cho đợt điểm danh yêu cầu GPS.
/// Tách riêng để test có thể giả lập việc từ chối quyền.
class AttendanceLocation {
  const AttendanceLocation();

  Future<({double latitude, double longitude})> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw UehApiException('Vui lòng bật dịch vụ vị trí (GPS) rồi thử lại.', status: 0);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw UehApiException(
        'Quyền vị trí đã bị tắt. Mở Cài đặt ứng dụng và cho phép truy cập vị trí.',
        status: 0,
      );
    }
    if (permission == LocationPermission.denied) {
      throw UehApiException('Cần quyền vị trí để điểm danh đợt này.', status: 0);
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      throw UehApiException(
        'Chưa lấy được vị trí hiện tại. Vui lòng kiểm tra GPS và thử lại.',
        status: 0,
      );
    }
  }
}
