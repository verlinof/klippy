package id.klippy.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Offline Android MethodChannel plugin for picking a PDF statement via
 * ACTION_OPEN_DOCUMENT and extracting coordinate-tagged text lines across all
 * pages using Apache 2.0 pdfbox-android (including password-protected PDFs).
 */
class PdfStatementPlugin(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "id.klippy.app/pdf_statement"
        private const val REQUEST_PICK_PDF = 49102
        private const val CACHE_SUBDIR = "pdf_import"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var pendingPickResult: MethodChannel.Result? = null

    @Volatile
    private var pdfBoxInitialized = false

    @Volatile
    private var disposed = false

    private val cacheDir: File
        get() = File(activity.cacheDir, CACHE_SUBDIR).apply {
            if (!exists()) mkdirs()
        }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickPdf" -> handlePickPdf(result)
            "extractPdfText" -> handleExtractPdfText(call, result)
            "deleteTempPdf" -> handleDeleteTempPdf(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handlePickPdf(result: MethodChannel.Result) {
        if (disposed) {
            result.error("PLUGIN_DISPOSED", "Aktivitas sudah ditutup.", null)
            return
        }
        if (pendingPickResult != null) {
            result.error(
                "PICK_IN_PROGRESS",
                "Pemilihan file PDF lain sedang berlangsung.",
                null,
            )
            return
        }

        pendingPickResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/pdf"
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_PICK_PDF)
        } catch (e: Exception) {
            pendingPickResult = null
            result.error(
                "PICK_FAILED",
                e.message ?: "Gagal membuka pemilih file PDF.",
                null,
            )
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK_PDF) return false

        val pending = pendingPickResult ?: return true
        pendingPickResult = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending.success(null)
            return true
        }

        executor.execute {
            sweepStaleTempFiles()
            var targetFile: File? = null
            try {
                val displayName = resolveDisplayName(uri)
                val file = File(cacheDir, "${UUID.randomUUID()}.pdf")
                targetFile = file
                val inputStream = activity.contentResolver.openInputStream(uri)
                    ?: throw IOException("Tidak dapat membaca file PDF yang dipilih.")
                inputStream.use { input ->
                    FileOutputStream(file).use { output ->
                        input.copyTo(output)
                    }
                }
                postIfActive {
                    pending.success(
                        mapOf(
                            "path" to file.absolutePath,
                            "name" to displayName,
                        ),
                    )
                }
            } catch (e: Exception) {
                try {
                    targetFile?.let { if (it.exists()) it.delete() }
                } catch (_: Exception) {
                    // Best-effort cleanup of partial copy.
                }
                postIfActive {
                    pending.error(
                        "PICK_COPY_FAILED",
                        e.message ?: "Gagal menyalin file PDF ke penyimpanan sementara.",
                        null,
                    )
                }
            }
        }
        return true
    }

    private fun resolveDisplayName(uri: Uri): String {
        val fallback = "mutasi.pdf"
        return try {
            activity.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return@use name
                    }
                }
                fallback
            } ?: fallback
        } catch (_: Exception) {
            fallback
        }
    }

    private fun handleExtractPdfText(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("PLUGIN_DISPOSED", "Aktivitas sudah ditutup.", null)
            return
        }
        val path = call.argument<String>("path")
        val password = call.argument<String>("password")
        if (path.isNullOrBlank()) {
            result.error("PDF_READ_ERROR", "Path file PDF kosong.", null)
            return
        }

        executor.execute {
            var document: PDDocument? = null
            try {
                val file = File(path)
                if (!file.exists()) {
                    throw IOException("File PDF sementara tidak ditemukan.")
                }

                ensurePdfBoxInit()

                val hasPassword = !password.isNullOrEmpty()
                document = if (hasPassword) {
                    PDDocument.load(file, password)
                } else {
                    PDDocument.load(file)
                }

                val pageCount = document.numberOfPages
                val allLines = mutableListOf<Map<String, Any>>()
                val rawBuffer = StringBuilder()

                for (pageIndex in 0 until pageCount) {
                    val stripper = SegmentTextStripper(pageIndex)
                    stripper.startPage = pageIndex + 1
                    stripper.endPage = pageIndex + 1
                    val pageText = stripper.getText(document) ?: ""
                    if (pageText.isNotBlank()) {
                        if (rawBuffer.isNotEmpty()) rawBuffer.append('\n')
                        rawBuffer.append(pageText.trim())
                    }
                    allLines.addAll(stripper.segments)
                }

                val payload = mapOf(
                    "pageCount" to pageCount,
                    "lines" to allLines,
                    "rawText" to rawBuffer.toString(),
                )
                postIfActive { result.success(payload) }
            } catch (_: InvalidPasswordException) {
                val code = if (password.isNullOrEmpty()) {
                    "PASSWORD_REQUIRED"
                } else {
                    "INVALID_PASSWORD"
                }
                val message = if (password.isNullOrEmpty()) {
                    "PDF ini dilindungi password."
                } else {
                    "Password PDF salah. Silakan coba lagi."
                }
                postIfActive { result.error(code, message, null) }
            } catch (e: Exception) {
                postIfActive {
                    result.error(
                        "PDF_READ_ERROR",
                        e.message ?: "Gagal membaca isi PDF.",
                        null,
                    )
                }
            } finally {
                try {
                    document?.close()
                } catch (_: Exception) {
                    // Ignore close errors.
                }
            }
        }
    }

    private fun handleDeleteTempPdf(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.success(false)
            return
        }
        val path = call.argument<String>("path")
        if (path.isNullOrBlank()) {
            result.success(false)
            return
        }

        executor.execute {
            val deleted = try {
                val baseDir = File(activity.cacheDir, CACHE_SUBDIR)
                if (!baseDir.exists()) {
                    false
                } else {
                    val baseCanonical = baseDir.canonicalPath + File.separator
                    val target = File(path)
                    val targetCanonical = target.canonicalPath
                    if (targetCanonical.startsWith(baseCanonical) && target.exists()) {
                        target.delete()
                    } else {
                        false
                    }
                }
            } catch (_: Exception) {
                false
            }
            postIfActive { result.success(deleted) }
        }
    }

    private fun sweepStaleTempFiles() {
        try {
            val cutoffMs = System.currentTimeMillis() - (60L * 60L * 1000L)
            val baseDir = File(activity.cacheDir, CACHE_SUBDIR)
            if (!baseDir.exists()) return
            baseDir.listFiles()?.forEach { file ->
                if (file.isFile && file.lastModified() < cutoffMs) {
                    file.delete()
                }
            }
        } catch (_: Exception) {
            // Best-effort sweep.
        }
    }

    private fun postIfActive(block: () -> Unit) {
        mainHandler.post {
            if (!disposed) {
                block()
            }
        }
    }

    private fun ensurePdfBoxInit() {
        if (!pdfBoxInitialized) {
            synchronized(this) {
                if (!pdfBoxInitialized) {
                    PDFBoxResourceLoader.init(activity.applicationContext)
                    pdfBoxInitialized = true
                }
            }
        }
    }

    fun dispose() {
        disposed = true
        pendingPickResult = null
        executor.shutdown()
    }

    /**
     * Accumulates contiguous text across PDFBox `writeString` calls on the same
     * visual line so multi-word cells remain merged while wide column gaps
     * (date, details, nominal, balance) stay cleanly separated.
     */
    private class SegmentTextStripper(
        private val pageIndex: Int,
    ) : PDFTextStripper() {

        val segments = mutableListOf<Map<String, Any>>()

        private var segText = StringBuilder()
        private var segLeft = 0f
        private var segTop = 0f
        private var segRight = 0f
        private var segBottom = 0f
        private var prevRight = 0f
        private var prevHeight = 0f

        init {
            sortByPosition = true
        }

        private fun flushSegment() {
            val value = segText.toString().trim()
            if (value.isNotEmpty()) {
                segments.add(
                    mapOf(
                        "pageIndex" to pageIndex,
                        "text" to value,
                        "left" to segLeft.toDouble(),
                        "top" to segTop.toDouble(),
                        "right" to segRight.toDouble(),
                        "bottom" to segBottom.toDouble(),
                    ),
                )
            }
            segText = StringBuilder()
        }

        @Throws(IOException::class)
        override fun writeLineSeparator() {
            flushSegment()
            super.writeLineSeparator()
        }

        @Throws(IOException::class)
        override fun endPage(page: com.tom_roush.pdfbox.pdmodel.PDPage?) {
            flushSegment()
            super.endPage(page)
        }

        @Throws(IOException::class)
        override fun writeString(text: String, textPositions: List<TextPosition>) {
            for (pos in textPositions) {
                val ch = pos.unicode ?: continue
                if (ch.isEmpty()) continue

                val left = pos.xDirAdj
                val height = if (pos.heightDir > 0f) pos.heightDir else 8f
                val top = pos.yDirAdj - height
                val right = left + pos.widthDirAdj
                val bottom = pos.yDirAdj

                if (segText.isEmpty()) {
                    segText.append(ch)
                    segLeft = left
                    segTop = top
                    segRight = right
                    segBottom = bottom
                    prevRight = right
                    prevHeight = height
                    continue
                }

                val gap = left - prevRight
                val verticalDiff = kotlin.math.abs(bottom - segBottom)
                val gapThreshold = maxOf(10f, prevHeight * 1.4f)

                if (gap > gapThreshold || verticalDiff > maxOf(3f, prevHeight * 0.6f)) {
                    flushSegment()
                    segText.append(ch)
                    segLeft = left
                    segTop = top
                    segRight = right
                    segBottom = bottom
                } else {
                    val wordGapThreshold = maxOf(1.5f, pos.widthOfSpace * 0.35f)
                    if (gap > wordGapThreshold && !segText.endsWith(' ') && !ch.startsWith(' ')) {
                        segText.append(' ')
                    }
                    segText.append(ch)
                    if (left < segLeft) segLeft = left
                    if (top < segTop) segTop = top
                    if (right > segRight) segRight = right
                    if (bottom > segBottom) segBottom = bottom
                }
                prevRight = right
                prevHeight = height
            }
            super.writeString(text, textPositions)
        }
    }
}
