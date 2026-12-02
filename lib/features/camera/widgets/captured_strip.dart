import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/settings/settings_controller.dart';
import '../capture_session.dart';
import 'camera_controls.dart';

/// Quick strip of captured pages: delete or retake without leaving the
/// camera.
Future<void> showCapturedStrip(BuildContext context, CaptureSession session) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: session,
      child: const _CapturedStrip(),
    ),
  );
}

class _CapturedStrip extends StatelessWidget {
  const _CapturedStrip();

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final session = context.watch<CaptureSession>();
    final shots = session.shots;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                '${s.capturedPages} · ${s.pagesLabel(session.pageCount)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (shots.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(s.noShotsYet)),
              )
            else
              SizedBox(
                height: 210,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: shots.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) =>
                      _ShotCard(shot: shots[i], label: _label(session, i)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Page numbers of shot [i] ("3" or "5-6" for a book spread).
  String _label(CaptureSession session, int i) {
    var start = 1;
    for (var k = 0; k < i; k++) {
      start += session.shots[k].pageCount;
    }
    final n = session.shots[i].pageCount;
    return n <= 1 ? '$start' : '$start-${start + n - 1}';
  }
}

class _ShotCard extends StatelessWidget {
  const _ShotCard({required this.shot, required this.label});

  final CapturedShot shot;
  final String label;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final session = context.read<CaptureSession>();
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 112,
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ShotImage(shot: shot, cacheWidth: 240),
                  if (shot.status == ShotStatus.processing)
                    const ColoredBox(
                      color: Color(0x55000000),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (shot.status == ShotStatus.failed)
                    Tooltip(
                      message: s.shotFailed,
                      child: const ColoredBox(
                        color: Color(0x88000000),
                        child: Icon(
                          Icons.error_outline,
                          color: Colors.orangeAccent,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: s.delete,
                visualDensity: VisualDensity.compact,
                onPressed: () => session.remove(shot),
                icon: const Icon(Icons.delete_outline),
              ),
              IconButton(
                tooltip: s.retake,
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  session.startRetake(shot);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.replay),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
