import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/imaging/image_ops.dart';
import '../../core/l10n/strings.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../../core/widgets/busy.dart';
import '../camera/camera_screen.dart';
import '../crop/crop_screen.dart';
import '../document/scan_document.dart';
import '../result/pdf_result_screen.dart';
import '../scan/save_pdf_sheet.dart';
import 'widgets/filter_strip.dart';
import 'widgets/page_grid_screen.dart';

/// Results carousel (page 1/N). Pages still processing show
/// "Cropping Image..." and update live; finished pages can be edited
/// meanwhile. Owns the [ScanDocument]: closing this screen deletes the temp
/// files (after saving or discarding).
class ResultsScreen extends StatefulWidget {
  const ResultsScreen({
    super.key,
    required this.doc,
    this.book = false,
    this.initialPage = 0,
  });

  final ScanDocument doc;
  final bool book;
  final int initialPage;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  late final PageController _pages = PageController(
    initialPage: widget.initialPage,
  );
  late int _index = widget.initialPage;
  bool _showFilters = false;
  bool _applyAll = false;
  bool _comparing = false;

  ScanDocument get doc => widget.doc;

  @override
  void dispose() {
    _pages.dispose();
    doc.close(); // saved or discarded: free every temp file
    super.dispose();
  }

  DocPage? get _current {
    if (doc.pages.isEmpty) return null;
    return doc.pages[_index.clamp(0, doc.pages.length - 1)];
  }

  void _jumpTo(int i) {
    if (!_pages.hasClients) return;
    _pages.jumpToPage(i.clamp(0, math.max(0, doc.pages.length - 1)));
  }

  // ------------------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------------------

  Future<void> _addPages() async {
    final before = doc.pages.length;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScreen(
          doc: doc,
          book: widget.book,
          purpose: CameraPurpose.addMore,
        ),
      ),
    );
    if (mounted && doc.pages.length > before) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpTo(before));
    }
  }

  Future<void> _retake(DocPage page) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScreen(
          doc: doc,
          book: page.capture.book,
          purpose: CameraPurpose.retake,
          retakePage: page,
        ),
      ),
    );
  }

  Future<void> _crop(DocPage page) => CropScreen.open(context, doc, page);

  Future<void> _openGrid() async {
    final i = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => PageGridScreen(doc: doc)),
    );
    if (i != null && mounted) _jumpTo(i);
  }

  void _selectFilter(DocPage page, PageFilter f) {
    if (_applyAll) {
      doc.applyFilterToAll(f, current: page);
    } else {
      doc.setFilter(page, f);
    }
  }

  void _toggleApplyAll(DocPage page, bool on) {
    setState(() => _applyAll = on);
    if (on) doc.applyFilterToAll(page.spec.filter, current: page);
  }

  Future<void> _save() async {
    final s = context.s;
    if (doc.failedCount > 0) {
      final go = await _confirm(
        title: s.pageFailed,
        message: s.skippedFailed(doc.failedCount),
        ok: s.save,
      );
      if (!go || !mounted) return;
    }
    final options = await showSavePdfSheet(context);
    if (options == null || !mounted) return;
    try {
      final file = await runBusy(context, s.processingOverlay, (msg) async {
        if (doc.busyCount > 0) {
          msg.value = s.finishing(doc.busyCount);
          await doc.waitIdle();
        }
        final bytes = await doc.buildPdf(
          size: options.size,
          title: options.name,
          onProgress: (d, t) => msg.value = s.savingPage(math.min(d + 1, t), t),
        );
        return FileStore.writePdf(options.name, bytes);
      });
      if (!mounted) return;
      final count = doc.pages.where((p) => p.prepared).length;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PdfResultScreen(file: file, pageCount: count),
        ),
      );
    } catch (_) {
      if (mounted) showSnack(context, s.saveFailed);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String ok,
  }) async {
    final s = context.s;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _leave() async {
    if (doc.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final s = context.s;
    final discard = await _confirm(
      title: s.discardTitle,
      message: s.discardMsg,
      ok: s.discard,
    );
    if (discard && mounted) Navigator.pop(context);
  }

  // ------------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return ChangeNotifierProvider.value(
      value: doc,
      child: Consumer<ScanDocument>(
        builder: (context, doc, _) {
          final pages = doc.pages;
          if (_index >= pages.length && pages.isNotEmpty) {
            _index = pages.length - 1;
          }
          final page = _current;
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _leave();
            },
            child: Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  tooltip: s.close,
                  onPressed: _leave,
                  icon: const Icon(Icons.close),
                ),
                centerTitle: true,
                title: Text(
                  pages.isEmpty ? '' : s.pageOf(_index + 1, pages.length),
                ),
                actions: [
                  IconButton(
                    tooltip: s.allPages,
                    onPressed: pages.isEmpty ? null : _openGrid,
                    icon: const Icon(Icons.grid_view),
                  ),
                  IconButton(
                    tooltip: s.addPage,
                    onPressed: _addPages,
                    icon: const Icon(Icons.add_a_photo_outlined),
                  ),
                ],
              ),
              body: pages.isEmpty
                  ? _empty(s)
                  : Column(
                      children: [
                        Expanded(child: _carousel(pages)),
                        if (_showFilters && page != null)
                          FilterStrip(
                            selected: page.spec.filter,
                            applyAll: _applyAll,
                            showApplyAll: pages.length > 1,
                            onSelected: (f) => _selectFilter(page, f),
                            onApplyAllChanged: (v) => _toggleApplyAll(page, v),
                          ),
                      ],
                    ),
              bottomNavigationBar: page == null ? null : _bottomBar(s, page),
            ),
          );
        },
      ),
    );
  }

  Widget _empty(AppStrings s) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.noPagesLeft, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _addPages,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(s.addPage),
          ),
        ],
      ),
    ),
  );

  Widget _carousel(List<DocPage> pages) {
    return Stack(
      children: [
        PageView.builder(
          controller: _pages,
          itemCount: pages.length,
          onPageChanged: (i) => setState(() {
            _index = i;
            _comparing = false;
          }),
          itemBuilder: (context, i) => _PageView(
            key: ValueKey(pages[i].id),
            page: pages[i],
            comparing: _comparing && i == _index,
            onRetry: () => doc.retry(pages[i]),
          ),
        ),
        if (_current?.resultPath != null)
          Positioned(
            right: 16,
            bottom: 16,
            child: _CompareButton(
              onChanged: (v) => setState(() => _comparing = v),
            ),
          ),
      ],
    );
  }

  Widget _bottomBar(AppStrings s, DocPage page) {
    final ready = page.prepared;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
        child: Row(
          children: [
            _BarButton(
              icon: Icons.replay,
              label: s.retake,
              onTap: () => _retake(page),
            ),
            _BarButton(
              icon: Icons.rotate_left,
              label: s.rotateLeft,
              onTap: ready ? () => doc.rotateLeft(page) : null,
            ),
            _BarButton(
              icon: Icons.auto_fix_high,
              label: s.filter,
              selected: _showFilters,
              onTap: () => setState(() => _showFilters = !_showFilters),
            ),
            _BarButton(
              icon: Icons.crop,
              label: s.crop,
              onTap: ready ? () => _crop(page) : null,
            ),
            const SizedBox(width: 4),
            FilledButton.icon(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(Icons.check),
              label: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}

/// One page in the carousel.
class _PageView extends StatelessWidget {
  const _PageView({
    super.key,
    required this.page,
    required this.comparing,
    required this.onRetry,
  });

  final DocPage page;
  final bool comparing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    final result = page.resultPath;

    if (comparing && page.capture.prepared) {
      return Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: RotatedBox(
                  quarterTurns: page.spec.rotation ~/ 90,
                  child: Image.file(
                    File(page.capture.previewPath),
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(child: Chip(label: Text(s.originalLabel))),
          ),
        ],
      );
    }

    if (result != null) {
      return Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              maxScale: 4,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Image.file(
                      File(result),
                      key: ValueKey(result),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (page.busy)
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: LinearProgressIndicator(minHeight: 3),
            ),
        ],
      );
    }

    if (page.status == PageStatus.failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 56, color: scheme.error),
            const SizedBox(height: 12),
            Text(s.pageFailed),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(s.retry),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(s.croppingImage),
        ],
      ),
    );
  }
}

/// Hold to see the original photo, release to see the result.
class _CompareButton extends StatelessWidget {
  const _CompareButton({required this.onChanged});

  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    return Listener(
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: Tooltip(
        message: s.compare,
        child: Material(
          color: scheme.secondaryContainer,
          shape: const StadiumBorder(),
          elevation: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.compare,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 6),
                Text(
                  s.compare,
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = onTap == null
        ? scheme.onSurface.withValues(alpha: 0.38)
        : (selected ? scheme.primary : scheme.onSurface);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
