package com.privacyguard.app

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.documentfile.provider.DocumentFile
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.text.PDFTextStripper
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.concurrent.TimeUnit
import java.util.zip.ZipInputStream

/**
 * Local-only Android MediaStore & SAF document, PDF, OCR, DOCX, image,
 * and text file scanner. Never uploads file contents externally.
 */
object DocumentScanHelper {

    private const val MAX_TEXT_BYTES = 512 * 1024 // 512 KB streaming read cap
    private const val MAX_FILE_BYTES = 25 * 1024 * 1024L // 25 MB safety cap
    private const val MAX_OCR_PAGES = 3
    private const val MAX_DISCOVERED_FILES = 60

    private val textExtensions = setOf("txt", "csv", "json", "md", "log", "xml")
    private val imageExtensions = setOf("jpg", "jpeg", "png", "webp", "bmp")
    private val supportedExtensions =
        setOf("pdf", "docx") + textExtensions + imageExtensions

    /**
     * Discovers accessible files in shared storage (Downloads, Documents,
     * Pictures, Screenshots) using MediaStore under Android scoped storage.
     */
    fun discoverSharedFiles(context: Context): Map<String, Any?> {
        val discovered = LinkedHashMap<String, Map<String, Any?>>()
        var inaccessibleCount = 0

        val queries = mutableListOf<Uri>()
        queries.add(MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
        queries.add(MediaStore.Files.getContentUri("external"))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            queries.add(MediaStore.Downloads.EXTERNAL_CONTENT_URI)
        }

        val projection = mutableListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.SIZE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.MediaColumns.RELATIVE_PATH)
        }

        for (collectionUri in queries) {
            if (discovered.size >= MAX_DISCOVERED_FILES) break
            try {
                context.contentResolver.query(
                    collectionUri,
                    projection.toTypedArray(),
                    "${MediaStore.MediaColumns.SIZE} > 0",
                    null,
                    "${MediaStore.MediaColumns.DATE_MODIFIED} DESC",
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                    val nameCol = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
                    val mimeCol = cursor.getColumnIndex(MediaStore.MediaColumns.MIME_TYPE)
                    val sizeCol = cursor.getColumnIndex(MediaStore.MediaColumns.SIZE)
                    val pathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        cursor.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
                    } else {
                        -1
                    }

                    while (cursor.moveToNext() && discovered.size < MAX_DISCOVERED_FILES) {
                        val id = cursor.getLong(idCol)
                        val name = if (nameCol >= 0) cursor.getString(nameCol) ?: continue else continue
                        val ext = name.substringAfterLast('.', "").lowercase()
                        if (ext !in supportedExtensions) continue

                        val itemUri = ContentUris.withAppendedId(collectionUri, id).toString()
                        if (discovered.containsKey(itemUri)) continue

                        val mime = if (mimeCol >= 0) {
                            cursor.getString(mimeCol) ?: guessMime(name)
                        } else {
                            guessMime(name)
                        }
                        val sizeBytes = if (sizeCol >= 0 && !cursor.isNull(sizeCol)) {
                            cursor.getLong(sizeCol)
                        } else {
                            -1L
                        }
                        val relPath = if (pathCol >= 0) {
                            cursor.getString(pathCol) ?: "Shared Storage"
                        } else {
                            "Shared Storage"
                        }

                        discovered[itemUri] = mapOf(
                            "uri" to itemUri,
                            "name" to name,
                            "relativePath" to relPath,
                            "mimeType" to mime,
                            "sizeBytes" to sizeBytes,
                        )
                    }
                }
            } catch (_: SecurityException) {
                inaccessibleCount++
            } catch (_: Exception) {
                inaccessibleCount++
            }
        }

        // Also include any persisted SAF folders previously granted by the user.
        for (perm in context.contentResolver.persistedUriPermissions) {
            if (discovered.size >= MAX_DISCOVERED_FILES) break
            if (!perm.isReadPermission) continue
            try {
                val treeFiles = collectUrisFromTree(context, perm.uri)
                for (item in treeFiles) {
                    val uriStr = item["uri"] as? String ?: continue
                    val name = item["name"] as? String ?: continue
                    val ext = name.substringAfterLast('.', "").lowercase()
                    if (ext in supportedExtensions && !discovered.containsKey(uriStr)) {
                        discovered[uriStr] = item
                    }
                    if (discovered.size >= MAX_DISCOVERED_FILES) break
                }
            } catch (_: Exception) {
                inaccessibleCount++
            }
        }

        return mapOf(
            "files" to discovered.values.toList(),
            "inaccessibleCount" to inaccessibleCount,
        )
    }

    fun collectUrisFromTree(context: Context, treeUri: Uri): List<Map<String, Any?>> {
        val root = DocumentFile.fromTreeUri(context, treeUri) ?: return emptyList()
        val results = mutableListOf<Map<String, Any?>>()
        walkDocumentTree(root, results, depth = 0, parentPath = root.name ?: "Selected Folder")
        return results
    }

    private fun walkDocumentTree(
        node: DocumentFile,
        out: MutableList<Map<String, Any?>>,
        depth: Int,
        parentPath: String,
    ) {
        if (depth > 4 || out.size >= 100) return
        if (node.isFile) {
            val name = node.name ?: "unknown"
            out.add(
                mapOf(
                    "uri" to node.uri.toString(),
                    "name" to name,
                    "relativePath" to parentPath,
                    "mimeType" to (node.type ?: guessMime(name)),
                    "sizeBytes" to node.length(),
                ),
            )
            return
        }
        if (node.isDirectory) {
            val nextPath = "$parentPath/${node.name ?: ""}".trimEnd('/')
            for (child in node.listFiles()) {
                walkDocumentTree(child, out, depth + 1, nextPath)
            }
        }
    }

    fun describeUri(context: Context, uri: Uri): Map<String, Any?> {
        var name = "unknown"
        var size = -1L
        context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
            if (cursor.moveToFirst()) {
                if (nameIdx >= 0) name = cursor.getString(nameIdx) ?: name
                if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) size = cursor.getLong(sizeIdx)
            }
        }
        val mime = context.contentResolver.getType(uri) ?: guessMime(name)
        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "relativePath" to "Selected via SAF",
            "mimeType" to mime,
            "sizeBytes" to size,
        )
    }

    fun scanDocumentUri(context: Context, uriString: String): Map<String, Any?> {
        val uri = Uri.parse(uriString)
        val meta = describeUri(context, uri)
        val name = meta["name"] as String
        val mime = (meta["mimeType"] as String).lowercase()
        val sizeBytes = (meta["sizeBytes"] as Number).toLong()
        val ext = name.substringAfterLast('.', "").lowercase()

        if (sizeBytes > MAX_FILE_BYTES) {
            return mapOf(
                "uri" to uriString,
                "name" to name,
                "fileType" to ext.ifEmpty { mime },
                "status" to "failed",
                "error" to "File exceeds 25 MB local scan limit (${sizeBytes / (1024 * 1024)} MB).",
                "extractedText" to "",
                "usedOcr" to false,
            )
        }

        return try {
            when {
                mime == "application/pdf" || ext == "pdf" -> scanPdf(context, uri, name)
                ext == "docx" || mime == "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ->
                    scanDocx(context, uri, name)
                mime.startsWith("image/") || ext in imageExtensions -> scanImage(context, uri, name, ext)
                mime.startsWith("text/") || ext in textExtensions -> scanTextFile(context, uri, name, ext)
                else -> mapOf(
                    "uri" to uriString,
                    "name" to name,
                    "fileType" to ext.ifEmpty { mime },
                    "status" to "unsupported",
                    "error" to "Unsupported format ($mime). Supported: PDF, DOCX, images, TXT, CSV, JSON, MD, LOG, XML.",
                    "extractedText" to "",
                    "usedOcr" to false,
                )
            }
        } catch (e: SecurityException) {
            mapOf(
                "uri" to uriString,
                "name" to name,
                "fileType" to ext.ifEmpty { mime },
                "status" to "failed",
                "error" to "Access denied by Android scoped storage: ${e.message ?: "Permission revoked"}",
                "extractedText" to "",
                "usedOcr" to false,
            )
        } catch (e: Exception) {
            mapOf(
                "uri" to uriString,
                "name" to name,
                "fileType" to ext.ifEmpty { mime },
                "status" to "failed",
                "error" to "Unable to read file safely: ${e.message ?: "Corrupted or unreadable"}",
                "extractedText" to "",
                "usedOcr" to false,
            )
        }
    }

    private fun scanDocx(context: Context, uri: Uri, name: String): Map<String, Any?> {
        val sb = StringBuilder()
        var foundDocumentXml = false

        context.contentResolver.openInputStream(uri)?.use { stream ->
            ZipInputStream(stream).use { zis ->
                var entry = zis.nextEntry
                while (entry != null) {
                    if (entry.name == "word/document.xml") {
                        foundDocumentXml = true
                        val factory = XmlPullParserFactory.newInstance()
                        val parser = factory.newPullParser()
                        parser.setInput(InputStreamReader(zis))
                        var event = parser.eventType
                        while (event != XmlPullParser.END_DOCUMENT && sb.length < 40000) {
                            if (event == XmlPullParser.TEXT) {
                                val text = parser.text
                                if (!text.isNullOrBlank()) {
                                    sb.append(text).append(' ')
                                }
                            }
                            event = parser.next()
                        }
                        break
                    }
                    entry = zis.nextEntry
                }
            }
        } ?: return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to "docx",
            "status" to "failed",
            "error" to "Could not open DOCX input stream.",
            "extractedText" to "",
            "usedOcr" to false,
        )

        if (!foundDocumentXml) {
            return mapOf(
                "uri" to uri.toString(),
                "name" to name,
                "fileType" to "docx",
                "status" to "failed",
                "error" to "Corrupted or encrypted DOCX (missing word/document.xml).",
                "extractedText" to "",
                "usedOcr" to false,
            )
        }

        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to "docx",
            "status" to "completed",
            "error" to null,
            "extractedText" to sb.toString().trim().take(40000),
            "usedOcr" to false,
        )
    }

    private fun scanPdf(context: Context, uri: Uri, name: String): Map<String, Any?> {
        PDFBoxResourceLoader.init(context)
        var extracted = ""
        var usedOcr = false

        context.contentResolver.openInputStream(uri)?.use { stream ->
            try {
                PDDocument.load(stream).use { doc ->
                    if (doc.isEncrypted) {
                        return mapOf(
                            "uri" to uri.toString(),
                            "name" to name,
                            "fileType" to "pdf",
                            "status" to "encrypted",
                            "error" to "Password-protected / encrypted PDF cannot be inspected without decryption.",
                            "extractedText" to "",
                            "usedOcr" to false,
                        )
                    }
                    val stripper = PDFTextStripper().apply {
                        startPage = 1
                        endPage = minOf(doc.numberOfPages, 20)
                    }
                    extracted = stripper.getText(doc).trim()
                }
            } catch (_: InvalidPasswordException) {
                return mapOf(
                    "uri" to uri.toString(),
                    "name" to name,
                    "fileType" to "pdf",
                    "status" to "encrypted",
                    "error" to "Password-protected PDF cannot be read.",
                    "extractedText" to "",
                    "usedOcr" to false,
                )
            }
        } ?: return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to "pdf",
            "status" to "failed",
            "error" to "Could not open PDF input stream.",
            "extractedText" to "",
            "usedOcr" to false,
        )

        if (extracted.length < 20) {
            val ocrText = runPdfOcr(context, uri)
            if (ocrText.isNotBlank()) {
                extracted = ocrText
                usedOcr = true
            }
        }

        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to "pdf",
            "status" to "completed",
            "error" to null,
            "extractedText" to extracted.take(40000),
            "usedOcr" to usedOcr,
        )
    }

    private fun runPdfOcr(context: Context, uri: Uri): String {
        val pfd: ParcelFileDescriptor =
            context.contentResolver.openFileDescriptor(uri, "r") ?: return ""
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val sb = StringBuilder()
        pfd.use { descriptor ->
            PdfRenderer(descriptor).use { renderer ->
                val pageCount = minOf(renderer.pageCount, MAX_OCR_PAGES)
                for (i in 0 until pageCount) {
                    renderer.openPage(i).use { page ->
                        val width = (page.width * 1.5f).toInt().coerceIn(300, 1800)
                        val height = (page.height * 1.5f).toInt().coerceIn(300, 2400)
                        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                        try {
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val image = InputImage.fromBitmap(bitmap, 0)
                            val result = Tasks.await(recognizer.process(image), 15, TimeUnit.SECONDS)
                            if (result.text.isNotBlank()) {
                                sb.append(result.text).append('\n')
                            }
                        } finally {
                            bitmap.recycle()
                        }
                    }
                }
            }
        }
        return sb.toString().trim()
    }

    private fun scanImage(
        context: Context,
        uri: Uri,
        name: String,
        ext: String,
    ): Map<String, Any?> {
        val bitmap = context.contentResolver.openInputStream(uri)?.use { stream ->
            BitmapFactory.decodeStream(stream)
        } ?: return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to ext.ifEmpty { "image" },
            "status" to "failed",
            "error" to "Unable to decode image file.",
            "extractedText" to "",
            "usedOcr" to false,
        )

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        return try {
            val image = InputImage.fromBitmap(bitmap, 0)
            val result = Tasks.await(recognizer.process(image), 15, TimeUnit.SECONDS)
            mapOf(
                "uri" to uri.toString(),
                "name" to name,
                "fileType" to ext.ifEmpty { "image" },
                "status" to "completed",
                "error" to null,
                "extractedText" to result.text.take(40000),
                "usedOcr" to true,
            )
        } finally {
            bitmap.recycle()
        }
    }

    private fun scanTextFile(
        context: Context,
        uri: Uri,
        name: String,
        ext: String,
    ): Map<String, Any?> {
        val sb = StringBuilder()
        context.contentResolver.openInputStream(uri)?.use { stream ->
            BufferedReader(InputStreamReader(stream)).use { reader ->
                val buffer = CharArray(4096)
                var total = 0
                while (total < MAX_TEXT_BYTES) {
                    val read = reader.read(buffer)
                    if (read == -1) break
                    sb.appendRange(buffer, 0, read)
                    total += read
                }
            }
        } ?: return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to ext.ifEmpty { "txt" },
            "status" to "failed",
            "error" to "Could not open text file.",
            "extractedText" to "",
            "usedOcr" to false,
        )

        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "fileType" to ext.ifEmpty { "txt" },
            "status" to "completed",
            "error" to null,
            "extractedText" to sb.toString().take(40000),
            "usedOcr" to false,
        )
    }

    private fun guessMime(name: String): String {
        val ext = name.substringAfterLast('.', "").lowercase()
        return when (ext) {
            "pdf" -> "application/pdf"
            "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            "txt", "log", "md", "csv" -> "text/plain"
            "json" -> "application/json"
            "xml" -> "text/xml"
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "webp" -> "image/webp"
            else -> "application/octet-stream"
        }
    }
}
