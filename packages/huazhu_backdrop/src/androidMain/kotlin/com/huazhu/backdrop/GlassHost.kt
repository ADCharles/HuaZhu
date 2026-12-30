package com.huazhu.backdrop

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.content.res.Configuration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import android.graphics.RenderNode
import android.os.Build
import android.view.View
import android.view.ViewTreeObserver
import android.widget.FrameLayout
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.ComposeView
import androidx.lifecycle.*
import androidx.savedstate.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class FrameSource(private val source: () -> View?) : ViewTreeObserver.OnPreDrawListener {
    private val node = RenderNode("HuaZhuFlutterContent")
    private val clients = mutableSetOf<GlassHost>()
    private var previous: View? = null
    private val origin = IntArray(2)

    fun attach(view: GlassHost) {
        if (clients.isEmpty()) view.viewTreeObserver.addOnPreDrawListener(this)
        clients.add(view)
    }

    fun detach(view: GlassHost) {
        clients.remove(view)
        if (clients.isEmpty()) {
            view.viewTreeObserver.removeOnPreDrawListener(this)
            node.discardDisplayList()
            previous = null
        }
    }

    override fun onPreDraw(): Boolean {
        val layer = source() ?: return true
        if (layer.width <= 0 || layer.height <= 0) return true
        val reset = previous !== layer || !node.hasDisplayList() ||
            node.width != layer.width || node.height != layer.height
        var visible = false
        for (client in clients) {
            if (!client.isShown) continue
            if (!visible) {
                visible = true
                if (reset || layer.isDirty) {
                    previous = layer
                    if (reset) node.setPosition(0, 0, layer.width, layer.height)
                    val recording = node.beginRecording()
                    try { layer.draw(recording) } finally { node.endRecording() }
                }
                layer.getLocationInWindow(origin)
            }
            // RenderThread follows the shared node. Only the sampling transform needs re-recording.
            client.position(origin, reset)
        }
        // Flutter can clear isDirty while the last client is hidden.
        if (!visible && previous != null && (reset || layer.isDirty)) {
            node.discardDisplayList()
            previous = null
        }
        return true
    }

    fun draw(canvas: android.graphics.Canvas) {
        if (canvas.isHardwareAccelerated && node.hasDisplayList()) canvas.drawRenderNode(node)
    }
}

class GlassHost(context: Context, private val frames: FrameSource,
                args: Map<*, *>, emit: (Double) -> Unit) :
    FrameLayout(context), SavedStateRegistryOwner, ViewTreeObserver.OnDrawListener {
    private companion object {
        val samplePaint = android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG)
    }

    private val owner = LifecycleRegistry(this)
    override val lifecycle: Lifecycle get() = owner
    private val registry = SavedStateRegistryController.create(this)
    override val savedStateRegistry get() = registry.savedStateRegistry
    private val controls = Controls(args["kind"] as String, emit)
    private val compose = ComposeView(context)
    private val isolated = args["isolated"] == true
    private var trackBackground: Int? = null
    private var localFrame: android.graphics.Bitmap? = null
    private var iconDecode: Job? = null
    private val isInlineControl get() = controls.kind == "toggle" || controls.kind == "slider"
    private var inlineDraw: InlineDraw? = null
    private var pendingDraw: (() -> Unit)? = null
    private var postedDraw: (() -> Unit)? = null
    private val sampleBounds = android.graphics.Rect()
    private val coordinates = IntArray(2)
    private var leftPx = 0
    private var topPx = 0

    init {
        registry.performRestore(null)
        setViewTreeLifecycleOwner(this)
        setViewTreeSavedStateRegistryOwner(this)
        owner.currentState = Lifecycle.State.CREATED
        update(args)
        addView(compose, LayoutParams(-1, -1))
        compose.setContent {
            val config = LocalConfiguration.current
            val themed = remember(config, controls.dark) {
                Configuration(config).apply {
                    uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                        (if (controls.dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO)
                }
            }
            CompositionLocalProvider(LocalConfiguration provides themed) {
              controls.Content {
                drawIntoCanvas {
                    val canvas = it.nativeCanvas
                    if (isolated) {
                        trackBackground?.let { color -> canvas.drawColor(color) }
                        val bitmap = localFrame
                        if (bitmap != null) {
                            sampleBounds.set(0, 0, this@GlassHost.width, this@GlassHost.height)
                            canvas.drawBitmap(bitmap, null, sampleBounds, samplePaint)
                        }
                    } else {
                        val save = canvas.save()
                        canvas.translate(-leftPx.toFloat(), -topPx.toFloat())
                        frames.draw(canvas)
                        canvas.restoreToCount(save)
                    }
                }
              }
            }
        }
    }

    private var blurPx = 0f

    fun update(args: Map<*, *>, onComplete: () -> Unit = {}) {
        if (args["clearFrame"] == true) {
            if (localFrame != null) {
                localFrame = null
                controls.frame++
            }
            onComplete()
            return
        }
        (args["image"] as? ByteArray)?.let { bytes ->
            val w = (args["width"] as Number).toInt()
            val h = (args["height"] as Number).toInt()
            if (w > 0 && h > 0 && bytes.size == w * h * 4) {
                val frame = localFrame?.takeIf { it.width == w && it.height == h }
                    ?: android.graphics.Bitmap.createBitmap(w,h,android.graphics.Bitmap.Config.ARGB_8888)
                frame.copyPixelsFromBuffer(java.nio.ByteBuffer.wrap(bytes))
                val scale = (args["sampleScale"] as? Number)?.toFloat() ?: 1f
                controls.observeBackdrop(bytes, w, h, resources.displayMetrics.density * scale)
                localFrame = frame
                controls.frame++
            }
            onComplete()
            return
        }
        (args["glassAlpha"] as? Number)?.let { compose.alpha = it.toFloat() }
        (args["blurSigma"] as? Number)?.let {
            val px = it.toFloat() * resources.displayMetrics.density
            if (px != blurPx && android.os.Build.VERSION.SDK_INT >= 31) {
                blurPx = px
                compose.setRenderEffect(if (px < .1f) null else
                    android.graphics.RenderEffect.createBlurEffect(
                        px, px, android.graphics.Shader.TileMode.DECAL))
            }
        }
        if ("trackBackground" in args) {
            val color = (args["trackBackground"] as? Number)?.toInt()
            if (trackBackground != color) {
                trackBackground = color
                controls.frame++
            }
        }
        controls.apply {
            if ("surfaceWidth" in args) {
                surfaceWidth = (args["surfaceWidth"] as? Number)?.toFloat() ?: 0f
                surfaceHeight = (args["surfaceHeight"] as? Number)?.toFloat() ?: 0f
            }
            (args["radius"] as? Number)?.let { radius = it.toFloat() }
            (args["bar"] as? Boolean)?.let { bar = it }
            if ("materialBlur" in args) {
                materialBlur = (args["materialBlur"] as? Number)?.toFloat() ?: -1f
                refractionHeight = (args["refractionHeight"] as? Number)?.toFloat() ?: -1f
                refractionAmount = (args["refractionAmount"] as? Number)?.toFloat() ?: -1f
            }
            (args["value"] as? Number)?.let { value = it.toDouble() }
            if (kind == "slider" && "sliderPressed" in args) {
                hostGestures = true
                sliderPressed = args["sliderPressed"] == true
            }
            if ("togglePreview" in args && kind == "toggle") {
                hostGestures = true
                togglePreview = (args["togglePreview"] as? Number)?.toFloat()?.coerceIn(0f, 1f)
            }
            (args["showIcons"] as? Boolean)?.let { showIcons = it }
            (args["dark"] as? Boolean)?.let { dark = it }
            (args["enabled"] as? Boolean)?.let { enabled = it }
            (args["labels"] as? List<*>)?.let {
                if (labels != it) {
                    iconDecode?.cancel()
                    labels = it.filterIsInstance<String>()
                }
            }
            if (args.containsKey("tint")) tint = (args["tint"] as? Number)?.let { Color(it.toInt()) } ?: Color.Unspecified
            if (args.containsKey("surface")) surface = (args["surface"] as? Number)?.let { Color(it.toInt()) } ?: Color.Unspecified
        }
        val icons = args["icons"] as? List<*> ?: return onComplete()
        iconDecode?.cancel()
        iconDecode = lifecycleScope.launch {
            try {
                val decoded = withContext(Dispatchers.Default) {
                    icons.mapNotNull { item ->
                        ensureActive()
                        val bytes = item as? ByteArray ?: return@mapNotNull null
                        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                            ?.also { it.prepareToDraw() }?.asImageBitmap()
                    }
                }
                controls.icons = decoded
            } finally {
                // Flutter waits for this reply before requesting the first draw.
                onComplete()
                if (pendingDraw != null && isAttachedToWindow) postInvalidateOnAnimation()
            }
        }
    }

    fun awaitDraw(onDrawn: () -> Unit) {
        if (isInlineControl) {
            val pending = inlineDraw
            when {
                owner.currentState == Lifecycle.State.DESTROYED -> onDrawn()
                pending != null -> pending.replies.add(onDrawn)
                else -> {
                    val first = InlineDraw(mutableListOf(onDrawn))
                    inlineDraw = first
                    first.request()
                }
            }
            return
        }
        val previous = pendingDraw
        pendingDraw = onDrawn
        if (previous == null && isAttachedToWindow) viewTreeObserver.addOnDrawListener(this)
        previous?.invoke()
        if (iconDecode?.isActive != true) postInvalidateOnAnimation()
    }

    private var lastDraw = 0L

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
        if (compose.width == width && compose.height == height && compose.isShown) lastDraw++
        inlineDraw?.afterDraw()
    }

    private inner class InlineDraw(val replies: MutableList<() -> Unit>) :
        ViewTreeObserver.OnPreDrawListener {
        private var observer: ViewTreeObserver? = null
        private var commit: Runnable? = null
        private var drawn: Runnable? = null
        private var drawnCount = 0

        fun request() {
            reset()
            if (!isAttachedToWindow || width <= 0 || height <= 0) return
            if (Build.VERSION.SDK_INT >= 29 && isHardwareAccelerated) {
                observer = viewTreeObserver.also { it.addOnPreDrawListener(this) }
            }
            invalidate()
        }

        // ViewRootImpl captures commit callbacks before dispatchDraw. A traversal
        // that skipped this host must never acknowledge a later texture.
        override fun onPreDraw(): Boolean {
            val tree = observer ?: return true
            if (Build.VERSION.SDK_INT >= 29 && drawn == null && tree.isAlive && compose.isShown) {
                commit?.let { tree.unregisterFrameCommitCallback(it) }
                commit = signal().also { tree.registerFrameCommitCallback(it) }
            }
            return true
        }

        private fun signal(): Runnable = object : Runnable {
            override fun run() {
                if (drawn !== this || inlineDraw !== this@InlineDraw) return
                complete(drawnCount)
            }
        }

        fun afterDraw() {
            if (drawn != null || !isAttachedToWindow || !compose.isLaidOut || !compose.isShown ||
                width <= 0 || height <= 0 || compose.width != width || compose.height != height) return
            val ready = commit ?: signal()
            drawn = ready
            drawnCount = replies.size
            // The platform view posts to a separate surface. The outer window
            // may never commit, even after this host has drawn successfully.
            postOnAnimation(ready)
        }

        fun reset() {
            drawn?.let { removeCallbacks(it) }
            drawn = null
            val tree = observer
            if (tree != null && tree.isAlive) {
                tree.removeOnPreDrawListener(this)
                if (Build.VERSION.SDK_INT >= 29) {
                    commit?.let { tree.unregisterFrameCommitCallback(it) }
                }
            }
            observer = null
            commit = null
        }

        fun complete(count: Int = replies.size) {
            reset()
            // Requests received after dispatchDraw need a new frame of their own.
            inlineDraw = if (count == replies.size) null
                else InlineDraw(replies.subList(count, replies.size).toMutableList())
            inlineDraw?.request()
            for (index in 0 until count) replies[index]()
        }
    }

    override fun onDraw() {
        val callback = pendingDraw ?: return
        if (postedDraw === callback || iconDecode?.isActive == true) return
        postedDraw = callback
        // The observer cannot be modified during dispatchOnDraw.
        post { if (pendingDraw === callback) finishDraw() }
    }

    private fun finishDraw() {
        val callback = pendingDraw ?: return
        pendingDraw = null
        postedDraw = null
        if (isAttachedToWindow) viewTreeObserver.removeOnDrawListener(this)
        callback()
    }

    internal fun position(origin: IntArray, changed: Boolean) {
        getLocationInWindow(coordinates)
        val x = coordinates[0] - origin[0]
        val y = coordinates[1] - origin[1]
        if (changed || leftPx != x || topPx != y) {
            leftPx = x
            topPx = y
            controls.frame++
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        if (isInlineControl && owner.currentState == Lifecycle.State.DESTROYED) return
        owner.currentState = Lifecycle.State.RESUMED
        inlineDraw?.request()
        if (pendingDraw != null) viewTreeObserver.addOnDrawListener(this)
        if (!isolated) frames.attach(this)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        inlineDraw?.request()
        if (!isolated || w <= 0 || h <= 0) return
        // The texture producer can replace its buffer after Compose has drawn.
        postOnAnimation {
            if (isInlineControl && owner.currentState == Lifecycle.State.DESTROYED) return@postOnAnimation
            if (isAttachedToWindow && width == w && height == h) {
                controls.frame++
                invalidate()
                if (isInlineControl) {
                    val serial = lastDraw
                    postOnAnimation {
                        if (isAttachedToWindow && width == w && height == h &&
                            owner.currentState != Lifecycle.State.DESTROYED && lastDraw == serial) {
                            invalidate()
                        }
                    }
                } else {
                    postInvalidateOnAnimation()
                }
            }
        }
    }

    override fun onDetachedFromWindow() {
        inlineDraw?.reset()
        if (pendingDraw != null) viewTreeObserver.removeOnDrawListener(this)
        if (!isolated) frames.detach(this)
        if (owner.currentState != Lifecycle.State.DESTROYED) owner.currentState = Lifecycle.State.CREATED
        super.onDetachedFromWindow()
    }

    fun release() {
        inlineDraw?.complete()
        finishDraw()
        compose.disposeComposition()
        owner.currentState = Lifecycle.State.DESTROYED
    }
}
