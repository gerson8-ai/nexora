import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nexora/main.dart';
import 'package:nexora/providers/browser_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Nexora start page renders', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BrowserProvider(),
        child: const NexoraApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nexora'), findsOneWidget);
    expect(find.text('A quieter way to explore.'), findsOneWidget);
  });
}
