package com.azurekiln.qfli.note

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * 平台能力：
 * - `qfli_note/documents`：其它 App「打开方式 / 分享」过来的 Markdown（冷启动暂存，Dart 用 takePending 取走）。
 * - `qflistudio/platform`：与鸿蒙端同名同参的文件选择、URI 读写、打开网址和分享，内核的 PickerService 直接可用。
 */
class MainActivity : FlutterActivity() {
    private val pending = mutableListOf<Map<String, Any?>>()
    private var documents: MethodChannel? = null
    private var documentsReady = false
    private var pendingResult: MethodChannel.Result? = null
    private var pendingRequest = 0
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 横竖屏切换等重建时 savedInstanceState 非空，Intent 已经处理过。
        if (savedInstanceState == null) describe(intent)?.let { pending.add(it) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val doc = describe(intent) ?: return
        val channel = documents
        if (channel == null || !documentsReady) pending.add(doc) else channel.invokeMethod("open", doc)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentsReady = false
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        documents = MethodChannel(messenger, "qfli_note/documents").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "takePending") {
                    val list = ArrayList(pending)
                    pending.clear()
                    documentsReady = true
                    result.success(list)
                } else {
                    result.notImplemented()
                }
            }
        }
        MethodChannel(messenger, "qflistudio/platform").setMethodCallHandler(::onPlatformCall)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        documentsReady = false
        documents?.setMethodCallHandler(null)
        documents = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    // ---------------------------------------------------------------- intents

    private fun describe(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW, Intent.ACTION_EDIT -> intent.data?.let { documentFor(it, intent) }
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                val stream = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                if (stream != null) {
                    documentFor(stream, intent)
                } else {
                    val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
                    val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
                    mapOf("text" to text, "name" to (subject?.let { "$it.md" } ?: "分享的文本.md"))
                }
            }
            else -> null
        }
    }

    private fun documentFor(uri: Uri, intent: Intent): Map<String, Any?> {
        persistUriPermission(uri, intent.flags)
        return mapOf("uri" to uri.toString(), "name" to displayName(uri))
    }

    private fun persistUriPermission(uri: Uri, grantFlags: Int) {
        val flags = grantFlags and
            (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        if (flags == 0) return
        try {
            // 只有带 PERSISTABLE 标记的授权才能持久化；失败时本次会话仍可读写。
            contentResolver.takePersistableUriPermission(uri, flags)
        } catch (e: SecurityException) {
            Log.w("QFLINote", "Persistent document access was not granted; access is temporary.", e)
        }
    }

    private fun displayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val name = cursor.getString(0)
                    if (!name.isNullOrEmpty()) return name
                }
            }
        } catch (e: Exception) {
        }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "document.md"
    }
    // --------------------------------------------------------------- platform

    private fun onPlatformCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openUrl" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrEmpty()) return result.error("INVALID_URL", "地址为空", null)
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("OPEN_FAILED", e.message, null)
                }
            }
            "shareText" -> {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("title"))
                    putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                }
                startActivity(Intent.createChooser(send, call.argument<String>("title")))
                result.success(null)
            }
            "pickDocument" -> {
                val folder = call.argument<Boolean>("folder") == true
                val intent = if (folder) {
                    Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                } else {
                    Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        // 各家文件管理器给 .md 报的 MIME 不统一，放开类型再由扩展名过滤。
                        type = "*/*"
                    }
                }
                launch(intent, if (folder) REQUEST_TREE else REQUEST_OPEN, result)
            }
            "saveDocument" -> {
                val name = call.argument<String>("suggestedName") ?: "untitled.md"
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mimeFor(name)
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                launch(intent, REQUEST_SAVE, result)
            }
            "pickPhotos" -> {
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/*"
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                launch(intent, REQUEST_PHOTOS, result)
            }
            "readUri" -> background(result) {
                val uri = Uri.parse(call.argument<String>("uri"))
                contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    ?: throw IllegalStateException("无法读取 $uri")
            }
            "writeUri" -> background(result) {
                val uri = Uri.parse(call.argument<String>("uri"))
                val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                val stream = try {
                    contentResolver.openOutputStream(uri, "wt")
                } catch (e: IllegalArgumentException) {
                    contentResolver.openOutputStream(uri, "w")
                } ?: throw IllegalStateException("无法写入 $uri")
                stream.use { it.write(bytes) }
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("PICKER_ERROR", e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }

    private fun launch(intent: Intent, request: Int, result: MethodChannel.Result) {
        if (pendingResult != null) return result.error("BUSY", "已有一个选择器在进行中", null)
        pendingResult = result
        pendingRequest = request
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, request)
        } catch (e: ActivityNotFoundException) {
            pendingResult = null
            result.error("NO_PICKER", "系统没有可用的文件选择器", null)
        }
    }

    @Deprecated("FlutterActivity 基于 Activity，没有 Activity Result API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        val result = pendingResult ?: return
        if (requestCode != pendingRequest) return
        pendingResult = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            return result.success(if (requestCode == REQUEST_PHOTOS) emptyList<Any>() else null)
        }
        if (requestCode == REQUEST_PHOTOS) {
            val uris = mutableListOf<Uri>()
            val clip = data.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) uris.add(clip.getItemAt(i).uri)
            } else {
                data.data?.let { uris.add(it) }
            }
            return result.success(uris.map { mapOf("uri" to it.toString(), "name" to displayName(it)) })
        }
        val uri = data.data ?: return result.success(null)
        // Persist exactly the modes returned by the provider, including read-only grants.
        persistUriPermission(uri, data.flags)
        result.success(mapOf("uri" to uri.toString(), "name" to displayName(uri)))
    }

    private fun mimeFor(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
        "md", "markdown" -> "text/markdown"
        "html", "htm" -> "text/html"
        "json" -> "application/json"
        "txt" -> "text/plain"
        else -> "application/octet-stream"
    }

    companion object {
        private const val REQUEST_OPEN = 7101
        private const val REQUEST_SAVE = 7102
        private const val REQUEST_TREE = 7103
        private const val REQUEST_PHOTOS = 7104
    }
}
