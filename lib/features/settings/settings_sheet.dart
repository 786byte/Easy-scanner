import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';

Future<void> showSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final settings = context.settings;
    final s = settings.strings;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.settings, style: text.titleLarge),
              const SizedBox(height: 20),
              Text(s.theme, style: text.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: const Icon(Icons.brightness_auto),
                    label: Text(s.themeSystem),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: const Icon(Icons.light_mode),
                    label: Text(s.themeLight),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: const Icon(Icons.dark_mode),
                    label: Text(s.themeDark),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (v) => settings.setThemeMode(v.first),
              ),
              const SizedBox(height: 20),
              Text(s.language, style: text.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'en', label: Text('English')),
                  ButtonSegment(value: 'bn', label: Text('বাংলা')),
                ],
                selected: {settings.languageCode},
                onSelectionChanged: (v) => settings.setLanguage(v.first),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.autoCrop),
                subtitle: Text(s.autoCropDesc),
                value: settings.autoCrop,
                onChanged: settings.setAutoCrop,
              ),
              const SizedBox(height: 8),
              Text(s.cameraSection, style: text.labelLarge),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.haptics),
                value: settings.haptics,
                onChanged: settings.setHaptics,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.shutterSoundLabel),
                value: settings.shutterSound,
                onChanged: settings.setShutterSound,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.autoCapture),
                subtitle: Text(s.autoCaptureDesc),
                value: false,
                onChanged: null, // planned
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.pageLimit),
                trailing: DropdownButton<int>(
                  value: settings.pageLimit,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final n in SettingsController.pageLimits)
                      DropdownMenuItem(value: n, child: Text('$n')),
                  ],
                  onChanged: (v) {
                    if (v != null) settings.setPageLimit(v);
                  },
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'ScanKit 1.4.0\n${s.offlineNote}',
                textAlign: TextAlign.center,
                style: text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
