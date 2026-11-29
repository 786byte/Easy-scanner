import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../coming_soon/coming_soon_screen.dart';
import '../files/my_files_screen.dart';
import '../files/pdf_file_tile.dart';
import '../image_to_pdf/image_to_pdf_screen.dart';
import '../scan/scan_session_screen.dart';
import '../settings/settings_sheet.dart';
import 'tool_tile.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<File>> _recent = FileStore.listPdfs();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverLostImages());
  }

  /// Android may kill the app while the camera is open (low memory).
  /// image_picker keeps the photo; continue the scan with it.
  Future<void> _recoverLostImages() async {
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.isEmpty || !mounted) return;
      final files = lost.files ?? [];
      if (files.isEmpty) return;
      await _push(
        ScanSessionScreen(initialPaths: files.map((f) => f.path).toList()),
      );
    } catch (_) {}
  }

  void _reload() => setState(() => _recent = FileStore.listPdfs());

  Future<void> _push(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) _reload();
  }

  List<ToolInfo> _tools(AppStrings s) => [
        ToolInfo(
          icon: Icons.document_scanner_outlined,
          title: s.toolScan,
          subtitle: s.toolScanDesc,
          color: const Color(0xFF00897B),
          onTap: () => _push(const ScanSessionScreen(start: ScanStart.camera)),
        ),
        ToolInfo(
          icon: Icons.auto_stories_outlined,
          title: s.toolBook,
          subtitle: s.toolBookDesc,
          color: const Color(0xFF5E35B1),
          onTap: () => _push(const ScanSessionScreen(book: true)),
        ),
        ToolInfo(
          icon: Icons.image_outlined,
          title: s.toolImageToPdf,
          subtitle: s.toolImageToPdfDesc,
          color: const Color(0xFF3949AB),
          onTap: () => _push(const ImageToPdfScreen()),
        ),
        _soon(Icons.merge_type, s.toolMerge, s.toolMergeDesc,
            const Color(0xFF8E24AA)),
        _soon(Icons.call_split, s.toolSplit, s.toolSplitDesc,
            const Color(0xFFD81B60)),
        _soon(Icons.compress, s.toolCompress, s.toolCompressDesc,
            const Color(0xFFF4511E)),
        _soon(Icons.swap_vert, s.toolReorder, s.toolReorderDesc,
            const Color(0xFF6D4C41)),
        _soon(Icons.grid_view, s.toolNup, s.toolNupDesc,
            const Color(0xFF1E88E5)),
        _soon(Icons.transform, s.toolConvert, s.toolConvertDesc,
            const Color(0xFF43A047)),
      ];

  ToolInfo _soon(IconData icon, String title, String subtitle, Color color) =>
      ToolInfo(
        icon: icon,
        title: title,
        subtitle: subtitle,
        color: color,
        comingSoon: true,
        onTap: () => _push(ComingSoonScreen(title: title, icon: icon)),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final settings = context.settings;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900 ? 4 : (width >= 600 ? 3 : 2);
    final tools = _tools(s);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.appName,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: settings.toggleLanguage,
            child: Text(settings.languageCode == 'en' ? 'বাংলা' : 'English'),
          ),
          IconButton(
            tooltip: s.settings,
            onPressed: () => showSettingsSheet(context),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Text(
                  s.tagline,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                itemCount: tools.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 132,
                ),
                itemBuilder: (_, i) => ToolTile(info: tools[i], soonLabel: s.soon),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 24, 8, 4),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.recentFiles,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _push(const MyFilesScreen()),
                      child: Text(s.seeAll),
                    ),
                  ],
                ),
              ),
            ),
            FutureBuilder<List<File>>(
              future: _recent,
              builder: (context, snap) {
                final files = snap.data ?? const <File>[];
                if (snap.connectionState != ConnectionState.done) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                if (files.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Text(
                        s.noFilesYet,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  );
                }
                final shown = files.take(5).toList();
                return SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) =>
                      PdfFileTile(file: shown[i], onChanged: _reload),
                );
              },
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              sliver: SliverToBoxAdapter(
                child: Text(
                  s.offlineNote,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
