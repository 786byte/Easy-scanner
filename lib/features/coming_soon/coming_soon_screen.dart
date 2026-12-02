import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';

/// Placeholder for tools planned in Phase 2 / 3.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 80, color: scheme.primary),
              const SizedBox(height: 16),
              Text(
                s.comingSoonTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(s.comingSoonMsg, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
