package com.zoompdf.zoompdf

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "y3pdf/open"
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialFile" -> result.success(resolveIntentToPath(intent))
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(newIntent: Intent) {
        super.onNewIntent(newIntent)
        setIntent(newIntent)
        val path = resolveIntentToPath(newIntent)
        if (path != null) {
            channel?.invokeMethod("onFileOpened", path)
        }
    }

    /** If the intent is a VIEW/SEND of a PDF, copy it to cache and return the local path. */
    private fun resolveIntentToPath(intent: Intent?): String? {
        if (intent == null) return null
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> intent.getParcelableExtra(Intent.EXTRA_STREAM)
            else -> null
        } ?: return null
        return try {
            copyUriToCache(uri!!)
        } catch (e: Exception) {
            null
        }
    }

    private fun copyUriToCache(uri: Uri): String? {
        if (uri.scheme == "file") {
            return uri.path
        }
        val name = queryDisplayName(uri) ?: "document.pdf"
        val safeName = if (name.lowercase().endsWith(".pdf")) name else "$name.pdf"
        val outFile = File(cacheDir, "opened_${System.currentTimeMillis()}_$safeName")
        contentResolver.openInputStream(uri)?.use { input ->
            outFile.outputStream().use { output ->
                input.copyTo(output)
            }
        } ?: return null
        return outFile.absolutePath
    }

    private fun queryDisplayName(uri: Uri): String? {
        var name: String? = null
        try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                val idx = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                if (idx >= 0 && c.moveToFirst()) {
                    name = c.getString(idx)
                }
            }
        } catch (_: Exception) {}
        return name
    }
}
