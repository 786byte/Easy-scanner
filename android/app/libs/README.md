# Vendored native libraries

`tesseract4android-5.5.1-arm.aar`: Tesseract OCR 5.5.1 + Leptonica for
Android (arm64-v8a and armeabi-v7a only; x86 emulator libraries removed).

* Source: Tesseract4Android (https://github.com/adaptech-cz/Tesseract4Android),
  Apache License 2.0, as shipped inside the `flutter_tesseract_ocr` 0.4.32
  package on pub.dev (BSD-3-Clause).
* Tesseract: Apache License 2.0. Leptonica: BSD-2-Clause.

Language models (ben/eng `.traineddata`, Apache 2.0) are NOT bundled: the app
downloads them on first use from https://github.com/tesseract-ocr/tessdata_best
(or tessdata_fast), or the user imports them from the phone.
