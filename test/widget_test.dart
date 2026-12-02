import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scankit/app.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsController.load();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ScanKitApp(settings: settings));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('home shows all tools and toggles language', (tester) async {
    await pumpApp(tester, const Size(360, 780));
    for (final t in ['Scan', 'Image to PDF', 'Merge', 'Split']) {
      expect(find.text(t), findsOneWidget);
    }
    await tester.tap(find.text('বাংলা'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('স্ক্যান'), findsOneWidget);
    expect(find.text('ছবি থেকে পিডিএফ'), findsOneWidget);
  });

  testWidgets('home has no overflow on a small phone in Bangla', (
    tester,
  ) async {
    await pumpApp(tester, const Size(320, 640));
    await tester.tap(find.text('বাংলা'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('coming soon tool opens placeholder', (tester) async {
    await pumpApp(tester, const Size(360, 780));
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(find.text('Coming soon'), findsOneWidget);
  });

  testWidgets('settings sheet switches to dark mode', (tester) async {
    await pumpApp(tester, const Size(360, 780));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });
}
