import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/settings/settings_controller.dart';
import 'core/storage/file_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsController.load();
  // Remove leftovers of scan sessions that were never finished.
  FileStore.cleanStaleSessions();
  runApp(ScanKitApp(settings: settings));
}
