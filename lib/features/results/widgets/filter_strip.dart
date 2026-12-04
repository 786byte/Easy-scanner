import 'package:material_ui/material_ui.dart';

import '../../../core/imaging/image_ops.dart';
import '../../../core/l10n/strings.dart';
import '../../../core/settings/settings_controller.dart';

/// Filters offered in the results screen, in display order.
const kStripFilters = [
  PageFilter.original,
  PageFilter.enhance, // Magic Color
  PageFilter.crisp, // Enhance
  PageFilter.brighten, // No Shadow
  PageFilter.bw,
];

String stripFilterLabel(AppStrings s, PageFilter f) => switch (f) {
  PageFilter.original => s.filterOriginal,
  PageFilter.enhance => s.filterEnhance,
  PageFilter.crisp => s.filterCrisp,
  PageFilter.brighten => s.filterNoShadow,
  PageFilter.bw => s.filterBw,
  PageFilter.grayscale => s.filterGray,
};

IconData _icon(PageFilter f) => switch (f) {
  PageFilter.original => Icons.image_outlined,
  PageFilter.enhance => Icons.auto_awesome,
  PageFilter.crisp => Icons.tune,
  PageFilter.brighten => Icons.wb_sunny_outlined,
  PageFilter.bw => Icons.contrast,
  PageFilter.grayscale => Icons.gradient,
};

class FilterStrip extends StatelessWidget {
  const FilterStrip({
    super.key,
    required this.selected,
    required this.applyAll,
    required this.onSelected,
    required this.onApplyAllChanged,
    this.showApplyAll = true,
  });

  final PageFilter selected;
  final bool applyAll;
  final bool showApplyAll;
  final ValueChanged<PageFilter> onSelected;
  final ValueChanged<bool> onApplyAllChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final f in kStripFilters)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    avatar: Icon(_icon(f), size: 18),
                    label: Text(stripFilterLabel(s, f)),
                    selected: selected == f,
                    onSelected: (_) => onSelected(f),
                  ),
                ),
            ],
          ),
        ),
        if (showApplyAll)
          SwitchListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            secondary: const Icon(Icons.done_all),
            title: Text(s.applyToAll),
            value: applyAll,
            onChanged: onApplyAllChanged,
          ),
      ],
    );
  }
}
