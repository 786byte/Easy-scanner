package com.scankit.app

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaActionSound
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * Small native helpers so we don't need extra plugins: keep the screen
 * awake, shutter sound, app settings, and for PDF to Text: pick a PDF, pick
 * an output folder, stream text files into shared storage (MediaStore or a
 * granted folder), open files, and the background export service.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val REQ_PICK_PDF = 4101
        private const val REQ_PICK_FOLDER = 4102
        private const val REQ_NOTIFICATIONS = 4103
    }

    private class Output(
        val stream: OutputStream,
        val uri: Uri,
        val pendingMediaStore: Boolean,
    )

    private var shutter: MediaActionSound? = null
    private var channel: MethodChannel? = null
    private var ocr: OcrEngine? = null
    private val pending = HashMap<Int, MethodChannel.Result>()
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val outputs = HashMap<Int, Output>()
    private var nextHandle = 1

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scankit/native")
            .also { it.setMethodCallHandler(::onCall) }
        ocr = OcrEngine(flutterEngine.dartExecutor.binaryMessenger)
        ExportService.onCancel = {
            main.post { channel?.invokeMethod("exportCancel", null) }
        }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "keepScreenOn" -> {
                if (call.arguments == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
            "shutterSound" -> {
                try {
                    val s = shutter ?: MediaActionSound().also {
                        it.load(MediaActionSound.SHUTTER_CLICK)
                        shutter = it
                    }
                    s.play(MediaActionSound.SHUTTER_CLICK)
                } catch (_: Exception) {
                }
                result.success(null)
            }
            "openAppSettings" -> {
                try {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
            "pickPdf" -> pickPdf(result)
            "pickFolder" -> pickFolder(call.argument<String>("initialUri"), result)
            "openOutput" -> openOutput(call, result)
            "appendOutput" -> appendOutput(call, result)
            "closeOutput" -> closeOutput(call, result)
            "openUri" -> openUri(call, result)
            "startExport" -> startExport(call, result)
            "updateExport" -> {
                ExportService.update(
                    call.argument<String>("title") ?: "",
                    call.argument<String>("text") ?: "",
                    call.argument<Int>("progress") ?: 0,
                    call.argument<Int>("max") ?: 0,
                )
                result.success(null)
            }
            "stopExport" -> {
                stopService(Intent(this, ExportService::class.java))
                val title = call.argument<String>("doneTitle")
                if (title != null) {
                    ExportService.notifyDone(this, title, call.argument<String>("doneText") ?: "")
                }
                result.success(null)
            }
            "deleteCache" -> {
                val path = call.argument<String>("path")
                if (path != null && path.startsWith(cacheDir.absolutePath)) File(path).delete()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------------------
    // Pick a PDF (copied to the cache so PDFium can read it by path)
    // ------------------------------------------------------------------

    private fun pickPdf(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/pdf")
        startForResult(intent, REQ_PICK_PDF, result)
    }

    private fun onPdfPicked(uri: Uri, result: MethodChannel.Result) {
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: SecurityException) {
        }
        io.execute {
            try {
                var name = "document.pdf"
                var size = -1L
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val s = c.getColumnIndex(OpenableColumns.SIZE)
                        if (n >= 0) name = c.getString(n) ?: name
                        if (s >= 0 && !c.isNull(s)) size = c.getLong(s)
                    }
                }
                val dir = File(cacheDir, "pdf_text").apply { mkdirs() }
                // Remove inputs left over from earlier runs.
                dir.listFiles()?.forEach {
                    if (System.currentTimeMillis() - it.lastModified() > 86_400_000L) it.delete()
                }
                val out = File(dir, "in_${System.currentTimeMillis()}.pdf")
                contentResolver.openInputStream(uri)!!.use { input ->
                    out.outputStream().use { input.copyTo(it, 1 shl 16) }
                }
                val map = hashMapOf<String, Any?>(
                    "uri" to uri.toString(),
                    "name" to name,
                    "size" to (if (size >= 0) size else out.length()),
                    "path" to out.absolutePath,
                    "folder" to defaultFolderFor(uri),
                )
                main.post { result.success(map) }
            } catch (e: Exception) {
                main.post { result.error("read_failed", e.message, null) }
            }
        }
    }

    /** Folder of the picked PDF, if we can write there without asking. */
    private fun defaultFolderFor(uri: Uri): Map<String, Any?>? {
        val rel = relativeDirOf(uri)
        if (rel != null && Build.VERSION.SDK_INT >= 29 &&
            (rel.startsWith("Download/", true) || rel.startsWith("Documents/", true))
        ) {
            return hashMapOf(
                "kind" to "mediastore",
                "relativePath" to rel,
                "label" to rel.trimEnd('/'),
            )
        }
        // A folder the user already granted (tree permission) that contains it.
        val docId = docIdOf(uri) ?: return null
        val parentId = docId.substringBeforeLast('/', "")
        if (parentId.isEmpty() || !parentId.contains(':')) return null
        for (perm in contentResolver.persistedUriPermissions) {
            if (!perm.isWritePermission) continue
            val tree = perm.uri
            if (tree.authority != uri.authority) continue
            val treeId = try {
                DocumentsContract.getTreeDocumentId(tree)
            } catch (_: Exception) {
                continue
            }
            if (parentId == treeId || parentId.startsWith("$treeId/")) {
                return hashMapOf(
                    "kind" to "tree",
                    "treeUri" to tree.toString(),
                    "dirUri" to DocumentsContract.buildDocumentUriUsingTree(tree, parentId).toString(),
                    "label" to parentId.substringAfter(':'),
                )
            }
        }
        return null
    }

    private fun docIdOf(uri: Uri): String? = try {
        if (DocumentsContract.isDocumentUri(this, uri)) DocumentsContract.getDocumentId(uri) else null
    } catch (_: Exception) {
        null
    }

    /** "Download/Books/" for a PDF in primary storage, or null if unknown. */
    private fun relativeDirOf(uri: Uri): String? {
        val docId = docIdOf(uri)
        val authority = uri.authority ?: return null
        try {
            if (authority == "com.android.externalstorage.documents" && docId != null) {
                val (volume, path) = docId.split(":", limit = 2).let {
                    it[0] to it.getOrElse(1) { "" }
                }
                if (volume != "primary") return null
                val dir = path.substringBeforeLast('/', "")
                return if (dir.isEmpty()) null else "$dir/"
            }
            if (authority == "com.android.providers.downloads.documents" && docId != null) {
                if (docId.startsWith("raw:")) {
                    val p = docId.removePrefix("raw:")
                    val root = "/storage/emulated/0/"
                    if (!p.startsWith(root)) return null
                    val dir = p.removePrefix(root).substringBeforeLast('/', "")
                    return if (dir.isEmpty()) null else "$dir/"
                }
                if (docId.startsWith("msf:")) {
                    return mediaRelativePath(docId.removePrefix("msf:").toLongOrNull())
                }
                return if (docId.all { it.isDigit() }) "Download/" else null
            }
            if (authority == "com.android.providers.media.documents" && docId != null) {
                return mediaRelativePath(docId.substringAfter(':').toLongOrNull())
            }
            if (authority == MediaStore.AUTHORITY && Build.VERSION.SDK_INT >= 29) {
                contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.RELATIVE_PATH), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) return c.getString(0) }
            }
        } catch (_: Exception) {
        }
        return null
    }

    private fun mediaRelativePath(id: Long?): String? {
        if (id == null || Build.VERSION.SDK_INT < 29) return null
        val u = ContentUris.withAppendedId(MediaStore.Files.getContentUri("external"), id)
        contentResolver.query(u, arrayOf(MediaStore.MediaColumns.RELATIVE_PATH), null, null, null)
            ?.use { c -> if (c.moveToFirst()) return c.getString(0) }
        return null
    }

    // ------------------------------------------------------------------
    // Pick an output folder (Storage Access Framework, remembered)
    // ------------------------------------------------------------------

    private fun pickFolder(initialUri: String?, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        if (initialUri != null && Build.VERSION.SDK_INT >= 26) {
            intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(initialUri))
        }
        startForResult(intent, REQ_PICK_FOLDER, result)
    }

    private fun onFolderPicked(tree: Uri, result: MethodChannel.Result) {
        try {
            contentResolver.takePersistableUriPermission(
                tree,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
        }
        val treeId = DocumentsContract.getTreeDocumentId(tree)
        val dir = DocumentsContract.buildDocumentUriUsingTree(tree, treeId)
        var label = treeId.substringAfter(':').ifEmpty { treeId }
        try {
            contentResolver.query(dir, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst() && treeId.substringAfter(':').isEmpty()) label = c.getString(0) }
        } catch (_: Exception) {
        }
        result.success(
            hashMapOf(
                "kind" to "tree",
                "treeUri" to tree.toString(),
                "dirUri" to dir.toString(),
                "label" to label,
            ),
        )
    }

    // ------------------------------------------------------------------
    // Streaming text output
    // ------------------------------------------------------------------

    private fun openOutput(call: MethodCall, result: MethodChannel.Result) {
        val folder = call.argument<Map<String, Any?>>("folder") ?: return result.error("args", null, null)
        val name = call.argument<String>("name") ?: return result.error("args", null, null)
        val mime = call.argument<String>("mime") ?: "text/plain"
        io.execute {
            try {
                val created: Pair<Output, String> = when (folder["kind"]) {
                    "mediastore" -> {
                        val rel = folder["relativePath"] as String
                        val values = ContentValues().apply {
                            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                            put(MediaStore.MediaColumns.MIME_TYPE, mime)
                            put(MediaStore.MediaColumns.RELATIVE_PATH, rel)
                            put(MediaStore.MediaColumns.IS_PENDING, 1)
                        }
                        val collection = if (rel.startsWith("Download/", true)) {
                            MediaStore.Downloads.EXTERNAL_CONTENT_URI
                        } else {
                            MediaStore.Files.getContentUri("external")
                        }
                        val uri = contentResolver.insert(collection, values)
                            ?: throw IllegalStateException("Could not create $name")
                        val os = contentResolver.openOutputStream(uri, "w")!!
                        Output(os, uri, true) to rel + displayName(uri, name)
                    }
                    "tree" -> {
                        val dir = Uri.parse(folder["dirUri"] as String)
                        val doc = DocumentsContract.createDocument(contentResolver, dir, mime, name)
                            ?: throw IllegalStateException("Could not create $name")
                        val os = contentResolver.openOutputStream(doc, "w")!!
                        Output(os, doc, false) to "${folder["label"]}/${displayName(doc, name)}"
                    }
                    else -> throw IllegalArgumentException("Unknown folder")
                }
                val handle = synchronized(outputs) {
                    val h = nextHandle++
                    outputs[h] = created.first
                    h
                }
                main.post {
                    result.success(
                        hashMapOf(
                            "handle" to handle,
                            "display" to created.second,
                            "uri" to created.first.uri.toString(),
                        ),
                    )
                }
            } catch (e: Exception) {
                main.post { result.error("create_failed", e.message, null) }
            }
        }
    }

    private fun displayName(uri: Uri, fallback: String): String = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null } ?: fallback
    } catch (_: Exception) {
        fallback
    }

    private fun appendOutput(call: MethodCall, result: MethodChannel.Result) {
        val handle = call.argument<Int>("handle") ?: -1
        val text = call.argument<String>("text") ?: ""
        io.execute {
            try {
                val out = synchronized(outputs) { outputs[handle] }
                    ?: throw IllegalStateException("closed")
                out.stream.write(text.toByteArray(Charsets.UTF_8))
                out.stream.flush()
                main.post { result.success(null) }
            } catch (e: Exception) {
                main.post { result.error("write_failed", e.message, null) }
            }
        }
    }

    private fun closeOutput(call: MethodCall, result: MethodChannel.Result) {
        val handle = call.argument<Int>("handle") ?: -1
        io.execute {
            val out = synchronized(outputs) { outputs.remove(handle) }
            try {
                out?.stream?.close()
                if (out != null && out.pendingMediaStore && Build.VERSION.SDK_INT >= 29) {
                    val v = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    contentResolver.update(out.uri, v, null, null)
                }
                main.post { result.success(null) }
            } catch (e: Exception) {
                main.post { result.error("close_failed", e.message, null) }
            }
        }
    }

    private fun openUri(call: MethodCall, result: MethodChannel.Result) {
        val uri = Uri.parse(call.argument<String>("uri") ?: return result.success(false))
        val mime = call.argument<String>("mime") ?: "text/plain"
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, mime)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(Intent.createChooser(view, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        }
    }

    // ------------------------------------------------------------------
    // Background export service
    // ------------------------------------------------------------------

    private fun startExport(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            // Ask once; the export runs either way.
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
        }
        val intent = Intent(this, ExportService::class.java)
            .putExtra(ExportService.EXTRA_TITLE, call.argument<String>("title"))
            .putExtra(ExportService.EXTRA_TEXT, call.argument<String>("text"))
            .putExtra(ExportService.EXTRA_CANCEL_LABEL, call.argument<String>("cancel"))
        try {
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
            result.success(true)
        } catch (e: Exception) {
            // Without the service the export still runs while the app is open.
            result.success(false)
        }
    }

    // ------------------------------------------------------------------

    private fun startForResult(intent: Intent, code: Int, result: MethodChannel.Result) {
        pending.remove(code)?.success(null)
        pending[code] = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
        } catch (_: ActivityNotFoundException) {
            pending.remove(code)?.error("no_app", "No app can handle this", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        val result = pending.remove(requestCode) ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        when (requestCode) {
            REQ_PICK_PDF -> onPdfPicked(uri, result)
            REQ_PICK_FOLDER -> onFolderPicked(uri, result)
            else -> result.success(null)
        }
    }

    override fun onDestroy() {
        shutter?.release()
        shutter = null
        ExportService.onCancel = null
        ocr?.dispose()
        ocr = null
        super.onDestroy()
    }
}
