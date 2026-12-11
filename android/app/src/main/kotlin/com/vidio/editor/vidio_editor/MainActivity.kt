package com.vidio.editor.vidio_editor

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import androidx.annotation.NonNull
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.vidio.editor.vidio_editor.vpn.WireGuardVpnBridge
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.vidio.editor/gallery"
    private val TAG = "VidioGallery"
    private val PREFS_NAME = "vidio_audio_prefs"
    private val KEY_PERMANENT_AUDIO_FOLDER = "permanent_audio_folder_uri"

    private val REQ_SELECT_PERMANENT_FOLDER = 4101
    private val REQ_SELECT_ONE_TIME_FOLDER = 4102
    private val REQ_PICK_AUDIO_FROM_FOLDER = 4103

    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        WireGuardVpnBridge.attach(this, flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveVideoToGallery" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_PATH", "filePath cannot be null", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val galleryPath = saveVideoToMediaStore(filePath)
                        result.success(galleryPath)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to save video to MediaStore: ${e.message}", e)
                        result.error("SAVE_FAILED", e.message, null)
                    }
                }
                "openVideo" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_PATH", "filePath cannot be null", null)
                        return@setMethodCallHandler
                    }
                    try {
                        openVideoInExternalApp(filePath)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to open video: ${e.message}", e)
                        result.error("OPEN_FAILED", e.message, null)
                    }
                }
                "scanFile" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath != null) {
                        scanFileInSystem(filePath)
                    }
                    result.success(true)
                }
                "selectAudioFolder" -> {
                    val saveAsPermanent = call.argument<Boolean>("saveAsPermanent") ?: true
                    launchFolderPicker(
                        requestCode = if (saveAsPermanent) REQ_SELECT_PERMANENT_FOLDER else REQ_SELECT_ONE_TIME_FOLDER,
                        result = result
                    )
                }
                "getPermanentAudioFolder" -> {
                    try {
                        val info = getSavedPermanentFolderInfo()
                        result.success(info)
                    } catch (e: Exception) {
                        result.error("FOLDER_ERROR", e.message, null)
                    }
                }
                "clearPermanentAudioFolder" -> {
                    getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .remove(KEY_PERMANENT_AUDIO_FOLDER)
                        .apply()
                    result.success(true)
                }
                "saveAudioToFolder" -> {
                    val filePath = call.argument<String>("filePath")
                    val fileName = call.argument<String>("fileName")
                    val folderUriStr = call.argument<String>("folderUri")
                        ?: getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            .getString(KEY_PERMANENT_AUDIO_FOLDER, null)

                    if (filePath == null || fileName == null) {
                        result.error("INVALID_ARGS", "filePath and fileName are required", null)
                        return@setMethodCallHandler
                    }
                    if (folderUriStr == null) {
                        result.error("NO_FOLDER", "No target folder selected", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val savedInfo = writeAudioToTreeUri(
                                sourcePath = filePath,
                                requestedName = fileName,
                                treeUri = Uri.parse(folderUriStr)
                            )
                            runOnUiThread { result.success(savedInfo) }
                        } catch (e: Exception) {
                            Log.e(TAG, "Failed to save audio to folder: ${e.message}", e)
                            runOnUiThread { result.error("SAVE_AUDIO_FAILED", e.message, null) }
                        }
                    }.start()
                }
                "pickAudioFromPermanentFolder" -> {
                    val folderUriStr = call.argument<String>("folderUri")
                        ?: getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            .getString(KEY_PERMANENT_AUDIO_FOLDER, null)
                    launchAudioFilePicker(folderUriStr, result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun launchFolderPicker(requestCode: Int, result: MethodChannel.Result) {
        pendingResult?.success(null)
        pendingResult = result

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                )
            }
            startActivityForResult(intent, requestCode)
        } catch (e: Exception) {
            pendingResult = null
            result.error("PICKER_ERROR", e.message, null)
        }
    }

    private fun launchAudioFilePicker(folderUriStr: String?, result: MethodChannel.Result) {
        pendingResult?.success(null)
        pendingResult = result

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "audio/*"
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                if (folderUriStr != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        val treeUri = Uri.parse(folderUriStr)
                        val initialDocUri = DocumentsContract.buildDocumentUriUsingTree(
                            treeUri,
                            DocumentsContract.getTreeDocumentId(treeUri)
                        )
                        putExtra(DocumentsContract.EXTRA_INITIAL_URI, initialDocUri)
                    } catch (e: Exception) {
                        Log.w(TAG, "Could not set EXTRA_INITIAL_URI: ${e.message}")
                    }
                }
            }
            startActivityForResult(intent, REQ_PICK_AUDIO_FROM_FOLDER)
        } catch (e: Exception) {
            pendingResult = null
            result.error("PICKER_ERROR", e.message, null)
        }
    }

    override fun onDestroy() {
        WireGuardVpnBridge.detach()
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (WireGuardVpnBridge.handleActivityResult(requestCode, resultCode)) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_SELECT_PERMANENT_FOLDER || requestCode == REQ_SELECT_ONE_TIME_FOLDER) {
            val callback = pendingResult ?: return
            pendingResult = null

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }

            val treeUri = data.data!!
            try {
                if (requestCode == REQ_SELECT_PERMANENT_FOLDER) {
                    val takeFlags = (data.flags and
                        (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)) or
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    contentResolver.takePersistableUriPermission(
                        treeUri,
                        takeFlags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    )
                    getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putString(KEY_PERMANENT_AUDIO_FOLDER, treeUri.toString())
                        .apply()
                }
                val info = mapOf(
                    "uri" to treeUri.toString(),
                    "displayName" to getFriendlyFolderName(treeUri)
                )
                callback.success(info)
            } catch (e: Exception) {
                Log.e(TAG, "Error persisting folder URI: ${e.message}", e)
                callback.error("PERMISSION_ERROR", e.message, null)
            }
            return
        }

        if (requestCode == REQ_PICK_AUDIO_FROM_FOLDER) {
            val callback = pendingResult ?: return
            pendingResult = null

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }

            val pickedUri = data.data!!
            Thread {
                try {
                    val fileName = resolveDisplayName(pickedUri) ?: "audio_${System.currentTimeMillis()}.mp3"
                    val importDir = File(filesDir, "imported_audio")
                    if (!importDir.exists()) importDir.mkdirs()

                    val safeName = fileName.replace(Regex("[^a-zA-Z0-9._\\- ]"), "_")
                    val destFile = File(importDir, "${System.currentTimeMillis()}_$safeName")

                    contentResolver.openInputStream(pickedUri)?.use { input ->
                        FileOutputStream(destFile).use { output ->
                            input.copyTo(output)
                        }
                    } ?: throw Exception("Unable to read selected audio file")

                    val info = mapOf(
                        "filePath" to destFile.absolutePath,
                        "fileName" to fileName
                    )
                    runOnUiThread { callback.success(info) }
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to import picked audio: ${e.message}", e)
                    runOnUiThread { callback.error("IMPORT_AUDIO_FAILED", e.message, null) }
                }
            }.start()
        }
    }

    private fun getSavedPermanentFolderInfo(): Map<String, String>? {
        val uriStr = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_PERMANENT_AUDIO_FOLDER, null) ?: return null

        val uri = Uri.parse(uriStr)
        val hasPersistedPerm = contentResolver.persistedUriPermissions.any {
            it.uri == uri && it.isWritePermission && it.isReadPermission
        }
        if (!hasPersistedPerm) {
            return null
        }

        return mapOf(
            "uri" to uriStr,
            "displayName" to getFriendlyFolderName(uri)
        )
    }

    private fun getFriendlyFolderName(treeUri: Uri): String {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(treeUri)
            if (docId.startsWith("primary:")) {
                val sub = docId.removePrefix("primary:").trim('/')
                if (sub.isEmpty()) "Internal Storage" else "Internal Storage / ${sub.replace("/", " / ")}"
            } else {
                docId.replace(":", " / ").replace("/", " / ")
            }
        } catch (e: Exception) {
            treeUri.lastPathSegment ?: "Selected Folder"
        }
    }

    private fun writeAudioToTreeUri(
        sourcePath: String,
        requestedName: String,
        treeUri: Uri
    ): Map<String, String> {
        val sourceFile = File(sourcePath)
        if (!sourceFile.exists()) {
            throw Exception("Converted MP3 file does not exist: $sourcePath")
        }

        val cleanBase = requestedName
            .replace(Regex("[\\\\/:*?\"<>|]"), "_")
            .trim()
            .ifEmpty { "yt_audio_${System.currentTimeMillis()}" }
        val safeFileName = if (cleanBase.lowercase().endsWith(".mp3")) cleanBase else "$cleanBase.mp3"

        val parentDocUri = DocumentsContract.buildDocumentUriUsingTree(
            treeUri,
            DocumentsContract.getTreeDocumentId(treeUri)
        )
        val createdUri = DocumentsContract.createDocument(
            contentResolver,
            parentDocUri,
            "audio/mpeg",
            safeFileName
        ) ?: throw Exception("Failed to create MP3 file in selected folder")

        contentResolver.openOutputStream(createdUri)?.use { output ->
            FileInputStream(sourceFile).use { input ->
                input.copyTo(output)
            }
        } ?: throw Exception("Failed to open output stream for destination folder")

        val resolvedLocal = tryResolvePrimaryPath(treeUri, safeFileName)
        if (resolvedLocal != null) {
            scanAudioFileInSystem(resolvedLocal)
        }

        return mapOf(
            "savedName" to (resolveDisplayName(createdUri) ?: safeFileName),
            "folderName" to getFriendlyFolderName(treeUri),
            "docUri" to createdUri.toString(),
            "localPath" to (resolvedLocal ?: "")
        )
    }

    private fun tryResolvePrimaryPath(treeUri: Uri, fileName: String): String? {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(treeUri)
            if (docId.startsWith("primary:")) {
                val sub = docId.removePrefix("primary:").trim('/')
                val root = Environment.getExternalStorageDirectory()
                val folder = if (sub.isEmpty()) root else File(root, sub)
                val target = File(folder, fileName)
                if (target.exists()) target.absolutePath else null
            } else {
                null
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else null
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun scanAudioFileInSystem(filePath: String) {
        try {
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(filePath),
                arrayOf("audio/mpeg")
            ) { path, uri ->
                Log.d(TAG, "Audio scanned: $path -> $uri")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error scanning audio file: ${e.message}", e)
        }
    }

    private fun saveVideoToMediaStore(sourcePath: String): String {
        val sourceFile = File(sourcePath)
        if (!sourceFile.exists()) {
            throw Exception("Source video file does not exist: $sourcePath")
        }

        val timestamp = System.currentTimeMillis()
        val fileName = "Vidio_$timestamp.mp4"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.TITLE, fileName)
                put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/VidioEditor")
                put(MediaStore.Video.Media.DATE_ADDED, timestamp / 1000)
                put(MediaStore.Video.Media.DATE_MODIFIED, timestamp / 1000)
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }

            val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val uri = contentResolver.insert(collection, values)
                ?: throw Exception("Could not insert video entry into MediaStore")

            contentResolver.openOutputStream(uri)?.use { outputStream ->
                FileInputStream(sourceFile).use { inputStream ->
                    inputStream.copyTo(outputStream)
                }
            }

            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)

            val publicFile = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
                "VidioEditor/$fileName"
            )

            scanFileInSystem(publicFile.absolutePath)
            return publicFile.absolutePath
        } else {
            val moviesDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
                "VidioEditor"
            )
            if (!moviesDir.exists()) {
                moviesDir.mkdirs()
            }
            val destFile = File(moviesDir, fileName)
            FileInputStream(sourceFile).use { input ->
                FileOutputStream(destFile).use { output ->
                    input.copyTo(output)
                }
            }

            scanFileInSystem(destFile.absolutePath)
            return destFile.absolutePath
        }
    }

    private fun scanFileInSystem(filePath: String) {
        try {
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(filePath),
                arrayOf("video/mp4")
            ) { path, uri ->
                Log.d(TAG, "MediaScanner indexed: $path -> $uri")
            }

            val scanIntent = Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE)
            scanIntent.data = Uri.fromFile(File(filePath))
            sendBroadcast(scanIntent)
        } catch (e: Exception) {
            Log.e(TAG, "Error scanning file: ${e.message}", e)
        }
    }

    private fun openVideoInExternalApp(filePath: String) {
        val file = File(filePath)
        val uri = try {
            FileProvider.getUriForFile(
                applicationContext,
                "${applicationContext.packageName}.fileprovider",
                file
            )
        } catch (e: Exception) {
            Uri.fromFile(file)
        }

        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "video/mp4")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(Intent.createChooser(intent, "Open Video"))
    }
}
