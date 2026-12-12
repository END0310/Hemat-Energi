import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/domain/models/app_notification_item.dart';
import 'package:hemat_energi/domain/models/device.dart';
import 'package:hemat_energi/domain/models/electricity_profile.dart';
import 'package:hemat_energi/domain/models/meter_reading.dart';
import 'package:hemat_energi/domain/models/token_purchase.dart';
import 'package:hemat_energi/domain/services/balance_estimator.dart';
import 'package:hemat_energi/ui/electricity/view_models/electricity_view_model.dart';
import 'package:hemat_energi/ui/notifications/view_models/notification_view_model.dart';

import '../testing/fakes/fake_electricity_repositories.dart';
import '../testing/fakes/fake_notification_repository.dart';

void main() {
  group('ElectricityViewModel Unit Tests', () {
    test('loadAllData menghitung konsumsi rata-rata, sisa hari, dan status saldo dengan benar',
        () async {
      final now = DateTime.now();
      final profileRepo = FakeElectricityProfileRepository(
        storedProfile: ElectricityProfile(
          id: 1,
          userId: 1,
          kategori: 'Rumah Tangga R-1/TR',
          daya: 1300,
        ),
      );
      final tokenRepo = FakeTokenPurchaseRepository(
        tokens: [
          TokenPurchase(
            id: 1,
            userId: 1,
            tanggalWaktu: now.subtract(const Duration(days: 2)),
            nominal: 50000,
            kwhToken: 30.0,
          ),
        ],
      );
      final meterRepo = FakeMeterReadingRepository(
        readings: [
          MeterReading(
            id: 1,
            userId: 1,
            tanggalWaktu: now.subtract(const Duration(days: 4)),
            saldoKwh: 20.0,
          ),
          MeterReading(
            id: 2,
            userId: 1,
            tanggalWaktu: now,
            saldoKwh: 30.0, // Konsumsi = 20 + 30 - 30 = 20 kWh / 4 hari = 5 kWh/hari
          ),
        ],
      );
      final deviceRepo = FakeDeviceRepository(
        devices: [
          Device(
            id: 1,
            userId: 1,
            name: 'AC Kamar',
            powerWatt: 400,
            quantity: 1,
            dailyHours: 8,
          ),
          Device(
            id: 2,
            userId: 1,
            name: 'Lampu LED',
            powerWatt: 12,
            quantity: 2,
            dailyHours: 6,
          ),
        ],
      );
      final savingRepo = FakeSavingRepository();

      final vm = ElectricityViewModel(
        profileRepo: profileRepo,
        tokenRepo: tokenRepo,
        meterRepo: meterRepo,
        deviceRepo: deviceRepo,
        savingRepo: savingRepo,
        enableNotifications: false,
      );

      await vm.loadAllData(1);

      expect(vm.isLoading, isFalse);
      expect(vm.errorMessage, isNull);
      expect(vm.tariff, 1444.70);
      expect(vm.averageDailyConsumption, closeTo(5.0, 0.01));
      // Sisa hari = 30.0 / 5.0 = 6.0 hari -> BalanceStatus.aman
      expect(vm.remainingDays, closeTo(6.0, 0.01));
      expect(vm.balanceStatus, BalanceStatus.aman);
      // Perangkat diurutkan dari konsumsi tertinggi
      expect(vm.topConsumingDevice?.name, 'AC Kamar');
    });

    test('saveProfile menolak kombinasi golongan & daya yang tidak ada di daftar tarif',
        () async {
      final vm = ElectricityViewModel(
        profileRepo: FakeElectricityProfileRepository(),
        tokenRepo: FakeTokenPurchaseRepository(),
        meterRepo: FakeMeterReadingRepository(),
        deviceRepo: FakeDeviceRepository(),
        savingRepo: FakeSavingRepository(),
        enableNotifications: false,
      );

      final ok = await vm.saveProfile(
        userId: 1,
        kategori: 'Golongan Fiktif',
        daya: 99999,
      );
      expect(ok, isFalse);
      expect(vm.errorMessage, isNotNull);
    });

    test('addTokenPurchase menolak nominal atau kWh <= 0', () async {
      final vm = ElectricityViewModel(
        profileRepo: FakeElectricityProfileRepository(),
        tokenRepo: FakeTokenPurchaseRepository(),
        meterRepo: FakeMeterReadingRepository(),
        deviceRepo: FakeDeviceRepository(),
        savingRepo: FakeSavingRepository(),
        enableNotifications: false,
      );

      final ok = await vm.addTokenPurchase(
        userId: 1,
        tanggalWaktu: DateTime.now(),
        nominal: 0,
        kwhToken: 10,
      );
      expect(ok, isFalse);
      expect(vm.errorMessage, contains('lebih dari 0'));
    });
  });

  group('NotificationViewModel Unit Tests', () {
    test('loadNotifications, markAsRead, dan clearAll berfungsi tanpa SQLite',
        () async {
      final fakeRepo = FakeNotificationRepository(
        initialItems: [
          AppNotificationItem(
            id: 1,
            title: 'Saldo Token Rendah',
            message: 'Sisa token diperkirakan cukup 1,5 hari lagi.',
            dateTime: DateTime(2026, 12, 1),
            type: 'low_balance',
            isRead: false,
          ),
        ],
      );

      final vm = NotificationViewModel(repo: fakeRepo);
      await vm.loadNotifications();
      expect(vm.items.length, 1);
      expect(vm.unreadCount, 1);

      await vm.markAsRead(1);
      expect(vm.unreadCount, 0);

      await vm.clearAll();
      expect(vm.items, isEmpty);
    });
  });
}
