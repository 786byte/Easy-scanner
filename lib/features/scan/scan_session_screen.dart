import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/imaging/image_ops.dart';
import '../../core/l10n/strings.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../../core/widgets/busy.dart';
import '../result/pdf_result_screen.dart';
import 'models/scan_page.dart';
import 'page_editor_screen.dart';
import 'save_pdf_sheet.dart';
import 'scan_session.dart';

enum ScanStart { none, camera, gallery }

/// Collects pages (camera / gallery), lets the user edit and reorder them,
/// then saves everything as one PDF. Used by both "Scan" and "Image to PDF".
class ScanSessionScreen extends StatefulWidget {
  const ScanSessionScreen({
    super.key,
    this.start = ScanStart.none,
    this.imageToPdf = false,
    this.book = false,
    this.initialPaths = const [],
  });

  final ScanStart start;

  /// True for the "Image to PDF" tool (only changes title).
  final bool imageToPdf;

  /// Book mode: each photo is a two-page spread that gets split, flattened
  /// and cleaned of fingers.
  final bool book;

  /// Images recovered after Android killed the app during capture.
  final List<String> initialPaths;

  @override
  State<ScanSessionScreen> createState() => _ScanSessionScreenState();
}

class _ScanSessionScreenState extends State<ScanSessionScreen> {
  final _picker = ImagePicker();
  ScanSession? _session;
  bool _splitPages = true;

  /// Batch capture: photos waiting to be processed in the background.
  int _pending = 0;
  int _failed = 0;
  Future<void> _queue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final session = await ScanSession.create();
    if (!mounted) {
      session.dispose();
      return;
    }
    setState(() => _session = session);
    if (widget.initialPaths.isNotEmpty) {
      await _addFiles(widget.initialPaths.map(XFile.new).toList());
    } else if (widget.start == ScanStart.camera) {
      await _fromCamera();
    } else if (widget.start == ScanStart.gallery) {
      await _fromGallery();
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  Future<void> _fromCamera() async {
    final s = context.s;
    final batch = context.settings.batchCapture;
    var captured = 0;
    while (mounted) {
      XFile? shot;
      try {
        shot = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: kMaxSide.toDouble(),
          maxHeight: kMaxSide.toDouble(),
          imageQuality: 95,
        );
      } on PlatformException catch (e) {
        if (mounted) {
          showSnack(context, '${s.somethingWrong}: ${e.message ?? e.code}');
        }
        break;
      }
      if (shot == null || !mounted) break;
      if (!batch) {
        final pages = await _addFiles([shot]);
        // Book spreads are auto-processed; single pages open the editor.
        if (pages.length == 1 && mounted) await _edit(pages.first);
        return;
      }
      // Batch: queue this photo and reopen the camera right away.
      try {
        _enqueue(await shot.readAsBytes());
        captured++;
      } catch (_) {
        _failed++;
      }
    }
    if (captured > 0 && mounted) showSnack(context, s.capturedCount(captured));
  }

  /// Processes captured photos one by one in the background while the
  /// user keeps shooting.
  void _enqueue(Uint8List bytes) {
    final session = _session;
    if (session == null) return;
    final autoCrop = context.settings.autoCrop;
    final split = _splitPages;
    setState(() => _pending++);
    _queue = _queue.then((_) async {
      try {
        if (widget.book) {
          await session.addBookSpread(bytes, split: split);
        } else {
          await session.addImage(bytes, autoCrop: autoCrop);
        }
      } catch (_) {
        _failed++;
      }
      if (!mounted) return;
      setState(() => _pending--);
      if (_pending == 0 && _failed > 0) {
        showSnack(context, '${context.s.couldNotLoadImage} ($_failed)');
        _failed = 0;
      }
    });
  }

  Future<void> _fromGallery() async {
    final s = context.s;
    List<XFile> files;
    try {
      files = await _picker.pickMultiImage(
        maxWidth: kMaxSide.toDouble(),
        maxHeight: kMaxSide.toDouble(),
        imageQuality: 95,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        showSnack(context, '${s.somethingWrong}: ${e.message ?? e.code}');
      }
      return;
    }
    if (files.isEmpty || !mounted) return;
    await _addFiles(files);
  }

  Future<List<ScanPage>> _addFiles(List<XFile> files) async {
    final session = _session;
    if (session == null) return [];
    final s = context.s;
    final autoCrop = context.settings.autoCrop;
    final added = <ScanPage>[];
    var failed = 0;
    await runBusy(context, s.processing, (msg) async {
      for (var i = 0; i < files.length; i++) {
        if (files.length > 1) msg.value = s.processingOf(i + 1, files.length);
        try {
          final bytes = await files[i].readAsBytes();
          if (widget.book) {
            added.addAll(
              await session.addBookSpread(bytes, split: _splitPages),
            );
          } else {
            added.add(await session.addImage(bytes, autoCrop: autoCrop));
          }
        } catch (_) {
          failed++;
        }
      }
    });
    if (failed > 0 && mounted) {
      showSnack(context, '${s.couldNotLoadImage} ($failed)');
    }
    return added;
  }

  Future<void> _edit(ScanPage page) {
    return Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PageEditorScreen(session: _session!, page: page),
      ),
    );
  }

  Future<void> _rotate(ScanPage page) async {
    try {
      await _session!.rotate(page);
    } catch (_) {
      if (mounted) showSnack(context, context.s.somethingWrong);
    }
  }

  Future<void> _save() async {
    final session = _session;
    if (session == null || session.isEmpty) return;
    if (session.pages.any((p) => p.busy) || _pending > 0) return;
    final s = context.s;
    final options = await showSavePdfSheet(context);
    if (options == null || !mounted) return;
    try {
      final file = await runBusy(context, s.creatingPdf, (_) async {
        final bytes = await session.buildPdf(options.size, options.name);
        return FileStore.writePdf(options.name, bytes);
      });
      if (!mounted) return;
      final pageCount = session.pages.length;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PdfResultScreen(file: file, pageCount: pageCount),
        ),
      );
    } catch (_) {
      if (mounted) showSnack(context, s.somethingWrong);
    }
  }

  Future<bool> _confirmDiscard() async {
    final s = context.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.discardTitle),
        content: Text(s.discardMsg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.keepEditing),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.discard),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final session = _session;
    if (session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final title = widget.book
            ? s.toolBook
            : (widget.imageToPdf ? s.toolImageToPdf : s.toolScan);
        return PopScope(
          canPop: session.isEmpty && _pending == 0,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (await _confirmDiscard() && context.mounted) {
              Navigator.pop(context);
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(title),
              actions: [
                _modeToggle(s),
                if (widget.book)
                  IconButton(
                    tooltip: s.splitPages,
                    isSelected: _splitPages,
                    onPressed: () => setState(() => _splitPages = !_splitPages),
                    icon: const Icon(Icons.description_outlined),
                    selectedIcon: const Icon(Icons.auto_stories),
                  ),
              ],
              bottom: session.isEmpty && _pending == 0
                  ? null
                  : PreferredSize(
                      preferredSize: const Size.fromHeight(24),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              _pending > 0
                                  ? '${s.pagesLabel(session.pages.length)} · ${s.pendingCount(_pending)}'
                                  : '${s.pagesLabel(session.pages.length)} · ${s.dragHint}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          _pending > 0
                              ? const LinearProgressIndicator(minHeight: 2)
                              : const SizedBox(height: 2),
                        ],
                      ),
                    ),
            ),
            body: session.isEmpty && _pending == 0
                ? _empty(s)
                : _pageList(session, s),
            bottomNavigationBar: session.isEmpty && _pending == 0
                ? null
                : _bottomBar(session, s),
          ),
        );
      },
    );
  }

  /// Compact Single/Batch switch for the app bar.
  Widget _modeToggle(AppStrings s) {
    final batch = context.settings.batchCapture;
    return TextButton.icon(
      onPressed: () => context.settings.setBatchCapture(!batch),
      icon: Icon(
        batch ? Icons.burst_mode_outlined : Icons.photo_camera_outlined,
      ),
      label: Text(batch ? s.captureBatch : s.captureSingle),
    );
  }

  Widget _modeSelector(AppStrings s) {
    final batch = context.settings.batchCapture;
    return Column(
      children: [
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(s.captureSingle),
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.burst_mode_outlined),
              label: Text(s.captureBatch),
            ),
          ],
          selected: {batch},
          onSelectionChanged: (v) => context.settings.setBatchCapture(v.first),
        ),
        const SizedBox(height: 8),
        Text(
          batch ? s.batchHint : s.singleHint,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _empty(AppStrings s) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.book
                  ? Icons.auto_stories_outlined
                  : Icons.document_scanner_outlined,
              size: 96,
              color: scheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              widget.book ? s.bookHint : s.noPagesHint,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            _modeSelector(s),
            if (widget.book) ...[
              const SizedBox(height: 4),
              SwitchListTile(
                title: Text(s.splitPages),
                value: _splitPages,
                onChanged: (v) => setState(() => _splitPages = v),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _fromCamera,
                  icon: const Icon(Icons.photo_camera),
                  label: Text(s.camera),
                ),
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  onPressed: _fromGallery,
                  icon: const Icon(Icons.photo_library),
                  label: Text(s.gallery),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageList(ScanSession session, AppStrings s) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      buildDefaultDragHandles: false,
      itemCount: session.pages.length,
      onReorderItem: session.reorder,
      proxyDecorator: (child, _, _) => Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
      itemBuilder: (context, i) {
        final page = session.pages[i];
        return ReorderableDelayedDragStartListener(
          key: ValueKey(page.id),
          index: i,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _PageTile(
              page: page,
              index: i,
              strings: s,
              onEdit: () => _edit(page),
              onRotate: () => _rotate(page),
              onDelete: () => session.remove(page),
            ),
          ),
        );
      },
    );
  }

  Widget _bottomBar(ScanSession session, AppStrings s) {
    final busy = session.pages.any((p) => p.busy) || _pending > 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            IconButton.filledTonal(
              tooltip: s.camera,
              onPressed: _fromCamera,
              icon: const Icon(Icons.photo_camera),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: s.gallery,
              onPressed: _fromGallery,
              icon: const Icon(Icons.photo_library),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: busy ? null : _save,
                icon: const Icon(Icons.picture_as_pdf),
                label: Text(s.savePdf),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.page,
    required this.index,
    required this.strings,
    required this.onEdit,
    required this.onRotate,
    required this.onDelete,
  });

  final ScanPage page;
  final int index;
  final AppStrings strings;
  final VoidCallback onEdit;
  final VoidCallback onRotate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: page.busy ? null : onEdit,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Container(
                width: 76,
                height: 100,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(
                      File(page.thumbPath),
                      key: ValueKey(page.thumbPath),
                      fit: BoxFit.contain,
                      cacheWidth: 228,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
                    if (page.busy)
                      const ColoredBox(
                        color: Color(0x66000000),
                        child: Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.page(index + 1),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      filterLabel(strings, page.filter),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: strings.rotateRight,
                onPressed: page.busy ? null : onRotate,
                icon: const Icon(Icons.rotate_right),
              ),
              IconButton(
                tooltip: strings.delete,
                onPressed: page.busy ? null : onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                  child: Icon(Icons.drag_handle),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
