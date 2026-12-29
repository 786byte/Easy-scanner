package com.scankit.app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import com.googlecode.leptonica.android.AdaptiveMap
import com.googlecode.leptonica.android.Convert
import com.googlecode.leptonica.android.Pix
import com.googlecode.leptonica.android.ReadFile
import com.googlecode.leptonica.android.Rotate
import com.googlecode.leptonica.android.Skew
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Offline OCR for PDF to Text: renders one page at ~300 DPI, cleans it
 * (grayscale, deskew, background/contrast normalisation) and runs
 * Tesseract (LSTM, e.g. "ben+eng"). One page at a time on one thread, and
 * every bitmap is freed right after use, so memory stays flat.
 */
class OcrEngine(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "scankit/ocr")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var fd: ParcelFileDescriptor? = null
    private var renderer: PdfRenderer? = null
    private var tess: TessBaseAPI? = null
    private var tessKey: String? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Interrupt the page being recognised (called on the UI thread).
            "stop" -> {
                try {
                    tess?.stop()
                } catch (_: Exception) {
                }
                result.success(null)
            }
            else -> worker.execute {
                try {
                    val r = handle(call)
                    main.post { result.success(r) }
                } catch (e: Throwable) {
                    main.post { result.error("ocr_failed", e.message ?: e.toString(), null) }
                }
            }
        }
    }

    private fun handle(call: MethodCall): Any? = when (call.method) {
        "open" -> {
            closePdf()
            val f = ParcelFileDescriptor.open(
                File(call.argument<String>("path")!!),
                ParcelFileDescriptor.MODE_READ_ONLY,
            )
            fd = f
            val r = PdfRenderer(f)
            renderer = r
            r.pageCount
        }
        "init" -> {
            val dataPath = call.argument<String>("dataPath")!!
            val langs = call.argument<String>("langs") ?: "ben+eng"
            val key = "$dataPath|$langs"
            if (tess == null || tessKey != key) {
                tess?.recycle()
                tess = null
                val api = TessBaseAPI()
                if (!api.init(dataPath, langs, TessBaseAPI.OEM_LSTM_ONLY)) {
                    api.recycle()
                    throw IllegalStateException("Could not load OCR models")
                }
                api.setPageSegMode(TessBaseAPI.PageSegMode.PSM_AUTO)
                api.setVariable("user_defined_dpi", "300")
                api.setVariable("preserve_interword_spaces", "1")
                tess = api
                tessKey = key
            }
            true
        }
        "page" -> ocrPage(call.argument<Int>("index")!!, call.argument<Int>("dpi") ?: 300)
        "close" -> {
            closePdf()
            tess?.recycle()
            tess = null
            tessKey = null
            null
        }
        else -> throw IllegalArgumentException(call.method)
    }

    private fun ocrPage(index: Int, dpi: Int): Map<String, Any?> {
        val r = renderer ?: throw IllegalStateException("No PDF open")
        val api = tess ?: throw IllegalStateException("OCR not ready")

        // 1. Render at ~300 DPI (capped so huge pages don't exhaust memory).
        var bmp: Bitmap
        r.openPage(index).use { page ->
            var scale = dpi / 72f
            val longest = max(page.width, page.height) * scale
            if (longest > MAX_SIDE) scale *= MAX_SIDE / longest
            val w = (page.width * scale).roundToInt().coerceAtLeast(1)
            val h = (page.height * scale).roundToInt().coerceAtLeast(1)
            bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            bmp.eraseColor(Color.WHITE)
            page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
        }

        // 2. Clean: grayscale -> deskew -> even background / contrast.
        val color = ReadFile.readBitmap(bmp)
        bmp.recycle()
        var pix: Pix = Convert.convertTo8(color)
        color.recycle()
        var angle = 0f
        try {
            angle = Skew.findSkew(pix)
            if (abs(angle) in 0.15f..15f) {
                val rotated = Rotate.rotate(pix, angle, true)
                pix.recycle()
                pix = rotated
            } else {
                angle = 0f
            }
        } catch (_: Exception) {
            angle = 0f
        }
        try {
            val norm = AdaptiveMap.backgroundNormMorph(pix)
            if (norm != null) {
                pix.recycle()
                pix = norm
            }
        } catch (_: Exception) {
        }

        // 3. OCR.
        val text: String
        val confidence: Int
        try {
            api.setImage(pix)
            text = api.utF8Text ?: ""
            confidence = api.meanConfidence()
        } finally {
            api.clear()
            pix.recycle()
        }
        return hashMapOf(
            "text" to text,
            "confidence" to confidence,
            "skew" to angle.toDouble(),
        )
    }

    private fun closePdf() {
        try {
            renderer?.close()
        } catch (_: Exception) {
        }
        try {
            fd?.close()
        } catch (_: Exception) {
        }
        renderer = null
        fd = null
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        worker.execute {
            closePdf()
            tess?.recycle()
            tess = null
        }
    }

    companion object {
        /** Longest rendered side; A4 at 300 DPI is 3508 px. */
        const val MAX_SIDE = 4200f
    }
}
