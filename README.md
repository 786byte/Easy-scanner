# ScanKit

A lightweight, **100% offline** Android PDF & document scanner toolkit built with Flutter.
No login · No ads · No cloud · No storage permission.

## Status

| Phase | Feature | Status |
|---|---|---|
| 1 | Home screen with tool tiles | ✅ |
| 1 | Scan with camera / pick from gallery (multi-select) | ✅ |
| 1 | Manual crop with 4 draggable corners (perspective correction + magnifier) | ✅ |
| 1 | Rotate, filters: Original / Grayscale / B&W / Enhance | ✅ |
| 1 | Multi-page PDF (A4, Letter, or fit-to-image) | ✅ |
| 1 | Drag-and-drop page reorder | ✅ |
| 1 | Share, open, save to device ("Save as"), rename, delete | ✅ |
| 1 | Material 3, light/dark mode, English / বাংলা toggle | ✅ |
| 1.1 | **Auto crop**: automatic page edge detection (ignores hands holding the page) | ✅ |
| 1.1 | **Remove fingers**: paints out fingers holding the page edges | ✅ |
| 1.1 | **Book scan**: one photo of an open book → 2 pages, split at the spine, curves flattened, gutter trimmed | ✅ |
| 1.1 | **Brighten** filter + **Magic color**, brightness/contrast sliders, apply to all pages | ✅ |
| 1.1 | **Auto page size**: paper-shaped pages become exact A4 (or Legal) sheets | ✅ |
| 1.3 | **In-app batch camera** (Scan + Book scan): live preview, tap the shutter many times, no confirm screen; flash, grid, tap-to-focus, last-shot strip with delete/retake, page limit; processing in a background isolate | ✅ |
| 1.3 | Batch edit screen (section 4), settings polish (section 5) | ⏳ next |
| 2 | Merge, Split, Compress, Reorder/Rotate/Delete pages, N-up, Manual layout, Page zoom | ⏳ next |
| 3 | PDF → JPG/PNG, OCR | ⏳ later |

## Install the ready APK

Ready-built APKs are in [`releases/`](releases/):

* `scankit-arm64-v8a.apk`: almost every phone from ~2017 onwards. **Use this one.**
* `scankit-armeabi-v7a.apk`: older or very cheap 32-bit phones.

On the phone: download the APK, tap it, allow "Install unknown apps" for your
browser or file manager when asked, and install. Requires Android 7.0+.

## Build it yourself

Requirements: Flutter 3.50+ (stable), Android SDK, JDK 17+.

```bash
flutter pub get
flutter test                                 # unit + widget tests
flutter run                                  # debug on a USB-connected phone
flutter build apk --release --split-per-abi  # small per-CPU APKs
# output: build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

### Signing

Release builds are signed with the bundled **development key**
(`android/app/scankit-dev.jks`) so every new build installs as an update over
the previous one. This key is intentionally public; it is fine for personal
sideloading but **not** for the Play Store. For the Play Store, create
`android/key.properties`:

```properties
storeFile=/absolute/path/to/your-release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

## Project structure

```
lib/
  main.dart, app.dart
  core/
    imaging/image_ops.dart     # pipeline: rotate, warp, flatten, fingers, filters, adjust
    imaging/edge_detect.dart   # automatic page detection (auto crop)
    imaging/book_tools.dart    # spine detection, curved-page flattening
    imaging/finger_removal.dart
    imaging/cv_utils.dart      # blur, Otsu, morphology, components, hull...
    cropper/                   # pluggable page detector interface
    platform/native_bridge.dart # keep screen on, shutter sound, app settings
    pdf/pdf_builder.dart       # JPEG pages -> PDF (no re-encoding)
    storage/file_store.dart    # app library, share, open, Save-as
    l10n/strings.dart          # English + Bangla strings
    settings/                  # theme + language, persisted
    theme/ widgets/
  features/
    camera/        # in-app batch camera: screen, capture session, worker isolate, widgets
    home/          # tool grid + recent PDFs
    scan/          # session (page list), page editor, crop widget, save sheet
    image_to_pdf/  # reuses the scan flow, starting from the gallery
    result/        # "PDF ready" screen
    files/         # My PDFs list and file actions
    settings/  coming_soon/
test/              # image processing, PDF and UI tests
```

## Design notes

* **Small APK:** no OpenCV, no PDF renderer yet. Image processing is plain Dart
  (`image` package) in background isolates. The arm64 APK is about 9 MB.
* **One permission:** only CAMERA (for the in-app camera, `camera` package /
  CameraX). The gallery is the system photo picker and export uses the Storage
  Access Framework. Plugin-added microphone, storage, media and network
  permissions are stripped in the manifest.
* **Smooth batch capture:** shots are queued (the camera takes one at a time)
  and a long-lived worker isolate saves, downsizes, auto-crops and renders each
  photo, so the shutter is ready again immediately. The camera is released when
  the app is paused and re-opened on resume.
* **Pluggable auto-crop:** `core/cropper/document_cropper.dart`. Add a new
  `DocumentCropper` + `CropperKind` to swap in a better detector later.
* Keep-screen-on, shutter sound and "open app settings" are a few lines of
  native code in `MainActivity.kt` (no extra plugins).
* Pages are stored at up to 2200 px (about 190 dpi on A4) as JPEG and embedded
  into the PDF without re-encoding.
