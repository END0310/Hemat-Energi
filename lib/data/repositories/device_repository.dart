import '../../domain/models/device.dart';
import '../services/api_client.dart';
import '../services/database_helper.dart';

/// Repository Modul 2 untuk manajemen perangkat elektronik (FR-05).
///
/// Terhubung ke `ApiClient` milik tim (JWT `flutter_secure_storage` + `isOffline`)
/// serta melakukan sinkronisasi cache SQLite lokal terisolasi per `user_id` (`NFR-05`).
class DeviceRepository {
  DeviceRepository({
    ApiClient? apiClient,
    DatabaseHelper? dbHelper,
  })  : _api = apiClient ?? ApiClient.instance,
        _db = dbHelper ?? DatabaseHelper.instance;

  static final DeviceRepository instance = DeviceRepository();

  final ApiClient _api;
  final DatabaseHelper _db;

  bool get isOffline => _api.isOffline.value;

  Future<bool> _hasJwtToken() async {
    final token = await _api.getToken();
    return token != null && token.isNotEmpty;
  }

  /// Mengambil daftar perangkat milik pengguna yang sedang aktif.
  Future<List<Device>> getDevices({int? userId}) async {
    final activeUid = userId ?? await _db.getActiveUserId();

    if (await _hasJwtToken()) {
      try {
        final data = await _api.get('/devices');
        final rawList = (data as List<dynamic>? ?? <dynamic>[]);
        final devices = rawList
            .whereType<Map<String, dynamic>>()
            .map(Device.fromApiJson)
            .toList();

        if (activeUid != null) {
          await _db.replaceDevicesCacheForUser(activeUid, devices);
        }
        return devices;
      } on ApiException catch (e) {
        if (e.isOffline) {
          return await _db.getDevices(userId: activeUid);
        }
        rethrow;
      }
    }

    return await _db.getDevices(userId: activeUid);
  }

  /// Menambahkan perangkat baru (Create - FR-05).
  Future<Device> addDevice(Device device, {int? userId}) async {
    final activeUid = userId ?? device.userId ?? await _db.getActiveUserId();

    if (await _hasJwtToken()) {
      final data = await _api.post('/devices', body: device.toApiJson());
      final created = Device.fromApiJson(data as Map<String, dynamic>);
      await _db.insertDevice(created, userId: activeUid);
      return created;
    }

    final id = await _db.insertDevice(device, userId: activeUid);
    return device.copyWith(id: id, userId: activeUid);
  }

  /// Memperbarui spesifikasi perangkat yang sudah ada (Update - FR-05).
  Future<Device> updateDevice(Device device, {int? userId}) async {
    if (device.id == null) {
      throw ArgumentError('ID perangkat diperlukan untuk pembaruan.');
    }
    final activeUid = userId ?? device.userId ?? await _db.getActiveUserId();

    if (await _hasJwtToken()) {
      final data = await _api.put(
        '/devices/${device.id}',
        body: device.toApiJson(),
      );
      final updated = Device.fromApiJson(data as Map<String, dynamic>);
      await _db.updateDevice(updated, userId: activeUid);
      return updated;
    }

    final updatedLocal = device.copyWith(userId: activeUid);
    await _db.updateDevice(updatedLocal, userId: activeUid);
    return updatedLocal;
  }

  /// Menghapus perangkat berdasarkan ID (Delete - FR-05).
  Future<void> deleteDevice(int id, {int? userId}) async {
    final activeUid = userId ?? await _db.getActiveUserId();

    if (await _hasJwtToken()) {
      await _api.delete('/devices/$id');
    }

    await _db.deleteDevice(id, userId: activeUid);
  }
}
