import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';

/// Holds user preferences (theme + language) and persists them locally.
class SettingsController extends ChangeNotifier {
  SettingsController._(
    this._prefs,
    this._themeMode,
    this._languageCode,
    this._autoCrop,
    this._batchCapture,
  );

  static const _kTheme = 'theme_mode';
  static const _kLang = 'language';
  static const _kAutoCrop = 'auto_crop';
  static const _kBatch = 'batch_capture';

  final SharedPreferences _prefs;
  ThemeMode _themeMode;
  String _languageCode;
  bool _autoCrop;
  bool _batchCapture;

  static Future<SettingsController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_kTheme) ?? ThemeMode.system.index;
    final lang = prefs.getString(_kLang) ?? 'en';
    return SettingsController._(
      prefs,
      ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)],
      lang == 'bn' ? 'bn' : 'en',
      prefs.getBool(_kAutoCrop) ?? true,
      prefs.getBool(_kBatch) ?? false,
    );
  }

  /// Detect page edges automatically when a page is added.
  bool get autoCrop => _autoCrop;

  Future<void> setAutoCrop(bool value) async {
    if (value == _autoCrop) return;
    _autoCrop = value;
    notifyListeners();
    await _prefs.setBool(_kAutoCrop, value);
  }

  /// Batch capture: the camera reopens after every photo.
  bool get batchCapture => _batchCapture;

  Future<void> setBatchCapture(bool value) async {
    if (value == _batchCapture) return;
    _batchCapture = value;
    notifyListeners();
    await _prefs.setBool(_kBatch, value);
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
