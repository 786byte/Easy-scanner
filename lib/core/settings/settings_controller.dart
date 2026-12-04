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
  );

  static const _kTheme = 'theme_mode';
  static const _kLang = 'language';
  static const _kAutoCrop = 'auto_crop';
  static const _kFlash = 'camera_flash';
  static const _kGrid = 'camera_grid';
  static const _kHaptics = 'camera_haptics';
  static const _kSound = 'camera_sound';
  static const _kPageLimit = 'page_limit';
  static const _kAutoCapture = 'auto_capture';
  static const _kBatchMode = 'capture_batch';

  /// Choices offered for the page limit.
  static const pageLimits = [50, 100, 200, 500];

  final SharedPreferences _prefs;
  ThemeMode _themeMode;
  String _languageCode;
  bool _autoCrop;

  static Future<SettingsController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_kTheme) ?? ThemeMode.system.index;
    final lang = prefs.getString(_kLang) ?? 'en';
    return SettingsController._(
      prefs,
      ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)],
      lang == 'bn' ? 'bn' : 'en',
      prefs.getBool(_kAutoCrop) ?? true,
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

  // --- Camera -------------------------------------------------------------

  /// 'off', 'auto' or 'on'. The last used mode is remembered.
  String get flashMode {
    final v = _prefs.getString(_kFlash);
    return (v == 'auto' || v == 'on') ? v! : 'off';
  }

  Future<void> setFlashMode(String mode) => _setString(_kFlash, mode);

  /// Batch (true): shutter returns instantly, pages are queued.
  /// Single (false): each photo goes straight to the crop screen.
  bool get batchMode => _prefs.getBool(_kBatchMode) ?? true;
  Future<void> setBatchMode(bool v) => _setBool(_kBatchMode, v);

  bool get grid => _prefs.getBool(_kGrid) ?? false;
  Future<void> setGrid(bool v) => _setBool(_kGrid, v);

  bool get haptics => _prefs.getBool(_kHaptics) ?? true;
  Future<void> setHaptics(bool v) => _setBool(_kHaptics, v);

  bool get shutterSound => _prefs.getBool(_kSound) ?? true;
  Future<void> setShutterSound(bool v) => _setBool(_kSound, v);

  /// Maximum pages in one scan.
  int get pageLimit {
    final v = _prefs.getInt(_kPageLimit) ?? 100;
    return pageLimits.contains(v) ? v : 100;
  }

  Future<void> setPageLimit(int v) async {
    await _prefs.setInt(_kPageLimit, v);
    notifyListeners();
  }

  /// Planned: capture automatically when the page is steady. Off for now.
  bool get autoCapture => _prefs.getBool(_kAutoCapture) ?? false;
  Future<void> setAutoCapture(bool v) => _setBool(_kAutoCapture, v);

  Future<void> _setBool(String key, bool v) async {
    await _prefs.setBool(key, v);
    notifyListeners();
  }

  Future<void> _setString(String key, String v) async {
    await _prefs.setString(key, v);
    notifyListeners();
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

  /// Reads settings without listening (safe in initState and callbacks).
  SettingsController get readSettings =>
      getInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
  AppStrings get s => SettingsScope.of(this).strings;
}
