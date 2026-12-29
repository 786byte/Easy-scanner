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
| 1.4 | **Single / Batch** capture. Batch: shutter returns instantly, pages queued. Single: Processing… → crop → results | ✅ |
| 1.4 | **Processing queue**: 2 worker isolates; page states queued / processing / done / failed; EXIF fix, preview copy, auto-crop, filter, finger cleanup | ✅ |
| 1.4 | **Results carousel** (1/N): live "Cropping Image…", Retake · Rotate · Filter · Crop · Save, filter strip (Original, Magic Color, Enhance, No Shadow, B&W) + Apply to all, hold-to-Compare, All-pages grid (reorder/delete) | ✅ |
| 1.4 | Full-res originals kept; previews on screen; full-res (≤3500 px) render only at export | ✅ |
| 1.5 | **PDF to Text / Markdown** (step 1): pre-check (clean Unicode / old Bijoy font / scanned), exact Bangla extraction, page range, background run with notification, .md + .txt next to the PDF | ✅ |
| 1.6 | **PDF to Text step 2: offline OCR** (Tesseract 5.5.1, ben+eng): one-time model download (best 25.2 MB / fast 4.7 MB, resumable) or import from phone; 300 DPI render + grayscale/deskew/contrast; per-page confidence and a low-confidence list; resumable after close/crash | ✅ |
| next | Book mode (Single/Double, spine guide), finger-removal banner + FingerRemover interface | ⏳ |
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
    pipeline/                  # worker pool + page jobs (prepare / render)
    pdftext/                   # PDFium text reader, Bangla fixer, classifier, converter
    ocr/                       # OCR models (download/import), engine bridge, resumable jobs
    pdf/pdf_builder.dart       # JPEG pages -> PDF (no re-encoding)
    storage/file_store.dart    # app library, share, open, Save-as
    l10n/strings.dart          # English + Bangla strings
    settings/                  # theme + language, persisted
    theme/ widgets/
  features/
    camera/        # in-app camera (Single/Batch), capture session, widgets
    document/      # ScanDocument: pages, states, queue, export; scan entry points
    results/       # results carousel, filter strip, all-pages grid
    pdf_text/      # PDF to Text screen, controller, output folders
    crop/          # crop screen + 4-corner crop widget
    home/          # tool grid + recent PDFs
    scan/          # save-as-PDF sheet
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
* **Processing pipeline** (`core/pipeline/`): a `WorkerPool` of 2 long-lived
  isolates with a FIFO queue (priority for the page on screen, stale jobs
  skipped, paused in the background, 1 worker under memory pressure).
  `ScanDocument` (`features/document/`) tracks each page's state and files.
* **Quality:** the camera original is never modified. Screens use ~1100 px
  previews; changing a filter re-renders from the preview, and Save renders
  every page once from the original (capped at 3500 px ≈ 300 dpi A4).
* The camera is released when the app is paused and re-opened on resume.
* **Pluggable auto-crop:** `core/cropper/document_cropper.dart`. Add a new
  `DocumentCropper` + `CropperKind` to swap in a better detector later.
* Keep-screen-on, shutter sound and "open app settings" are a few lines of
  native code in `MainActivity.kt` (no extra plugins).
* Pages are stored at up to 2200 px (about 190 dpi on A4) as JPEG and embedded
  into the PDF without re-encoding.

## PDF to Text: how the Bangla stays correct

* Text is read with PDFium (`pdfium_flutter`, FFI) by walking the page
  objects in content order instead of PDFium's own text layer, which splits
  Bangla words into syllables and duplicates reph clusters. `/ActualText`
  spans are used once each; real space glyphs are kept.
* Visual-order PDFs (pre-base ি ে ৈ before the consonant, reph after the
  cluster) are detected from the first pages and reordered.
* Output is Unicode NFC, with split conjuncts and spaces before vowel signs
  repaired. Each page is written to disk as it is processed.
* Files go next to the original PDF: through MediaStore for Download/ and
  Documents/ (no permission needed), otherwise via a folder the user grants
  once. A foreground service keeps long books running with the screen off.

## PDF to Text: OCR (step 2)

* Engine: Tesseract 5.5.1 + Leptonica (`android/app/libs`, ARM only), called
  from `OcrEngine.kt`. Each page is rendered at ~300 DPI with Android's
  PdfRenderer, converted to grayscale, deskewed and background/contrast
  normalised, then read with the LSTM models `ben+eng`.
* Models are not bundled: they are downloaded once from tesseract-ocr's
  `tessdata_best` (25.2 MB, default) or `tessdata_fast` (4.7 MB), with
  resume, or imported from the phone. The INTERNET permission is used only
  for this download; OCR itself is offline.
* Jobs are saved after every page in app storage (`ocr_jobs/`): closing the
  app or a crash loses at most the page being read. The .md/.txt files are
  written from the saved pages when the job finishes (or "Save pages done so
  far"). Pages below 70% confidence are listed for proofreading.
