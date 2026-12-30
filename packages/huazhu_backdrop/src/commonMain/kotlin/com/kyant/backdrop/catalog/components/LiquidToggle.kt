package com.kyant.backdrop.catalog.components

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastCoerceIn
import androidx.compose.ui.util.lerp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberBackdrop
import com.kyant.backdrop.backdrops.rememberCombinedBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.catalog.utils.DampedDragAnimation
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.InnerShadow
import com.kyant.backdrop.shadow.Shadow
import com.kyant.shapes.Capsule
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch

private val firstToggleMaterial = CompletableDeferred<Unit>()

@Composable
fun LiquidToggle(
    selected: () -> Boolean,
    onSelect: (Boolean) -> Unit,
    backdrop: Backdrop,
    modifier: Modifier = Modifier,
    active: Color = Color.Unspecified,
    inactive: Color = Color.Unspecified,
    dark: Boolean = isSystemInDarkTheme(),
    enabled: () -> Boolean = { true },
    preview: (() -> Float?)? = null,
    pressId: () -> Int = { 0 }
) {
    val isLightTheme = !dark
    val accentColor = if (active != Color.Unspecified) active else
        if (isLightTheme) Color(0xFF34C759)
        else Color(0xFF30D158)
    val trackColor = if (inactive != Color.Unspecified) inactive else
        if (isLightTheme) Color(0xFF787878).copy(0.2f)
        else Color(0xFF787880).copy(0.36f)

    val density = LocalDensity.current
    val isLtr = LocalLayoutDirection.current == LayoutDirection.Ltr
    val dragWidth = with(density) { 22f.dp.toPx() }
    val animationScope = rememberCoroutineScope()
    val currentEnabled by rememberUpdatedState(enabled)
    val currentSelected by rememberUpdatedState(selected)
    val currentOnSelect by rememberUpdatedState(onSelect)
    val currentPreview by rememberUpdatedState(preview)
    val currentPressId by rememberUpdatedState(pressId)
    var localStart by remember { mutableStateOf<Boolean?>(null) }
    val isEnabled = enabled()
    var didDrag by remember { mutableStateOf(false) }
    var fraction by remember { mutableFloatStateOf(if (selected()) 1f else 0f) }
    val dampedDragAnimation = remember(animationScope) {
        DampedDragAnimation(
            animationScope = animationScope,
            initialValue = fraction,
            valueRange = 0f..1f,
            visibilityThreshold = 0.001f,
            initialScale = 1f,
            pressedScale = 1.5f,
            onDragStarted = {
                localStart = currentSelected()
                didDrag = false
                fraction = if (currentSelected()) 1f else 0f
            },
            onDragStopped = {
                val start = localStart
                localStart = null
                val next = if (didDrag) fraction >= .5f else start == false
                didDrag = false
                if (currentEnabled() && start == currentSelected() && next != start) {
                    currentOnSelect(next)
                }
                fraction = if (currentSelected()) 1f else 0f
            },
            dragEnabled = { currentEnabled() },
            onDragCancelled = {
                localStart = null
                didDrag = false
                fraction = if (currentSelected()) 1f else 0f
            },
            onDrag = { _, dragAmount ->
                if (!didDrag) {
                    didDrag = dragAmount.x != 0f
                }
                val delta = dragAmount.x / dragWidth
                fraction =
                    if (isLtr) (fraction + delta).fastCoerceIn(0f, 1f)
                    else (fraction - delta).fastCoerceIn(0f, 1f)
            }
        )
    }
    LaunchedEffect(dampedDragAnimation) {
        var lastPress = 0
        var held = false
        var destination = dampedDragAnimation.initialValue
        snapshotFlow {
            val selected = currentSelected()
            val drag = when {
                !currentEnabled() -> null
                currentPreview != null -> currentPreview?.invoke()
                localStart == selected -> fraction
                else -> null
            }
            Triple(drag, selected, currentPressId())
        }.collect { (drag, selected, id) ->
            val hosted = currentPreview != null
            val pressed = hosted && currentEnabled() && id != lastPress
            lastPress = id
            val target = drag ?: if (selected) 1f else 0f
            if (pressed || (hosted && drag != null && !held)) dampedDragAnimation.press()
            if (destination != target) {
                destination = target
                if (drag == null && !held && !pressed && currentEnabled()) {
                    dampedDragAnimation.animateToValue(target)
                } else {
                    dampedDragAnimation.updateValue(target)
                }
            }
            if (hosted && drag == null && (held || pressed)) {
                if (currentEnabled() && dampedDragAnimation.pressProgress == 0f) {
                    // Let a sub-frame press start before reversing its scale.
                    animationScope.launch {
                        withFrameNanos { }
                        if (currentPressId() == id && currentPreview?.invoke() == null) {
                            dampedDragAnimation.release()
                        }
                    }
                } else {
                    dampedDragAnimation.release()
                }
            }
            held = drag != null
        }
    }

    // Flutter covers the first Android buffer. Prime the pressed material
    // there, without moving the thumb or sending a selection event.
    var priming by remember { mutableStateOf(preview != null && !firstToggleMaterial.isCompleted) }
    if (priming) {
        LaunchedEffect(Unit) {
            firstToggleMaterial.await()
            withFrameNanos { priming = false }
        }
    }
    fun optics() = if (priming && currentPressId() == 0) .5f else dampedDragAnimation.pressProgress

    val trackBackdrop = rememberLayerBackdrop()

    Box(
        modifier
            .semantics {
                role = Role.Switch
                if (!isEnabled) disabled()
            }
            .then(if (isEnabled && preview == null) dampedDragAnimation.modifier else Modifier),
        contentAlignment = Alignment.CenterStart
    ) {
        Box(
            Modifier
                .layerBackdrop(trackBackdrop)
                .clip(Capsule())
                .drawBehind {
                    val fraction = dampedDragAnimation.value
                    drawRect(lerp(trackColor, accentColor, fraction))
                }
                .size(63f.dp, 28f.dp)
        )

        Box(
            Modifier
                .graphicsLayer {
                    val fraction = dampedDragAnimation.value
                    val padding = 2f.dp.toPx()
                    translationX =
                        if (isLtr) lerp(padding, padding + dragWidth, fraction)
                        else lerp(-padding, -(padding + dragWidth), fraction)
                }
                .drawBackdrop(
                    backdrop = rememberCombinedBackdrop(
                        backdrop,
                        rememberBackdrop(trackBackdrop) { drawBackdrop ->
                            val progress = optics()
                            val scaleX = lerp(2f / 3f, 0.75f, progress)
                            val scaleY = lerp(0f, 0.75f, progress)
                            scale(scaleX, scaleY) {
                                drawBackdrop()
                            }
                        }
                    ),
                    shape = { Capsule() },
                    effects = {
                        val progress = optics()
                        blur(8f.dp.toPx() * (1f - progress))
                        lens(
                            5f.dp.toPx() * progress,
                            10f.dp.toPx() * progress,
                            chromaticAberration = true
                        )
                    },
                    highlight = {
                        val progress = optics()
                        if (progress == 0f) null else Highlight.Ambient.copy(
                            width = Highlight.Ambient.width / 1.5f,
                            blurRadius = Highlight.Ambient.blurRadius / 1.5f,
                            alpha = progress
                        )
                    },
                    shadow = {
                        Shadow(
                            radius = 4f.dp,
                            color = Color.Black.copy(alpha = 0.05f)
                        )
                    },
                    innerShadow = {
                        val progress = optics()
                        if (progress == 0f) null else InnerShadow(
                            radius = 4f.dp * progress,
                            alpha = progress
                        )
                    },
                    layerBlock = {
                        scaleX = dampedDragAnimation.scaleX
                        scaleY = dampedDragAnimation.scaleY
                        val velocity = dampedDragAnimation.velocity / 50f
                        scaleX /= 1f - (velocity * 0.75f).fastCoerceIn(-0.2f, 0.2f)
                        scaleY *= 1f - (velocity * 0.25f).fastCoerceIn(-0.2f, 0.2f)
                    },
                    onDrawSurface = {
                        val progress = dampedDragAnimation.pressProgress
                        drawRect(Color.White.copy(alpha = 1f - progress))
                        if (priming) firstToggleMaterial.complete(Unit)
                    }
                )
                .size(37f.dp, 24f.dp)
        )
    }
}
