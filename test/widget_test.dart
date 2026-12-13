import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../testing/fakes/fake_auth_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App renders SplashScreen and navigates smoke test',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      HematEnergiApp(authRepository: FakeAuthRepository()),
    );

    expect(find.text('Hemat Energi'), findsWidgets);
    expect(find.text('Pakai listrik lebih bijak.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('Selamat datang'), findsOneWidget);
    expect(find.text('Kelola listrikmu dengan lebih mudah.'), findsOneWidget);
  });
}
