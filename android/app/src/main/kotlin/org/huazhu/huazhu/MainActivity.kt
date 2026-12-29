package org.huazhu.huazhu

import android.app.Activity
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val SAVE_DOCUMENT = 4101
    }

    private var filesChannel: MethodChannel? = null
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null

    @Suppress("DEPRECATION")
    override fun setTaskDescription(description: android.app.ActivityManager.TaskDescription) {
        if (Build.VERSION.SDK_INT in 28..32) {
            super.setTaskDescription(android.app.ActivityManager.TaskDescription(
                description.label ?: applicationInfo.loadLabel(packageManager).toString(),
                R.mipmap.ic_launcher, description.primaryColor
            ))
        } else {
            super.setTaskDescription(description)
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "ecjtu/android_files")
        filesChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "saveDocument" -> {
                    if (saveResult != null) {
                        result.error("busy", "正在保存其他文件", null)
                        return@setMethodCallHandler
                    }
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name")
                    if (bytes == null || name.isNullOrBlank()) {
                        result.error("save", "文件内容或名称无效", null)
                        return@setMethodCallHandler
                    }
                    saveBytes = bytes
                    saveResult = result
                    try {
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = call.argument<String>("mimeType") ?: "application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE, name)
                        }, SAVE_DOCUMENT)
                    } catch (_: Exception) {
                        saveResult = null
                        saveBytes = null
                        result.error("save", "无法打开文件保存界面", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(engine: FlutterEngine) {
        filesChannel?.setMethodCallHandler(null)
        filesChannel = null
        saveBytes = null
        saveResult?.success(null)
        saveResult = null
        super.cleanUpFlutterEngine(engine)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_DOCUMENT) return
        val result = saveResult ?: return
        val bytes = saveBytes ?: return
        saveBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            saveResult = null
            result.success(null)
            return
        }
        Thread {
            val saved = try {
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) } != null
            } catch (_: Exception) {
                false
            }
            runOnUiThread {
                if (saveResult !== result) return@runOnUiThread
                saveResult = null
                if (saved) result.success(uri.toString())
                else result.error("save", "文件保存失败", null)
            }
        }.start()
    }
}
