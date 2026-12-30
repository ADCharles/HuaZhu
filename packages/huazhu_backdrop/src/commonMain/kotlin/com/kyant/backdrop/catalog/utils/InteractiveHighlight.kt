package com.kyant.backdrop.catalog.utils

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastCoerceIn
import androidx.compose.ui.util.fastFirstOrNull
import com.kyant.backdrop.RuntimeShader
import com.kyant.backdrop.asComposeShader
import com.kyant.backdrop.isRuntimeShaderSupported
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

class InteractiveHighlight private constructor(
    val animationScope: CoroutineScope,
    val position: (size: Size, offset: Offset) -> Offset,
    trackPointer: Boolean,
    private val navigation: BottomTabMotion? = null
) {
    constructor(
        animationScope: CoroutineScope,
        position: (size: Size, offset: Offset) -> Offset = { _, offset -> offset }
    ) : this(animationScope, position, true)

    internal constructor(
        animationScope: CoroutineScope,
        anchor: (size: Size) -> Offset
    ) : this(animationScope, { size, _ -> anchor(size) }, false)

    internal constructor(
        animationScope: CoroutineScope,
        navigation: BottomTabMotion
    ) : this(animationScope, { size, _ -> navigation.glowPoint(size) }, false, navigation)

    private val pressProgressAnimationSpec =
        spring(0.5f, 300f, 0.001f)
    private val positionAnimationSpec =
        spring(0.5f, 300f, Offset.VisibilityThreshold)

    private val pressProgressAnimation =
        Animatable(0f, 0.001f)
    private val positionAnimation = if (trackPointer) {
        Animatable(Offset.Zero, Offset.VectorConverter, Offset.VisibilityThreshold)
    } else null

    private var startPosition = Offset.Zero
    val pressProgress: Float get() = navigation?.glow ?: pressProgressAnimation.value
    val offset: Offset get() = (positionAnimation?.value ?: Offset.Zero) - startPosition

    private val shader =
        if (isRuntimeShaderSupported()) {
            RuntimeShader(
                """
uniform float2 size;
layout(color) uniform half4 color;
uniform float radius;
uniform float2 position;

half4 main(float2 coord) {
    float dist = distance(coord, position);
    float intensity = smoothstep(radius, radius * 0.5, dist);
    return color * intensity;
}"""
            )
        } else {
            null
        }

    private val tabBrush = if (navigation != null && shader != null) {
        ShaderBrush(shader.asComposeShader())
    } else null

    val modifier: Modifier =
        Modifier.drawWithContent {
            val progress = pressProgress
            if (progress > 0f) {
                if (shader != null) {
                    drawRect(
                        Color.White.copy((if (navigation == null) .08f else .024f) * progress),
                        blendMode = BlendMode.Plus
                    )
                    val spread = navigation?.glowSpread ?: 0f
                    val radius = if (navigation == null) size.minDimension * 1.5f
                        else 93.dp.toPx() * (1f + spread)
                    val alpha = (if (navigation == null) .15f else .029f) * progress * (1f - spread.coerceAtMost(1f) * .5f)
                    shader.apply {
                        val position = position(size, positionAnimation?.value ?: Offset.Zero)
                        setFloatUniform("size", size.width, size.height)
                        setColorUniform("color", Color.White.copy(alpha))
                        setFloatUniform("radius", radius)
                        setFloatUniform(
                            "position",
                            position.x.fastCoerceIn(0f, size.width),
                            position.y.fastCoerceIn(0f, size.height)
                        )
                    }
                    drawRect(
                        tabBrush ?: ShaderBrush(shader.asComposeShader()),
                        blendMode = BlendMode.Plus
                    )
                } else {
                    drawRect(
                        Color.White.copy((if (navigation == null) .25f else .05f) * progress),
                        blendMode = BlendMode.Plus
                    )
                }
            }

            drawContent()
        }

    private fun release() {
        animationScope.launch {
            launch { pressProgressAnimation.animateTo(0f, pressProgressAnimationSpec) }
            if (positionAnimation != null) {
                launch { positionAnimation.animateTo(startPosition, positionAnimationSpec) }
            }
        }
    }

    val gestureModifier: Modifier =
        Modifier.pointerInput(animationScope) {
            inspectDragGestures(
                onDragStart = { down ->
                    if (positionAnimation != null) startPosition = down.position
                    animationScope.launch {
                        launch { pressProgressAnimation.animateTo(1f, pressProgressAnimationSpec) }
                        if (positionAnimation != null) launch { positionAnimation.snapTo(startPosition) }
                    }
                },
                onDragEnd = { release() },
                onDragCancel = { release() }
            ) { change, _ ->
                if (positionAnimation != null) animationScope.launch { positionAnimation.snapTo(change.position) }
            }
        }
}

// Observe the untransformed bar before its clickable children and moving
// thumb. The observer never consumes a change or chooses a destination.
internal fun Modifier.observeTabPress(motion: BottomTabMotion): Modifier =
    onSizeChanged(motion::resize).pointerInput(motion) {
        awaitEachGesture {
            val first = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            if (size.height <= 48.dp.roundToPx()) return@awaitEachGesture
            var pointer = first.id
            motion.begin(first.position, first.uptimeMillis)
            try {
                while (true) {
                    val changes = awaitPointerEvent(PointerEventPass.Initial).changes
                    val change = changes.fastFirstOrNull { it.id == pointer } ?: break
                    val active = if (change.pressed) change else changes.fastFirstOrNull { it.pressed }
                    if (active == null) {
                        motion.end(change.uptimeMillis, cancelled = change.isConsumed)
                        break
                    }
                    pointer = active.id
                    motion.move(active.position)
                }
            } finally {
                motion.end(first.uptimeMillis, cancelled = true)
            }
        }
    }
