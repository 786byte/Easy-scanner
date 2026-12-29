# Tesseract / Leptonica (libs/tesseract4android-*.aar): the native code
# reads fields and calls methods of these classes by name over JNI, so the
# release shrinker must not rename or remove them.
-keep class com.googlecode.tesseract.android.** { *; }
-keep class com.googlecode.leptonica.android.** { *; }
-keepclasseswithmembernames class * {
    native <methods>;
}
