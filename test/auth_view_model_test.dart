import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/domain/models/user.dart';
import 'package:hemat_energi/ui/auth/view_models/auth_view_model.dart';

import '../testing/fakes/fake_auth_repository.dart';

void main() {
  group('AuthViewModel Unit Tests', () {
    late FakeAuthRepository fakeRepo;
    late AuthViewModel viewModel;

    setUp(() {
      fakeRepo = FakeAuthRepository(
        storedUser: User(
          id: 7,
          nama: 'Alfi Zikri',
          username: 'zikri_kos',
          email: 'zikri@email.com',
          passwordHash: 'hash',
        ),
        storedPassword: 'password123',
      );
      viewModel = AuthViewModel(authRepository: fakeRepo);
    });

    test('login berhasil dengan email maupun username', () async {
      final okEmail = await viewModel.login(
        email: 'zikri@email.com',
        password: 'password123',
      );
      expect(okEmail, isTrue);
      expect(viewModel.isLoggedIn, isTrue);
      expect(viewModel.currentUser?.username, 'zikri_kos');

      await viewModel.logout();
      expect(viewModel.isLoggedIn, isFalse);

      final okUsername = await viewModel.login(
        email: 'zikri_kos',
        password: 'password123',
      );
      expect(okUsername, isTrue);
      expect(viewModel.currentUser?.id, 7);
    });

    test('login gagal saat password salah dan mengisi errorMessage', () async {
      final ok = await viewModel.login(
        email: 'zikri@email.com',
        password: 'salahpassword',
      );
      expect(ok, isFalse);
      expect(viewModel.isLoggedIn, isFalse);
      expect(viewModel.errorMessage, isNotNull);
    });

    test('register menolak password kurang dari 8 karakter atau tidak sama', () async {
      final tooShort = await viewModel.register(
        nama: 'Budi',
        username: 'budi_kos',
        email: 'budi@email.com',
        password: '123',
        confirmPassword: '123',
      );
      expect(tooShort, isFalse);
      expect(viewModel.errorMessage, contains('8 karakter'));

      final mismatch = await viewModel.register(
        nama: 'Budi',
        username: 'budi_kos',
        email: 'budi@email.com',
        password: 'password123',
        confirmPassword: 'password456',
      );
      expect(mismatch, isFalse);
      expect(viewModel.errorMessage, 'Password belum sama.');
    });

    test('updateProfileName memperbarui nama user aktif', () async {
      await viewModel.login(email: 'zikri@email.com', password: 'password123');
      final ok = await viewModel.updateProfileName('Alfi Zikri Updated');
      expect(ok, isTrue);
      expect(viewModel.currentUser?.nama, 'Alfi Zikri Updated');
    });
  });
}
