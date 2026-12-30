package org.huazhu.huazhu

import android.content.Context
import android.view.View
import com.huazhu.backdrop.FrameSource
import com.huazhu.backdrop.GlassHost
import io.flutter.embedding.android.FlutterView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.lang.ref.WeakReference

internal class BackdropFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    private var flutter = WeakReference<FlutterView>(null)
    private val frames = FrameSource { flutter.get()?.currentImageSurface }

    override fun create(context: Context, id: Int, args: Any?): PlatformView {
        val channel = MethodChannel(messenger, "huazhu/backdrop/$id")
        val config = args as Map<*, *>
        val host = GlassHost(context, frames, config) {
            channel.invokeMethod("change", it)
        }
        channel.setMethodCallHandler { call, result ->
            if (call.method == "update") {
                host.update(call.arguments as Map<*, *>) { result.success(null) }
            } else if (call.method == "awaitDraw") {
                host.awaitDraw { result.success(null) }
            } else result.notImplemented()
        }
        return object : PlatformView {
            override fun getView(): View = host
            override fun onFlutterViewAttached(view: View) {
                flutter = WeakReference(view as FlutterView)
            }
            override fun dispose() {
                channel.setMethodCallHandler(null)
                host.release()
            }
        }
    }
}
