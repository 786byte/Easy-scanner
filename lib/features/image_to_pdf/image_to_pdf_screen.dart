import 'package:material_ui/material_ui.dart';

import '../scan/scan_session_screen.dart';

/// Image to PDF: same page editor as Scan, starting from the gallery.
class ImageToPdfScreen extends StatelessWidget {
  const ImageToPdfScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const ScanSessionScreen(start: ScanStart.gallery, imageToPdf: true);
}
