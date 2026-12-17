package com.statusvault.app

import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import androidx.documentfile.provider.DocumentFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest

class SafMediaStoreBridge(private val activity: Activity) {

    companion object {
        private const val REQ_CODE_OPEN_DOCUMENT_TREE = 41001
        private const val REQ_CODE_DELETE_MEDIA = 41002
        private const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
        private const val VAULT_SUBDIR = "StatusVault"
        private const val BUFFER_SIZE = 64 * 1024 // 64 KB lossless stream buffer
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var pendingTreeResult: MethodChannel.Result? = null
    private var pendingDeleteResult: MethodChannel.Result? = null

    fun dispose() {
        scope.cancel()
    }

    fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestFolderPermission" -> {
                val relativePath = call.argument<String>("relativePath") ?: ""
                launchFolderPicker(relativePath, result)
            }
            "hasPersistedPermission" -> {
                val treeUri = call.argument<String>("treeUri")
                result.success(checkPersistedPermission(treeUri))
            }
            "listStatuses" -> {
                val treeUri = call.argument<String>("treeUri")
                if (treeUri.isNullOrBlank()) {
                    result.error("INVALID_URI", "Tree URI is required", null)
                    return
                }
                scope.launch {
                    try {
                        val items = withContext(Dispatchers.IO) { listSafStatuses(treeUri) }
                        result.success(items)
                    } catch (e: Exception) {
                        result.error("LIST_ERROR", e.localizedMessage, null)
                    }
                }
            }
            "listSavedStatuses" -> {
                scope.launch {
                    try {
                        val items = withContext(Dispatchers.IO) { querySavedMediaStoreItems() }
                        result.success(items)
                    } catch (e: Exception) {
                        result.error("LIST_SAVED_ERROR", e.localizedMessage, null)
                    }
                }
            }
            "saveToGallery" -> {
                val contentUri = call.argument<String>("contentUri")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType")
                val isVideo = call.argument<Boolean>("isVideo") ?: false

                if (contentUri.isNullOrBlank() || fileName.isNullOrBlank() || mimeType.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing required save arguments", null)
                    return
                }
                scope.launch {
                    try {
                        val savedUri = withContext(Dispatchers.IO) {
                            copyStreamLosslessToMediaStore(
                                sourceUri = Uri.parse(contentUri),
                                displayName = fileName,
                                mimeType = mimeType,
                                isVideo = isVideo
                            )
                        }
                        result.success(savedUri?.toString())
                    } catch (e: Exception) {
                        result.error("SAVE_ERROR", e.localizedMessage, null)
                    }
                }
            }
            "deleteSavedMedia" -> {
                val mediaUri = call.argument<String>("mediaUri")
                if (mediaUri.isNullOrBlank()) {
                    result.error("INVALID_URI", "Media URI is required", null)
                    return
                }
                deleteMediaStoreItem(Uri.parse(mediaUri), result)
            }
            "materializeToCache" -> {
                val contentUri = call.argument<String>("contentUri")
                val fileName = call.argument<String>("fileName")
                if (contentUri.isNullOrBlank() || fileName.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "contentUri and fileName are required", null)
                    return
                }
                scope.launch {
                    try {
                        val path = withContext(Dispatchers.IO) {
                            copyUriToCacheFile(Uri.parse(contentUri), fileName)
                        }
                        result.success(path)
                    } catch (e: Exception) {
                        result.error("CACHE_ERROR", e.localizedMessage, null)
                    }
                }
            }
            "getVideoThumbnail" -> {
                val contentUri = call.argument<String>("contentUri")
                val cacheKey = call.argument<String>("cacheKey") ?: contentUri.orEmpty()
                if (contentUri.isNullOrBlank()) {
                    result.error("INVALID_URI", "contentUri is required", null)
                    return
                }
                scope.launch {
                    try {
                        val thumbPath = withContext(Dispatchers.IO) {
                            extractOrGetCachedThumbnail(Uri.parse(contentUri), cacheKey)
                        }
                        result.success(thumbPath)
                    } catch (e: Exception) {
                        result.success(null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun launchFolderPicker(relativePath: String, result: MethodChannel.Result) {
        if (pendingTreeResult != null) {
            result.error("BUSY", "Another folder picker request is already active", null)
            return
        }
        pendingTreeResult = result

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && relativePath.isNotBlank()) {
                val initialDocId = "primary:$relativePath"
                val initialUri = DocumentsContract.buildDocumentUri(
                    EXTERNAL_STORAGE_AUTHORITY,
                    initialDocId
                )
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, initialUri)
            }
        }
        activity.startActivityForResult(intent, REQ_CODE_OPEN_DOCUMENT_TREE)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQ_CODE_OPEN_DOCUMENT_TREE) {
            val callback = pendingTreeResult
            pendingTreeResult = null

            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val treeUri = data.data!!
                val takeFlags = data.flags and
                    (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                try {
                    activity.contentResolver.takePersistableUriPermission(
                        treeUri,
                        if (takeFlags != 0) takeFlags else Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                    callback?.success(treeUri.toString())
                } catch (e: SecurityException) {
                    callback?.error("PERMISSION_DENIED", e.localizedMessage, null)
                }
            } else {
                callback?.success(null)
            }
            return true
        }

        if (requestCode == REQ_CODE_DELETE_MEDIA) {
            val callback = pendingDeleteResult
            pendingDeleteResult = null
            callback?.success(resultCode == Activity.RESULT_OK)
            return true
        }

        return false
    }

    private fun checkPersistedPermission(treeUriString: String?): Boolean {
        if (treeUriString.isNullOrBlank()) return false
        val targetUri = Uri.parse(treeUriString)
        val hasPerm = activity.contentResolver.persistedUriPermissions.any { perm ->
            perm.uri == targetUri && perm.isReadPermission
        }
        if (!hasPerm) return false
        val docFile = DocumentFile.fromTreeUri(activity, targetUri)
        return docFile != null && docFile.exists() && docFile.canRead()
    }

    private fun listSafStatuses(treeUriString: String): List<Map<String, Any?>> {
        val treeUri = Uri.parse(treeUriString)
        val rootDoc = DocumentFile.fromTreeUri(activity, treeUri) ?: return emptyList()
        if (!rootDoc.exists() || !rootDoc.canRead()) return emptyList()

        val savedNames = getSavedFileNameSet()
        val results = mutableListOf<Map<String, Any?>>()

        val files = rootDoc.listFiles()
        for (doc in files) {
            if (!doc.isFile) continue
            val name = doc.name ?: continue
            // Strictly ignore .nomedia and hidden metadata files
            if (name.equals(".nomedia", ignoreCase = true) || name.startsWith(".")) continue

            val mime = doc.type ?: guessMimeType(name)
            val isImage = mime.startsWith("image/")
            val isVideo = mime.startsWith("video/")
            if (!isImage && !isVideo) continue

            val durationMs = if (isVideo) readVideoDurationMs(doc.uri) else null

            results.add(
                mapOf(
                    "id" to sha256(doc.uri.toString()),
                    "uri" to doc.uri.toString(),
                    "name" to name,
                    "mimeType" to mime,
                    "isVideo" to isVideo,
                    "sizeBytes" to doc.length(),
                    "lastModifiedMs" to doc.lastModified(),
                    "durationMs" to durationMs,
                    "isSaved" to savedNames.contains(name),
                    "isFromSavedFolder" to false
                )
            )
        }

        // Sort newest first by lastModified
        results.sortByDescending { (it["lastModifiedMs"] as? Long) ?: 0L }
        return results
    }

    private fun getSavedFileNameSet(): Set<String> {
        val names = HashSet<String>()
        val collections = listOf(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        )
        val projection = arrayOf(MediaStore.MediaColumns.DISPLAY_NAME)
        val selection: String
        val selectionArgs: Array<String>

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            selection = "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
            selectionArgs = arrayOf("%$VAULT_SUBDIR%")
        } else {
            @Suppress("DEPRECATION")
            selection = "${MediaStore.MediaColumns.DATA} LIKE ?"
            selectionArgs = arrayOf("%/$VAULT_SUBDIR/%")
        }

        for (collection in collections) {
            activity.contentResolver.query(
                collection,
                projection,
                selection,
                selectionArgs,
                null
            )?.use { cursor ->
                val nameIdx = cursor.getColumnIndex(MediaStore.MediaColumns.DISPLAY_NAME)
                while (cursor.moveToNext()) {
                    if (nameIdx >= 0) {
                        cursor.getString(nameIdx)?.let { names.add(it) }
                    }
                }
            }
        }
        return names
    }

    private fun querySavedMediaStoreItems(): List<Map<String, Any?>> {
        val items = mutableListOf<Map<String, Any?>>()
        items.addAll(querySavedCollection(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, isVideo = false))
        items.addAll(querySavedCollection(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, isVideo = true))
        items.sortByDescending { (it["lastModifiedMs"] as? Long) ?: 0L }
        return items
    }

    private fun querySavedCollection(collection: Uri, isVideo: Boolean): List<Map<String, Any?>> {
        val list = mutableListOf<Map<String, Any?>>()
        val projection = mutableListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_MODIFIED
        )
        if (isVideo) {
            projection.add(MediaStore.Video.VideoColumns.DURATION)
        }

        val selection: String
        val selectionArgs: Array<String>
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            selection = "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?"
            selectionArgs = arrayOf("%$VAULT_SUBDIR%")
        } else {
            @Suppress("DEPRECATION")
            selection = "${MediaStore.MediaColumns.DATA} LIKE ?"
            selectionArgs = arrayOf("%/$VAULT_SUBDIR/%")
        }

        activity.contentResolver.query(
            collection,
            projection.toTypedArray(),
            selection,
            selectionArgs,
            "${MediaStore.MediaColumns.DATE_MODIFIED} DESC"
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
            val nameCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
            val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.MIME_TYPE)
            val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
            val modCol = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_MODIFIED)
            val durCol = if (isVideo) cursor.getColumnIndex(MediaStore.Video.VideoColumns.DURATION) else -1

            while (cursor.moveToNext()) {
                val id = cursor.getLong(idCol)
                val name = cursor.getString(nameCol) ?: continue
                val mime = cursor.getString(mimeCol) ?: guessMimeType(name)
                val size = cursor.getLong(sizeCol)
                val modifiedMs = cursor.getLong(modCol) * 1000L
                val durationMs = if (isVideo && durCol >= 0) cursor.getLong(durCol) else null
                val contentUri = ContentUris.withAppendedId(collection, id)

                list.add(
                    mapOf(
                        "id" to "saved_${if (isVideo) "v" else "i"}_$id",
                        "uri" to contentUri.toString(),
                        "name" to name,
                        "mimeType" to mime,
                        "isVideo" to isVideo,
                        "sizeBytes" to size,
                        "lastModifiedMs" to modifiedMs,
                        "durationMs" to durationMs,
                        "isSaved" to true,
                        "isFromSavedFolder" to true
                    )
                )
            }
        }
        return list
    }

    /**
     * Lossless HD copy: streams raw bytes directly from SAF DocumentFile
     * into Android MediaStore (Pictures/StatusVault or Movies/StatusVault)
     * with zero re-encoding or compression.
     */
    private fun copyStreamLosslessToMediaStore(
        sourceUri: Uri,
        displayName: String,
        mimeType: String,
        isVideo: Boolean
    ): Uri? {
        val resolver = activity.contentResolver
        val collection = if (isVideo) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            }
        } else {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
        }

        val relativeDir = if (isVideo) {
            "${Environment.DIRECTORY_MOVIES}/$VAULT_SUBDIR"
        } else {
            "${Environment.DIRECTORY_PICTURES}/$VAULT_SUBDIR"
        }

        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativeDir)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
        }

        val destUri = resolver.insert(collection, values)
            ?: throw IllegalStateException("Failed to create MediaStore entry")

        try {
            resolver.openInputStream(sourceUri)?.use { input ->
                resolver.openOutputStream(destUri)?.use { output ->
                    val buffer = ByteArray(BUFFER_SIZE)
                    var read: Int
                    while (input.read(buffer).also { read = it } != -1) {
                        output.write(buffer, 0, read)
                    }
                    output.flush()
                } ?: throw IllegalStateException("Unable to open MediaStore output stream")
            } ?: throw IllegalStateException("Unable to open SAF source stream")

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val finalizeValues = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(destUri, finalizeValues, null, null)
            }
            return destUri
        } catch (e: Exception) {
            resolver.delete(destUri, null, null)
            throw e
        }
    }

    private fun deleteMediaStoreItem(mediaUri: Uri, result: MethodChannel.Result) {
        try {
            val rows = activity.contentResolver.delete(mediaUri, null, null)
            if (rows > 0) {
                result.success(true)
                return
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                pendingDeleteResult = result
                val pendingIntent = MediaStore.createDeleteRequest(
                    activity.contentResolver,
                    listOf(mediaUri)
                )
                activity.startIntentSenderForResult(
                    pendingIntent.intentSender,
                    REQ_CODE_DELETE_MEDIA,
                    null,
                    0,
                    0,
                    0
                )
            } else {
                result.success(false)
            }
        } catch (se: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                pendingDeleteResult = result
                val pendingIntent = MediaStore.createDeleteRequest(
                    activity.contentResolver,
                    listOf(mediaUri)
                )
                activity.startIntentSenderForResult(
                    pendingIntent.intentSender,
                    REQ_CODE_DELETE_MEDIA,
                    null,
                    0,
                    0,
                    0
                )
            } else {
                result.error("DELETE_DENIED", se.localizedMessage, null)
            }
        } catch (e: Exception) {
            result.error("DELETE_ERROR", e.localizedMessage, null)
        }
    }

    private fun copyUriToCacheFile(sourceUri: Uri, fileName: String): String {
        val cacheDir = File(activity.cacheDir, "status_media_cache").apply { mkdirs() }
        val safeName = "${sha256(sourceUri.toString()).take(12)}_${fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")}"
        val target = File(cacheDir, safeName)
        if (target.exists() && target.length() > 0) {
            return target.absolutePath
        }

        activity.contentResolver.openInputStream(sourceUri)?.use { input ->
            FileOutputStream(target).use { output ->
                val buffer = ByteArray(BUFFER_SIZE)
                var read: Int
                while (input.read(buffer).also { read = it } != -1) {
                    output.write(buffer, 0, read)
                }
                output.flush()
            }
        } ?: throw IllegalStateException("Cannot read source URI for cache")

        return target.absolutePath
    }

    private fun extractOrGetCachedThumbnail(videoUri: Uri, cacheKey: String): String? {
        val thumbDir = File(activity.cacheDir, "video_thumbs").apply { mkdirs() }
        val thumbFile = File(thumbDir, "${sha256(cacheKey).take(20)}.jpg")
        if (thumbFile.exists() && thumbFile.length() > 0) {
            return thumbFile.absolutePath
        }

        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(activity, videoUri)
            val bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(
                    500_000L,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                    480,
                    480
                )
            } else {
                retriever.getFrameAtTime(500_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            } ?: return null

            FileOutputStream(thumbFile).use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 82, out)
            }
            bitmap.recycle()
            thumbFile.absolutePath
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun readVideoDurationMs(videoUri: Uri): Long? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(activity, videoUri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun guessMimeType(name: String): String {
        val lower = name.lowercase()
        return when {
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".mp4") -> "video/mp4"
            lower.endsWith(".3gp") -> "video/3gpp"
            lower.endsWith(".mkv") -> "video/x-matroska"
            lower.endsWith(".webm") -> "video/webm"
            else -> "application/octet-stream"
        }
    }

    private fun sha256(input: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(input.toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }
}
