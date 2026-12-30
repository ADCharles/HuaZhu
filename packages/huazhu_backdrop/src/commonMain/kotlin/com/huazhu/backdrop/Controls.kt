package com.huazhu.backdrop

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.catalog.destinations.DialogContent
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.*
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.*
import com.kyant.shapes.RoundedRectangle
import com.kyant.backdrop.catalog.components.*

internal class Controls(val kind: String, val emit: (Double) -> Unit) {
    var value by mutableDoubleStateOf(0.0)
    var dark by mutableStateOf(false)
    var labels by mutableStateOf(listOf<String>())
    var icons by mutableStateOf(listOf<ImageBitmap>())
    var showIcons by mutableStateOf(false)
    var tint by mutableStateOf(Color.Unspecified)
    var surface by mutableStateOf(Color.Unspecified)
    var enabled by mutableStateOf(true)
    var hostGestures by mutableStateOf(false)
    var sliderPressed by mutableStateOf(false)
    private var togglePress by mutableIntStateOf(0)
    private var previewPosition by mutableStateOf<Float?>(null)
    var togglePreview: Float?
        get() = previewPosition
        set(next) {
            // Both edges of a short tap may arrive before snapshotFlow runs.
            if (next != null && previewPosition == null) togglePress++
            previewPosition = next
        }
    var surfaceWidth by mutableFloatStateOf(0f)
    var surfaceHeight by mutableFloatStateOf(0f)
    var radius by mutableFloatStateOf(22f)
    var bar by mutableStateOf(false)
    var materialBlur by mutableFloatStateOf(-1f)
    var refractionHeight by mutableFloatStateOf(-1f)
    var refractionAmount by mutableFloatStateOf(-1f)
    var frame by mutableIntStateOf(0)
    private var detail by mutableFloatStateOf(0f)
    private var chroma by mutableFloatStateOf(0f)

    // Sample the visible face, excluding the 28 dp shadow margin. RGBA is premultiplied.
    fun observeBackdrop(bytes: ByteArray, width: Int, height: Int, density: Float) {
        if (kind != "button" && kind != "menu" && kind != "surface") return
        val pad = (28f * density).toInt()
        val hostWidth = width - 2 * pad
        // Fixed-size toolbar textures are anchored at the trailing edge.
        val w = if (surfaceWidth > 0f) minOf(hostWidth, (surfaceWidth * density).toInt()) else hostWidth
        val h = height - 2 * pad
        if (w <= 0 || h <= 0) return
        var sum = 0f
        var spread = 0f
        var square = 0f
        var weight = 0f
        for (y in 0 until 10) {
            val row = pad + (2*y+1)*h/20
            val start = row * width + pad + hostWidth - w
            for (x in 0 until 10) {
                val i = (start + (2*x+1)*w/20)*4
                val a = (bytes[i+3].toInt() and 255).toFloat()
                if (a < 32) continue
                val r = bytes[i].toInt() and 255
                val g = bytes[i+1].toInt() and 255
                val b = bytes[i+2].toInt() and 255
                val l = (.2126f*r + .7152f*g + .0722f*b) / a
                sum += l*a
                weight += a
                spread += (maxOf(r,g,b) - minOf(r,g,b)).toFloat()
                square += l*l*a
            }
        }
        if (weight == 0f) return
        val color = ((spread / weight - .025f) * 5f).coerceIn(0f,1f)
        if (color == 0f || kotlin.math.abs(chroma-color) > .05f) chroma = color
        val target = run {
            val mean = sum / weight
            val deviation = kotlin.math.sqrt((square / weight - mean*mean).coerceAtLeast(0f))
            val opposite = if (dark) mean else 1f-mean
            ((deviation-.02f)*5f + (opposite-.16f-.25f*color).coerceAtLeast(0f)*1.6f).coerceIn(0f,1f)
        }
        if (target == 0f || kotlin.math.abs(detail-target) > .05f) detail = target
    }

    @Composable
    fun Content(paint: DrawScope.() -> Unit) {
        // layerBackdrop draws its content once on screen and once into the sampling layer.
        val backdrop = rememberLayerBackdrop(onDraw = {
            frame
            paint()
        })
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Box(Modifier.matchParentSize().alpha(0f).layerBackdrop(backdrop))
            val padding = if (kind == "toggle" || kind == "slider") 12.dp else 28.dp
            val bounds = if (surfaceWidth > 0 && surfaceHeight > 0)
                Modifier.align(Alignment.TopEnd).padding(padding).size(surfaceWidth.dp, surfaceHeight.dp)
            else Modifier.fillMaxSize().padding(padding)
            Box(bounds, contentAlignment = Alignment.Center) {
                when (kind) {
                    "dialog" -> DialogContent(backdrop, labels, emit)
                    "surface", "button", "menu" -> Material(backdrop)
                    "tabs" -> if (labels.size > 1) key(labels.size) {
                        val foreground = if (dark) Color.White else Color.Black
                        val iconTint = remember(foreground) { ColorFilter.tint(foreground) }
                        val labelStyle = remember(foreground, showIcons) {
                            TextStyle(foreground, if (showIcons) 11.sp else 16.sp)
                        }
                        LiquidBottomTabs({ value.toInt() }, {
                            if (it != value.toInt()) {
                                value = it.toDouble()
                                emit(value)
                            }
                        }, backdrop, labels.size,
                            dark = dark,
                            navigation = showIcons,
                            background = surface,
                            darkAccent = tint
                        ) {
                            labels.forEachIndexed { index, label ->
                                LiquidBottomTab({
                                    value = index.toDouble()
                                    emit(index.toDouble())
                                }) {
                                    if (showIcons && icons.size <= index) Spacer(Modifier.size(25.dp))
                                    icons.getOrNull(index)?.let {
                                        Image(it, null, Modifier.size(25.dp), colorFilter = iconTint)
                                    }
                                    BasicText(label, style = labelStyle, maxLines = 1)
                                }
                            }
                        }
                    }
                    "toggle" -> LiquidToggle({ value > 0.5 }, {
                        if (enabled && it != (value > 0.5)) emit(if (it) 1.0 else 0.0)
                    }, backdrop, active = tint, inactive = surface, dark = dark, enabled = { enabled },
                        preview = if (hostGestures) ({ togglePreview }) else null,
                        pressId = { togglePress })
                    "slider" -> LiquidSlider({ value.toFloat() }, {
                        if (enabled) emit(it.toDouble())
                    }, 0f..1f, 0.001f, backdrop, dark = dark,
                        pressed = if (hostGestures) ({ sliderPressed }) else null)
                }
            }
        }
    }

    @Composable
    private fun Material(backdrop: Backdrop) {
        val adaptive by animateFloatAsState(detail, tween(130), label = "background luminance")
        val color by animateFloatAsState(chroma, tween(150), label = "background chroma")
        val face = {
            // Even a tint-only texture must redraw when the optical effect changes.
            val opacity = 1f - color * (if (dark) .68f else .38f) * (1f - adaptive)
            val base = surface
            if (base.isSpecified) base.copy(alpha = base.alpha * opacity) else base
        }
        if (kind != "surface" || (!bar && refractionHeight < 0f)) {
            val button = kind != "surface"
            LiquidButton({ if (button && enabled) emit(1.0) }, backdrop,
                if (button) Modifier.fillMaxWidth() else Modifier.fillMaxSize(),
                isInteractive = button && enabled, menu = kind == "menu",
                tint = if (button) tint else Color.Unspecified, surfaceColor = face, dark = dark,
                adaptive = { adaptive }, chroma = { color }) {}
            return
        }
        Box(Modifier.fillMaxSize().drawBackdrop(
            backdrop = backdrop,
            shape = { RoundedRectangle(radius.dp) },
            effects = {
                colorControls(
                    brightness = (if (dark) -.20f else .20f) * adaptive,
                    contrast = 1f - .44f * adaptive, saturation = 1.5f
                )
                val blurDp = if (materialBlur >= 0f) materialBlur else if (bar) 4f else 2f
                if (blurDp > 0f) blur(blurDp.dp.toPx())
                if (refractionHeight >= 0f && refractionAmount >= 0f) {
                    lens(refractionHeight.dp.toPx(), refractionAmount.dp.toPx())
                } else if (bar) {
                    val depth = (size.height * .22f).coerceIn(17.dp.toPx(), 23.dp.toPx())
                    lens(depth, 28.dp.toPx() + (depth - 17.dp.toPx()) * .5f)
                } else lens(12.dp.toPx(), 24.dp.toPx())
            },
            highlight = { if (!bar) com.kyant.backdrop.highlight.Highlight.Plain else com.kyant.backdrop.highlight.Highlight(
                width = .7f.dp, blurRadius = .58f.dp,
                alpha = if (dark) .57f else .92f
            ) },
            shadow = { if (bar) com.kyant.backdrop.shadow.Shadow(radius = 14.dp, alpha = .72f) else com.kyant.backdrop.shadow.Shadow.Default },
            onDrawSurface = {
                val surfaceColor = face()
                if (surfaceColor.isSpecified) drawRect(surfaceColor)
            }
        ))
    }
}
