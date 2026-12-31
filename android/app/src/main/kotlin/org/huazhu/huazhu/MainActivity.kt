package org.huazhu.huazhu

import android.graphics.RenderEffect
import android.graphics.BlendMode
import android.app.Activity
import androidx.lifecycle.setViewTreeLifecycleOwner
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    @Suppress("DEPRECATION")
    override fun getFlutterShellArgs() = super.getFlutterShellArgs().apply {
        // ARM translation on x86 can alias Vulkan hardware buffers across platform views.
        if (Build.SUPPORTED_ABIS.firstOrNull()?.startsWith("x86") == true &&
            Build.SUPPORTED_ABIS.contains("arm64-v8a")) {
            add("--enable-impeller=false")
        }
    }

    @Suppress("DEPRECATION")
    override fun setTaskDescription(description: android.app.ActivityManager.TaskDescription) {
        if (Build.VERSION.SDK_INT in 28..32) {
            super.setTaskDescription(android.app.ActivityManager.TaskDescription(
                description.label ?: getString(R.string.app_name),
                R.mipmap.ic_launcher, description.primaryColor
            ))
        } else {
            super.setTaskDescription(description)
        }
    }

    @androidx.annotation.RequiresApi(31)
    private fun applyPaneFocus(sigma: Float) {
        val host = findViewById<android.view.View>(android.R.id.content)
        if (sigma <= 0f) {
            host.setRenderEffect(null)
            return
        }
        val density = resources.displayMetrics.density
        val inset = host.rootWindowInsets?.getInsets(android.view.WindowInsets.Type.statusBars())?.top ?: 0
        val mask = RenderEffect.createShaderEffect(android.graphics.LinearGradient(
            0f, inset + 63f * density, 0f, inset + 89f * density,
            android.graphics.Color.TRANSPARENT, android.graphics.Color.BLACK,
            android.graphics.Shader.TileMode.CLAMP))
        val original = RenderEffect.createOffsetEffect(0f, 0f)
        // RenderEffect takes a blur radius. Skia converts it to sigma as
        // radius / sqrt(3) + 0.5 in physical pixels.
        val radius = ((sigma * density - .5f) * 1.73205f).coerceAtLeast(.1f)
        val blurred = RenderEffect.createBlurEffect(radius, radius, android.graphics.Shader.TileMode.CLAMP)
        val body = RenderEffect.createBlendModeEffect(blurred, mask, BlendMode.DST_IN)
        host.setRenderEffect(RenderEffect.createBlendModeEffect(original, body, BlendMode.SRC_OVER))
    }

    private var loginActive = false
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null
    private var saveFile: File? = null
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        window.decorView.setViewTreeLifecycleOwner(this)
        val supported = Build.VERSION.SDK_INT >= 33 && engine.platformViewsController.registry
            .registerViewFactory("huazhu/backdrop", BackdropFactory(engine.dartExecutor.binaryMessenger))
        MethodChannel(engine.dartExecutor.binaryMessenger, "huazhu/backdrop").setMethodCallHandler { call, result ->
            when (call.method) {
                "supported" -> result.success(supported)
                "paneBlur" -> {
                    if (supported && Build.VERSION.SDK_INT >= 33) {
                        applyPaneFocus((call.arguments as? Number)?.toFloat() ?: 0f)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ecjtu/login_chrome").setMethodCallHandler { call, result ->
            if (call.method == "setLoginActive") {
                loginActive = call.argument<Boolean>("active") == true
                applyLoginStatusBar()
                result.success(null)
            } else result.notImplemented()
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "ecjtu/android_files").setMethodCallHandler { call, result ->
            when (call.method) {
                "getVersion" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    result.success(mapOf("version" to info.versionName!!.substringBefore(" "), "build" to if (Build.VERSION.SDK_INT >= 28) info.longVersionCode.toInt() else info.versionCode, "packageName" to packageName, "cache" to cacheDir.absolutePath))
                }
                "sharePage" -> {
                    val share = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    }
                    startActivity(Intent.createChooser(share, null))
                    result.success(null)
                }
                "noticeTitleWords" -> {
                    val title = call.arguments as String
                    val iterator = java.text.BreakIterator.getWordInstance(java.util.Locale.CHINA)
                    iterator.setText(title)
                    val words = mutableListOf<String>()
                    var start = iterator.first()
                    var end = iterator.next()
                    while (end != java.text.BreakIterator.DONE) {
                        if (end - start in 2..12) words.add(title.substring(start, end))
                        start = end
                        end = iterator.next()
                    }
                    result.success(words)
                }
                "saveDocument" -> {
                    if (saveResult != null) { result.error("busy", "正在保存其他文件", null); return@setMethodCallHandler }
                    try {
                        val staged = call.argument<String>("staged")
                        saveFile = staged?.let {
                            require(it.matches(Regex("document-export-[a-zA-Z0-9_-]+")))
                            val local = File(cacheDir, "$it/content")
                            require(local.canonicalFile == File(cacheDir.canonicalFile, "$it/content") && local.isFile)
                            local
                        }
                        saveBytes = call.argument<ByteArray>("bytes")
                        require((saveFile == null) != (saveBytes == null))
                        saveResult = result
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = call.argument<String>("mimeType") ?: "application/pdf"
                            putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                        }, 4101)
                    } catch (error: Exception) {
                        saveResult = null
                        saveBytes = null
                        saveFile = null
                        result.error("save", "无法打开文件保存界面", null)
                    }
                }
                "installUpdate" -> {
                    if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success(false)
                    } else {
                        val file = File(call.argument<String>("path")!!).canonicalFile
                        if (!file.path.startsWith(cacheDir.canonicalPath + File.separator) || !file.name.endsWith(".apk")) {
                            result.error("path", "安装包路径无效", null)
                        } else {
                            val info = packageManager.getPackageArchiveInfo(file.path, 0)
                            if (info?.packageName != packageName) { result.error("package", "更新包与当前应用不匹配", null) }
                            else {
                                val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
                                startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                result.success(true)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    private fun applyLoginStatusBar() {
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        controller.show(WindowInsetsCompat.Type.statusBars())
        if (loginActive) {
            controller.isAppearanceLightStatusBars = true
            if (Build.VERSION.SDK_INT < 35) {
                @Suppress("DEPRECATION")
                window.statusBarColor = android.graphics.Color.WHITE
            }
        }
    }
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && loginActive) applyLoginStatusBar()
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4101) return
        val result = saveResult ?: return
        val bytes = saveBytes
        val source = saveFile
        saveResult = null
        saveBytes = null
        saveFile = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { result.success(null); return }
        Thread {
            try {
                val output = contentResolver.openOutputStream(uri, "wt") ?: throw Exception("empty stream")
                output.use { stream ->
                    if (source != null) {
                        source.inputStream().use { it.copyTo(stream, 64 * 1024) }
                    } else {
                        stream.write(requireNotNull(bytes))
                    }
                }
                runOnUiThread { result.success(uri.toString()) }
            } catch (error: Exception) { runOnUiThread { result.error("save", "文件保存失败", null) } }
        }.start()
    }
}
