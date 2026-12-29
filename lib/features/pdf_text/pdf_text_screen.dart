import 'dart:io';

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../../core/l10n/strings.dart';
import '../../core/ocr/ocr_job.dart';
import '../../core/ocr/ocr_models.dart';
import '../../core/pdftext/pdf_classifier.dart';
import '../../core/pdftext/pdfium_text_reader.dart';
import '../../core/platform/native_bridge.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../../core/widgets/busy.dart';
import 'output_target.dart';
import 'pdf_text_controller.dart';

/// PDF to Text / Markdown (Step 1: direct text extraction; OCR in Step 2).
class PdfTextScreen extends StatefulWidget {
  const PdfTextScreen({super.key, this.controller});

  /// For tests.
  final PdfTextController? controller;

  @override
  State<PdfTextScreen> createState() => _PdfTextScreenState();
}

class _PdfTextScreenState extends State<PdfTextScreen> {
  late final PdfTextController c = widget.controller ?? PdfTextController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void initState() {
    super.initState();
    c.init();
  }

  @override
  void dispose() {
    if (widget.controller == null) c.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  // ----------------------------------------------------------------------
  // Actions
  // ----------------------------------------------------------------------

  Future<void> _pickFromPhone() async {
    final s = context.s;
    try {
      final picked = await runBusy(
        context,
        s.processing,
        (_) => NativeFiles.pickPdf(),
      );
      if (picked == null || !mounted) return;
      await c.load(
        PdfTextSource(
          path: picked.cachePath,
          name: picked.name,
          size: picked.size,
          uri: picked.uri,
          defaultFolder: picked.defaultFolder,
          isCacheCopy: true,
        ),
      );
      _syncRangeFields();
    } catch (_) {
      if (mounted) showSnack(context, s.pdfDamaged);
    }
  }

  Future<void> _pickFromApp() async {
    final s = context.s;
    final files = await FileStore.listPdfs();
    if (!mounted) return;
    final file = await showModalBottomSheet<File>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: files.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(s.noFilesYet, textAlign: TextAlign.center),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final f in files)
                    ListTile(
                      leading: const Icon(Icons.picture_as_pdf),
                      title: Text(
                        FileStore.fileName(f.path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(formatSize(f.lengthSync())),
                      onTap: () => Navigator.pop(ctx, f),
                    ),
                ],
              ),
      ),
    );
    if (file == null || !mounted) return;
    await c.load(
      PdfTextSource(
        path: file.path,
        name: FileStore.fileName(file.path),
        size: file.lengthSync(),
        fromApp: true,
      ),
    );
    _syncRangeFields();
  }

  void _syncRangeFields() {
    _from.text = '${c.from}';
    _to.text = '${c.to}';
  }

  void _onRangeChanged() {
    c.setRange(int.tryParse(_from.text) ?? 0, int.tryParse(_to.text) ?? 0);
  }

  Future<void> _convert() async {
    final started = await c.start(context.s);
    if (!started && mounted) showSnack(context, context.s.askFolderHint);
  }

  Future<void> _ocr() async {
    await c.startOcrSetup();
    _syncRangeFields();
  }

  Future<void> _startOcr() async {
    final started = await c.startOcr(context.s);
    if (!started && mounted) showSnack(context, context.s.askFolderHint);
  }

  String _mb(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} MB';

  String _modelErrorText(AppStrings s, Object e) {
    final msg = '$e';
    if (msg.contains('No internet')) return s.noInternet;
    if (msg.contains('not a valid') || msg.contains('no model')) {
      return s.badModelFile;
    }
    return s.downloadFailed;
  }

  Future<void> _leave() async {
    if (!c.isRunning) {
      Navigator.pop(context);
      return;
    }
    final s = context.s;
    final stop = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.stopConvertTitle),
        content: Text(s.stopConvertMsg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.keepGoing),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.stop),
          ),
        ],
      ),
    );
    if (stop == true) c.cancel();
  }

  Future<void> _open(LocatedSink? sink, String mime) async {
    if (sink == null) return;
    final uri = sink.uri, path = sink.path;
    var ok = false;
    if (uri != null) {
      ok = await NativeFiles.openUri(uri, mime);
    } else if (path != null) {
      ok = (await OpenFilex.open(path, type: mime)).type == ResultType.done;
    }
    if (!ok && mounted) showSnack(context, context.s.noViewerApp);
  }

  // ----------------------------------------------------------------------
  // UI
  // ----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => PopScope(
        canPop: !c.isRunning,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: Scaffold(
          appBar: AppBar(title: Text(s.toolPdfText)),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (c.stage == PdfTextStage.pick) ...[
                  for (final job in c.pendingJobs) _pendingJobCard(s, job),
                  ..._pickSection(s),
                ],
                if (c.source != null) _sourceCard(s),
                if (c.stage == PdfTextStage.checking) _checkingCard(s),
                if (c.stage == PdfTextStage.error) _errorCard(s),
                if (c.check != null &&
                    c.stage != PdfTextStage.checking &&
                    c.stage != PdfTextStage.error)
                  _checkCard(s, c.check!),
                if (c.stage == PdfTextStage.checked &&
                    c.check?.kind == PdfTextKind.goodUnicode) ...[
                  _rangeCard(s),
                  _targetCard(s),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: c.canConvert ? _convert : null,
                    icon: const Icon(Icons.text_snippet_outlined),
                    label: Text(s.startConvert),
                  ),
                ],
                if (c.stage == PdfTextStage.ocrSetup) ...[
                  if (!c.modelsReady) _modelsCard(s),
                  if (c.modelsReady) ...[
                    _modelsReadyRow(s),
                    if (c.ocrJob == null) ...[_rangeCard(s), _targetCard(s)],
                    const SizedBox(height: 12),
                    Text(
                      s.ocrSlowNote,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: c.canStartOcr || c.ocrJob != null
                          ? _startOcr
                          : null,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(c.ocrJob == null ? s.startOcr : s.resume),
                    ),
                  ],
                ],
                if (c.stage == PdfTextStage.running) _progressCard(s),
                if (c.stage == PdfTextStage.paused) _pausedCard(s),
                if (c.stage == PdfTextStage.finished) _doneCard(s),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _pickSection(AppStrings s) => [
    const SizedBox(height: 8),
    Icon(
      Icons.text_snippet_outlined,
      size: 72,
      color: Theme.of(context).colorScheme.primary,
    ),
    const SizedBox(height: 12),
    Text(s.pdfTextIntro, textAlign: TextAlign.center),
    const SizedBox(height: 24),
    FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: _pickFromPhone,
      icon: const Icon(Icons.folder_open),
      label: Text(s.pdfFromPhone),
    ),
    const SizedBox(height: 12),
    OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: _pickFromApp,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: Text(s.pdfFromApp),
    ),
  ];

  Widget _card({required Widget child, Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Card(
      color: color,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );

  Widget _sourceCard(AppStrings s) {
    final src = c.source!;
    final meta = [
      formatSize(src.size),
      if (c.pageCount > 0) s.pagesLabel(c.pageCount),
    ].join(' · ');
    return _card(
      child: Row(
        children: [
          Icon(
            Icons.picture_as_pdf,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  src.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(meta, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (!c.isRunning)
            TextButton(onPressed: c.reset, child: Text(s.change)),
        ],
      ),
    );
  }

  Widget _checkingCard(AppStrings s) => _card(
    child: Row(
      children: [
        const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(s.checkingPages)),
      ],
    ),
  );

  Widget _errorCard(AppStrings s) => _card(
    color: Theme.of(context).colorScheme.errorContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          c.openError == PdfOpenError.password ? s.pdfPassword : s.pdfDamaged,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: c.reset, child: Text(s.convertAnother)),
      ],
    ),
  );

  Widget _checkCard(AppStrings s, PdfCheckResult r) {
    final scheme = Theme.of(context).colorScheme;
    final good = r.kind == PdfTextKind.goodUnicode;
    final reason = switch (r.reason) {
      PdfCheckReason.legacyBanglaFont => s.reasonLegacy,
      PdfCheckReason.privateUseGlyphs => s.reasonPua,
      PdfCheckReason.replacementChars => s.reasonFffd,
      PdfCheckReason.noTextLayer => s.reasonScanned,
      PdfCheckReason.mostlyImages => s.reasonMostlyImages,
      _ => null,
    };
    return _card(
      color: good ? null : scheme.tertiaryContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                good ? Icons.check_circle : Icons.warning_amber_rounded,
                color: good
                    ? Colors.green.shade600
                    : scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  good ? s.textIsClean : s.needsOcr,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (reason != null) ...[const SizedBox(height: 8), Text(reason)],
          if (good && !r.profile.isLogical) ...[
            const SizedBox(height: 8),
            Text(
              s.orderFixedNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (r.sample.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(s.sampleLabel, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                r.sample,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (!good && c.stage == PdfTextStage.checked) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _ocr,
              icon: const Icon(Icons.document_scanner_outlined),
              label: Text(s.continueOcr),
            ),
          ],
        ],
      ),
    );
  }

  Widget _rangeCard(AppStrings s) {
    Widget field(TextEditingController ctl, String label) => Expanded(
      child: TextField(
        controller: ctl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (_) => _onRangeChanged(),
      ),
    );
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.pagesToConvert, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: true,
                label: Text('${s.allPagesOpt} (${c.pageCount})'),
              ),
              ButtonSegment(value: false, label: Text(s.rangeOpt)),
            ],
            selected: {c.allPages},
            onSelectionChanged: (v) {
              c.setAllPages(v.first);
              if (!v.first) _onRangeChanged();
            },
          ),
          if (!c.allPages) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                field(_from, s.fromLabel),
                const SizedBox(width: 12),
                field(_to, s.toLabel),
              ],
            ),
            if (c.rangeError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s.invalidRange(c.pageCount),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _targetCard(AppStrings s) {
    final t = c.target;
    final (title, subtitle) = switch (t) {
      SharedFolderTarget(:final sameAsPdf, :final label) when sameAsPdf => (
        s.sameFolderAsPdf,
        label,
      ),
      SharedFolderTarget(:final label) => (label, null),
      AskFolderTarget() => (s.sameFolderAsPdf, s.askFolderHint),
      LocalFolderTarget(:final label) => (label, null),
      null => (s.chooseFolder, null),
    };
    final base = c.source!.baseName;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.saveTo, style: Theme.of(context).textTheme.titleSmall),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.folder_outlined),
            title: Text(title),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: TextButton(
              onPressed: c.chooseFolder,
              child: Text(s.change),
            ),
          ),
          Text(
            '$base.md  ·  $base.txt',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _progressCard(AppStrings s) {
    final p = c.progress;
    final remaining = p?.remaining;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: p?.fraction, minHeight: 6),
          const SizedBox(height: 12),
          Text(
            p == null ? s.processing : s.convertingPage(p.page, c.lastPage),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (remaining != null)
            Text(
              s.timeLeft(formatEta(remaining)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 8),
          Text(s.backgroundNote, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: c.cancel,
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(s.cancel),
          ),
        ],
      ),
    );
  }

  Widget _doneCard(AppStrings s) {
    final r = c.result;
    final scheme = Theme.of(context).colorScheme;
    if (r == null && c.ocrJob != null) {
      return _card(
        color: scheme.errorContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.ocrFailedResumable),
            if (c.runError != null)
              Text(
                '${c.runError}',
                maxLines: 3,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => c.resume(c.ocrJob!, s),
              child: Text(s.resume),
            ),
          ],
        ),
      );
    }
    if (r == null || (c.runError != null && r.pagesWritten == 0)) {
      return _card(
        color: scheme.errorContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.convertFailed,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (c.runError != null) Text('${c.runError}', maxLines: 3),
            TextButton(onPressed: c.reset, child: Text(s.convertAnother)),
          ],
        ),
      );
    }
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                r.ok ? Icons.check_circle : Icons.info_outline,
                color: r.ok ? Colors.green.shade600 : scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r.cancelled
                      ? s.stoppedAt(r.firstPage, r.lastWritten)
                      : s.savedPages(r.pagesWritten),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (r.emptyPages.isNotEmpty && !c.ocrMode) ...[
            const SizedBox(height: 8),
            Text(s.emptyPagesNote(formatPageList(r.emptyPages))),
          ],
          if (c.ocrMode) ..._confidenceSummary(s, r.lowConfidence),
          const SizedBox(height: 12),
          for (final (sink, mime, label) in [
            (c.mdSink, 'text/markdown', s.openMd),
            (c.txtSink, 'text/plain', s.openTxt),
          ])
            if (sink != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined),
                title: Text(
                  sink.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => _open(sink, mime),
                  child: Text(label),
                ),
              ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: c.reset, child: Text(s.convertAnother)),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------
  // OCR widgets
  // ----------------------------------------------------------------------

  Widget _pendingJobCard(AppStrings s, OcrJob job) => _card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.history),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.unfinishedJob(job.sourceName, job.doneCount, job.total),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => c.discardJob(job),
              child: Text(s.discard),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => c.resume(job, s),
              child: Text(s.resume),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _modelsCard(AppStrings s) {
    final best = downloadSize(OcrModelSet.best);
    final fast = downloadSize(OcrModelSet.fast);
    final p = c.modelProgress;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.ocrModelsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(s.ocrModelsBody(_mb(best))),
          const SizedBox(height: 12),
          if (p != null) ...[
            LinearProgressIndicator(value: p.$2 == 0 ? null : p.$1 / p.$2),
            const SizedBox(height: 6),
            Text(s.downloadedOf(_mb(p.$1), _mb(p.$2))),
            const SizedBox(height: 6),
            OutlinedButton(onPressed: c.cancelDownload, child: Text(s.cancel)),
          ] else ...[
            FilledButton.icon(
              onPressed: () => c.downloadModels(OcrModelSet.best),
              icon: const Icon(Icons.download),
              label: Text(s.downloadSizeBtn(_mb(best))),
            ),
            TextButton(
              onPressed: () => c.downloadModels(OcrModelSet.fast),
              child: Text(s.smallerModels(_mb(fast))),
            ),
            const Divider(),
            OutlinedButton.icon(
              onPressed: c.importModels,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(s.importModels),
            ),
            const SizedBox(height: 4),
            Text(
              s.importModelsHint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            FutureBuilder<List<String>>(
              future: c.missingModels(),
              builder: (context, snap) {
                final missing = snap.data ?? const <String>[];
                if (missing.isEmpty || missing.length == 2) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    s.stillNeeded(
                      missing.map((l) => '$l.traineddata').join(', '),
                    ),
                    textAlign: TextAlign.center,
                  ),
                );
              },
            ),
          ],
          if (c.modelError != null) ...[
            const SizedBox(height: 8),
            Text(
              _modelErrorText(s, c.modelError!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _modelsReadyRow(AppStrings s) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Icon(Icons.check_circle, color: Colors.green.shade600, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(s.modelsReadyLabel)),
      ],
    ),
  );

  Widget _pausedCard(AppStrings s) {
    final job = c.ocrJob;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            job == null ? s.stop : s.pausedAt(job.doneCount, job.total),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (job != null) ...[
            FilledButton(
              onPressed: () => c.resume(job, s),
              child: Text(s.resume),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: job.doneCount == 0 ? null : c.savePartial,
              child: Text(s.savePartial),
            ),
            TextButton(
              onPressed: () => c.discardJob(job),
              child: Text(s.discard),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _confidenceSummary(AppStrings s, Map<int, int> low) {
    if (low.isEmpty) {
      return [const SizedBox(height: 8), Text(s.allConfident)];
    }
    final pages = low.keys.toList()..sort();
    return [
      const SizedBox(height: 12),
      Text(s.lowConfTitle, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final p in pages)
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text('${s.page(p)} · ${low[p]}%'),
            ),
        ],
      ),
    ];
  }
}
