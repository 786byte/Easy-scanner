import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';

/// Holds user preferences (theme + language) and persists them locally.
class SettingsController extends ChangeNotifier {
  SettingsController._(this._prefs, this._themeMode, this._languageCode);

  static const _kTheme = 'theme_mode';
  static const _kLang = 'language';

  final SharedPreferences _prefs;
  ThemeMode _themeMode;
  String _languageCode;

  static Future<SettingsController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_kTheme) ?? ThemeMode.system.index;
    final lang = prefs.getString(_kLang) ?? 'en';
    return SettingsController._(
      prefs,
      ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)],
      lang == 'bn' ? 'bn' : 'en',
    );
  }

  ThemeMode get themeMode => _themeMode;
  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);
  AppStrings get strings => AppStrings.of(_languageCode);

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _prefs.setInt(_kTheme, mode.index);
  }

  Future<void> setLanguage(String code) async {
    if (code == _languageCode) return;
    _languageCode = code;
    notifyListeners();
    await _prefs.setString(_kLang, code);
  }

  Future<void> toggleLanguage() =>
      setLanguage(_languageCode == 'en' ? 'bn' : 'en');
}

/// Makes [SettingsController] available to the widget tree.
class SettingsScope extends InheritedNotifier<SettingsController> {
  const SettingsScope({
    super.key,
    required SettingsController controller,
    required super.child,
  }) : super(notifier: controller);

  static SettingsController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SettingsScope>();
    assert(scope != null, 'SettingsScope not found');
    return scope!.notifier!;
  }
}

extension SettingsContext on BuildContext {
  SettingsController get settings => SettingsScope.of(this);
  AppStrings get s => SettingsScope.of(this).strings;
}
