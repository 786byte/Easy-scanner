import 'package:material_ui/material_ui.dart';

import 'core/settings/settings_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_screen.dart';

/// Lets screens know when they become visible again (see HomeScreen).
final routeObserver = RouteObserver<ModalRoute<void>>();

class ScanKitApp extends StatelessWidget {
  const ScanKitApp({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      controller: settings,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          title: 'ScanKit',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: settings.themeMode,
          locale: settings.locale,
          supportedLocales: const [Locale('en'), Locale('bn')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          navigatorObservers: [routeObserver],
          home: const HomeScreen(),
        ),
      ),
    );
  }
}
