import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/settings/settings_controller.dart';
import '../../document/scan_document.dart';

/// All pages as a grid: long-press and drag to reorder, ✕ to delete, tap to
/// open. Pops with the index of the tapped page.
class PageGridScreen extends StatelessWidget {
  const PageGridScreen({super.key, required this.doc});

  final ScanDocument doc;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return ChangeNotifierProvider.value(
      value: doc,
      child: Consumer<ScanDocument>(
        builder: (context, doc, _) => Scaffold(
          appBar: AppBar(
            title: Text('${s.allPages} · ${s.pagesLabel(doc.pages.length)}'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  s.dragToReorder,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 140,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: doc.pages.length,
                  itemBuilder: (context, i) => _Cell(doc: doc, index: i),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.doc, required this.index});

  final ScanDocument doc;
  final int index;

  @override
  Widget build(BuildContext context) {
    final page = doc.pages[index];
    final tile = _Thumb(page: page, number: index + 1);
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => d.data != index,
      onAcceptWithDetails: (d) => doc.movePage(d.data, index),
      builder: (context, candidates, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            width: 3,
            color: candidates.isNotEmpty
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
          ),
        ),
        child: LongPressDraggable<int>(
          data: index,
          feedback: SizedBox(
            width: 110,
            height: 150,
            child: Material(elevation: 8, child: tile),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: tile),
          child: GestureDetector(
            onTap: () => Navigator.pop(context, index),
            child: Stack(
              fit: StackFit.expand,
              children: [
                tile,
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: context.s.delete,
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => doc.removePage(page),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.page, required this.number});

  final DocPage page;
  final int number;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final thumb = page.thumbPath;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumb != null)
            Image.file(
              File(thumb),
              key: ValueKey(thumb),
              fit: BoxFit.contain,
              cacheWidth: 240,
              gaplessPlayback: true,
            )
          else if (page.status == PageStatus.failed)
            Icon(Icons.error_outline, color: scheme.error)
          else
            const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$number',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
