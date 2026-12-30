// Modified by HuaZhu: compact controls, selection timing and theme parameters.
package com.kyant.backdrop.catalog.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.spring
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastCoerceIn
import androidx.compose.ui.util.fastRoundToInt
import androidx.compose.ui.util.lerp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.BackdropEffectScope
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberCombinedBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.catalog.utils.BottomTabMotion
import com.kyant.backdrop.catalog.utils.DampedDragAnimation
import com.kyant.backdrop.catalog.utils.InteractiveHighlight
import com.kyant.backdrop.catalog.utils.observeTabPress
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.vibrancy
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.InnerShadow
import com.kyant.backdrop.shadow.Shadow
import com.kyant.shapes.Capsule
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sign
import kotlin.math.tanh

@Composable
fun LiquidBottomTabs(
    selectedTabIndex: () -> Int,
    onTabSelected: (index: Int) -> Unit,
    backdrop: Backdrop,
    tabsCount: Int,
    modifier: Modifier = Modifier,
    dark: Boolean = isSystemInDarkTheme(),
    background: Color = Color.Unspecified,
    darkAccent: Color = Color.Unspecified,
    darkSelectionOpacity: Float = .1f,
    navigation: Boolean = false,
    content: @Composable RowScope.() -> Unit
) {
    val isLightTheme = !dark
    val darkNavigation = navigation && dark
    val accentColor =
        if (isLightTheme) Color(0xFF0088FF)
        else if (darkNavigation && darkAccent != Color.Unspecified && darkSelectionOpacity < 1f) {
            // The selection surface composites white over the captured glyphs.
            fun channel(v: Float) = ((v - darkSelectionOpacity) / (1f - darkSelectionOpacity)).coerceIn(0f, 1f)
            darkAccent.copy(red = channel(darkAccent.red), green = channel(darkAccent.green), blue = channel(darkAccent.blue))
        }
        else Color(0xFF0091FF)
    val containerColor =
        if (background != Color.Unspecified) background
        else if (isLightTheme) Color(0xFFFAFAFA).copy(0.4f)
        else Color(0xFF121212).copy(0.4f)

    val blurRadius = when {
        navigation -> 2.95f.dp
        isLightTheme -> 8.dp
        else -> 6.dp
    }
    val surfaceHighlight = if (darkNavigation) Highlight.Default.copy(alpha = .35f) else Highlight.Default

    val tabsBackdrop = rememberLayerBackdrop()

    val density = LocalDensity.current
    val isLtr = LocalLayoutDirection.current == LayoutDirection.Ltr
    val animationScope = rememberCoroutineScope()
    val bar = remember(animationScope, navigation, tabsCount, isLtr, density) {
        if (navigation) BottomTabMotion(
            animationScope, selectedTabIndex().toFloat(), tabsCount, density.density, isLtr
        ) else null
    }
    val grip = remember(bar) {
        if (bar != null && tabsCount == 4) {
            NavigationGrip(bar, animationScope, (tabsCount - 1).toFloat())
        } else null
    }
    val barHighlight = remember(bar) {
        bar?.let { InteractiveHighlight(animationScope, navigation = it) }
    }
    BoxWithConstraints(
        if (bar == null || barHighlight == null) modifier
        else modifier.observeTabPress(bar),
        contentAlignment = Alignment.CenterStart
    ) {
        val compact = constraints.maxHeight <= with(density) { 48.dp.roundToPx() }
        val motion = if (compact) null else bar
        val navigationGrip = if (compact) null else grip
        val lensHeight = if (compact) 36.dp else 56.dp
        val barHeightPx = minOf(constraints.maxHeight, with(density) { 64.dp.roundToPx() })
        // The host can resize throughout a press. Keep the gesture and shader alive.
        val panelWidth by rememberUpdatedState(constraints.maxWidth)
        val tabWidth by rememberUpdatedState(with(density) {
            (constraints.maxWidth.toFloat() - 8f.dp.toPx()) / tabsCount
        })

        val offsetAnimation = remember { Animatable(0f) }
        val panelOffset by remember(density, motion) {
            derivedStateOf {
                if (motion != null) return@derivedStateOf motion.shiftX
                val fraction = (offsetAnimation.value / panelWidth).fastCoerceIn(-1f, 1f)
                with(density) {
                    2f.dp.toPx() * fraction.sign * EaseOut.transform(abs(fraction))
                }
            }
        }

        var currentIndex by remember(tabsCount) {
            mutableIntStateOf(selectedTabIndex())
        }
        val dampedDragAnimation = remember(animationScope, compact, tabsCount, isLtr, motion) {
            DampedDragAnimation(
                animationScope = animationScope,
                initialValue = selectedTabIndex().toFloat(),
                valueRange = 0f..(tabsCount - 1).toFloat(),
                visibilityThreshold = 0.001f,
                initialScale = 1f,
                animateTabExpansion = motion == null,
                navigation = motion,
                pressedScale = if (compact) 1.15f else 1.33f,
                onDragStarted = { navigationGrip?.begin() },
                onDragStopped = {
                    navigationGrip?.release()
                    val targetIndex = targetValue.fastRoundToInt().fastCoerceIn(0, tabsCount - 1)
                    currentIndex = targetIndex
                    settleTab(targetIndex.toFloat())
                    if (motion == null) animationScope.launch {
                        offsetAnimation.animateTo(
                            0f,
                            spring(1f, 300f, 0.5f)
                        )
                    }
                },
                onDrag = { _, dragAmount ->
                    updateValue(
                        (targetValue + dragAmount.x / tabWidth * if (isLtr) 1f else -1f)
                            .fastCoerceIn(0f, (tabsCount - 1).toFloat())
                    )
                    navigationGrip?.move(targetValue)
                    if (motion == null) animationScope.launch {
                        offsetAnimation.snapTo(offsetAnimation.value + dragAmount.x)
                    }
                }
            )
        }
        LaunchedEffect(selectedTabIndex) {
            snapshotFlow { selectedTabIndex() }
                .collect { index ->
                    currentIndex = index
                }
        }
        val onSelected by rememberUpdatedState(onTabSelected)
        LaunchedEffect(dampedDragAnimation) {
            snapshotFlow { currentIndex }
                .drop(1)
                .collect { index ->
                    onSelected(index)
                    if (motion != null) motion.selectTab(index.toFloat())
                    else dampedDragAnimation.animateToValue(index.toFloat())
                }
        }

        val interactiveHighlight = remember(animationScope, dampedDragAnimation, density) {
            if (compact) null
            else if (motion != null) barHighlight
            else InteractiveHighlight(
                animationScope = animationScope,
                anchor = { size ->
                    Offset(
                        if (isLtr) (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset
                        else size.width - (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset,
                        size.height / 2f
                    )
                }
            )
        }

        // The Flutter backdrop is translucent, so the accent copy cannot
        // obscure the base glyphs on its own. Cut only the glyph layer.
        val lensMask = remember { Path() }
        val baseGlyphs = if (navigationGrip == null) Modifier else Modifier.drawWithContent {
            val sx = navigationGrip.scaleX
            val sy = navigationGrip.scaleY
            val index = navigationGrip.position
            val center = size.width / 2f + (index - (tabsCount - 1) / 2f) *
                tabWidth * (if (isLtr) 1f else -1f) + navigationGrip.lensShift / sx
            val height = lensHeight.roundToPx().toFloat().coerceAtMost(size.height)
            val ry = height * navigationGrip.lensScaleY(barHeightPx, height) / (2f * sy)
            val rx = tabWidth * navigationGrip.lensScaleX / (2f * sx)
            val cy = size.height / 2f
            lensMask.reset()
            lensMask.addRoundRect(RoundRect(center - rx, cy - ry, center + rx, cy + ry, CornerRadius(ry)))
            clipPath(lensMask, ClipOp.Difference) { this@drawWithContent.drawContent() }
        }

        Row(
            Modifier
                .graphicsLayer {
                    translationX = panelOffset
                    translationY = navigationGrip?.shiftY ?: motion?.shiftY ?: 0f
                }
                .drawBackdrop(
                    backdrop = backdrop,
                    shape = { Capsule() },
                    effects = {
                        vibrancy()
                        blur(blurRadius.toPx())
                        lens(24f.dp.toPx(), 24f.dp.toPx())
                    },
                    highlight = { surfaceHighlight },
                    layerBlock = {
                        if (motion != null) {
                            scaleX = navigationGrip?.scaleX ?: motion.scaleX
                            scaleY = navigationGrip?.scaleY ?: motion.scaleY
                        } else {
                            val expansion = dampedDragAnimation.expansion
                            scaleX = lerp(1f, if (compact) 1f else 1.038f, expansion)
                            scaleY = lerp(1f, if (compact) 1f else 1.023f, expansion)
                        }
                    },
                    onDrawSurface = { drawRect(containerColor) }
                )
                .then(interactiveHighlight?.modifier ?: Modifier)
                .then(baseGlyphs)
                .height(64f.dp)
                .fillMaxWidth()
                .padding(4f.dp),
            verticalAlignment = Alignment.CenterVertically,
            content = content
        )

        val accentFilter = remember(accentColor) { ColorFilter.tint(accentColor) }
        CompositionLocalProvider(
            LocalLiquidBottomTabScale provides {
                lerp(1f, 1.08f, navigationGrip?.iconLift ?: motion?.lift ?: dampedDragAnimation.expansion)
            }
        ) {
            Row(
                Modifier
                    .clearAndSetSemantics {}
                    .alpha(0f)
                    .layerBackdrop(tabsBackdrop)
                    .graphicsLayer {
                        translationX = panelOffset
                        if (motion != null) {
                            translationY = navigationGrip?.shiftY ?: motion.shiftY
                            if (navigationGrip == null) {
                                scaleX = motion.scaleX
                                scaleY = motion.scaleY
                            }
                        }
                    }
                    .drawBackdrop(
                        backdrop = backdrop,
                        shape = { Capsule() },
                        // LayerBackdrop inverts only transforms supplied through layerBlock.
                        layerBlock = if (navigationGrip != null) ({
                            scaleX = navigationGrip.scaleX
                            scaleY = navigationGrip.scaleY
                        }) else null,
                        effects = {
                            val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                            vibrancy()
                            blur(blurRadius.toPx())
                            lens(
                                24f.dp.toPx() * progress,
                                24f.dp.toPx() * progress
                            )
                        },
                        highlight = {
                            val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                            if (progress == 0f) null else Highlight.Default.copy(alpha = if (darkNavigation) .4f * progress else progress)
                        },
                        onDrawSurface = { drawRect(containerColor) }
                    )
                    // The lens composites this layer over the illuminated track.
                    .then(if (navigation) Modifier else interactiveHighlight?.modifier ?: Modifier)
                    .height(lensHeight)
                    .fillMaxWidth()
                    .padding(horizontal = 4f.dp)
                    .graphicsLayer(colorFilter = accentFilter),
                verticalAlignment = Alignment.CenterVertically,
                content = content
            )
        }

        Box(
            Modifier
                .padding(horizontal = 4f.dp)
                .graphicsLayer {
                    val index = navigationGrip?.position ?: dampedDragAnimation.value
                    translationX = panelOffset + if (isLtr) index * tabWidth
                        else size.width - (index + 1f) * tabWidth
                    if (motion != null) {
                        val distance = (index - (tabsCount - 1) / 2f) * tabWidth * if (isLtr) 1f else -1f
                        val platterScale = navigationGrip?.scaleX ?: motion.scaleX
                        val flex = navigationGrip?.lensShift ?: motion.lensShift
                        translationX += distance * (platterScale - 1f) + flex
                        translationY = navigationGrip?.shiftY ?: motion.shiftY
                    }
                }
                .then(if (motion == null) interactiveHighlight?.gestureModifier ?: Modifier else Modifier)
                .then(dampedDragAnimation.modifier)
                .drawBackdrop(
                    backdrop = rememberCombinedBackdrop(backdrop, tabsBackdrop),
                    shape = { Capsule() },
                    effects = {
                        val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                        if (compact) tabLens(progress)
                        else lens(
                            (if (navigation) 12f else 10f).dp.toPx() * progress,
                            (if (navigation) 15.5f else 14f).dp.toPx() * progress,
                            chromaticAberration = true
                        )
                    },
                    highlight = {
                        val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                        if (progress == 0f) null else Highlight.Default.copy(
                            blurRadius = if (navigation) .48f.dp else Highlight.Default.blurRadius,
                            alpha = if (darkNavigation) .64f * progress else progress
                        )
                    },
                    shadow = {
                        val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                        if (progress == 0f) null else Shadow(alpha = progress)
                    },
                    innerShadow = {
                        val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                        if (progress == 0f) null else InnerShadow(
                            radius = 8f.dp * progress,
                            alpha = progress
                        )
                    },
                    layerBlock = {
                        if (navigationGrip != null) {
                            scaleX = navigationGrip.lensScaleX
                            scaleY = navigationGrip.lensScaleY(barHeightPx, size.height)
                        } else if (motion != null) {
                            val growth = 16.dp.toPx() * motion.grow
                            scaleX = (1f + growth / size.width.coerceAtLeast(1f)) * motion.lensScaleX * motion.scaleX
                            scaleY = (1f + growth / size.height.coerceAtLeast(1f)) * motion.lensScaleY * motion.scaleY
                        } else {
                            scaleX = if (compact) 1f else 1f + (dampedDragAnimation.scaleX - 1f) * .8f
                            scaleY = dampedDragAnimation.scaleY
                            val velocity = dampedDragAnimation.velocity / 10f
                            if (!compact) scaleX /= 1f - (velocity * .20f).fastCoerceIn(-.04f, .04f)
                            scaleY *= 1f - (velocity * .12f).fastCoerceIn(-.035f, .035f)
                        }
                    },
                    onDrawSurface = {
                        val progress = navigationGrip?.lift ?: dampedDragAnimation.pressProgress
                        drawRect(
                            if (isLightTheme) Color.Black.copy(0.1f)
                            else Color.White.copy(darkSelectionOpacity),
                            alpha = 1f - progress
                        )
                        drawRect(Color.Black.copy(alpha = 0.03f * progress))
                    }
                )
                .height(lensHeight)
                .fillMaxWidth(1f / tabsCount)
        )
    }
}

// Absolute presses still animate the platter. A drag on the lens keeps its
// original grab point and follows the same relative target as selection.
private class NavigationGrip(
    private val motion: BottomTabMotion,
    private val scope: CoroutineScope,
    private val lastIndex: Float
) {
    private val tracking = spring(1f, 1000f, 0.001f)
    private val returnOmega = 2 * PI / .405
    private val settling = spring(.85f, (returnOmega * returnOmega).toFloat(), .0002f)
    private var held by mutableStateOf(false)
    private var travel by mutableStateOf(Animatable(0f, 0.001f))
    private var animation: Job? = null
    private var requested = 0f

    // The contact spring decays on up, while the optical lift can still
    // be rising after a short tap. A sustained press reaches both targets.
    val lift: Float get() = motion.lift * motion.glow
    // Match the visible row's glyphs while the lens straddles two cells.
    val iconLift: Float
        get() {
            val index = position
            val distance = abs(index - index.fastRoundToInt())
            val centered = ((1f / 3f - distance) * 4f).coerceIn(0f, 1f)
            return lift * centered * centered * (3f - 2f * centered)
        }

    private val growth: Float get() = motion.grow * motion.glow
    val scaleX: Float get() = lerp(1f, motion.scaleX, motion.lift)
    val scaleY: Float get() = lerp(1f, motion.scaleY, motion.lift)
    val shiftY: Float get() = motion.shiftY * motion.lift

    // The measured 286 x 161 lens grows to 349 x 218 on a 184-high
    // platter. These dimensions already include the platter's scale.
    private fun flex(delta: Float, limit: Float) = limit * tanh(delta / limit)
    private val widthFlex: Float get() = flex(motion.lensScaleX - 1f, .055f)
    val lensScaleX: Float get() = lerp(1f, 1.22f, growth) * (1f + widthFlex)
    fun lensScaleY(barHeight: Int, lensHeight: Float): Float {
        val lifted = (barHeight * (218f / 184f) / lensHeight.coerceAtLeast(1f)).coerceIn(1f, 1.35f)
        return lerp(1f, lifted, growth) * (1f + flex(motion.lensScaleY - 1f, .03f))
    }

    val lensShift: Float
        get() {
            val delta = motion.lensScaleX - 1f
            return if (abs(delta) < .0001f) motion.lensShift else motion.lensShift * (widthFlex / delta)
        }

    private val middle = lastIndex / 2f
    val position: Float
        get() {
            val index = if (held) middle + (travel.value - middle) / scaleX
                else motion.position + travel.value
            return index.coerceIn(0f, lastIndex)
        }

    fun begin() {
        animation?.cancel()
        requested = middle + (position - middle) * scaleX
        travel = Animatable(requested, 0.001f)
        held = true
    }

    fun move(index: Float) {
        if (requested == index) return
        requested = index
        val lens = travel
        animation = scope.launch { lens.animateTo(index, tracking) }
    }

    fun release() {
        animation?.cancel()
        // Only the difference must decay. Use the same response as the
        // platter's return so release starts at the last visible position.
        val correction = Animatable(position - motion.position, .0002f)
        travel = correction
        held = false
        if (correction.value != 0f) {
            animation = scope.launch { correction.animateTo(0f, settling) }
        }
    }
}
