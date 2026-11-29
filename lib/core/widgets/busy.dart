import 'package:material_ui/material_ui.dart';

/// Shows a blocking progress dialog while [task] runs.
/// [message] can be updated from inside the task for "3 of 10" progress.
Future<T> runBusy<T>(
  BuildContext context,
  String initialMessage,
  Future<T> Function(ValueNotifier<String> message) task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final message = ValueNotifier(initialMessage);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: message,
                builder: (_, m, _) => Text(m),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  navigator.push(route);
  try {
    return await task(message);
  } finally {
    if (route.isActive) navigator.removeRoute(route);
    message.dispose();
  }
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
