import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/browser_provider.dart';
import 'screens/browser_screen.dart';
import 'models/browser_models.dart';

void main() => runApp(
  ChangeNotifierProvider(
    create: (_) => BrowserProvider(),
    child: const NexoraApp(),
  ),
);

class NexoraApp extends StatelessWidget {
  const NexoraApp({super.key});
  @override
  Widget build(BuildContext context) => Consumer<BrowserProvider>(
    builder: (context, browser, _) {
      return MaterialApp(
        title: 'Nexora',
        debugShowCheckedModeBanner: false,
        themeMode: switch (browser.themeMode) {
          AppThemeMode.light => ThemeMode.light,
          AppThemeMode.dark => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff5264df)),
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xfff7f8fc),
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xffa8b2ff),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const BrowserScreen(),
      );
    },
  );
}
