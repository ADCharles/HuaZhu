// Modified by HuaZhu: menu press response.
package com.kyant.backdrop.catalog.components

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.fastCoerceAtMost
import androidx.compose.ui.util.lerp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.catalog.utils.InteractiveHighlight
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.effects.colorControls
import com.kyant.backdrop.shadow.Shadow
import com.kyant.shapes.Capsule
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.tanh

// Liquidum's small control opacity for a bright surface, in Skia mask units.
private val menuShadow = Shadow(
    radius = 22.dp,
    offset = DpOffset(0.dp, 8.dp),
    color = Color(0x12000000)
)
private val darkMenuShadow = Shadow(
    radius = 22.dp,
    offset = DpOffset(0.dp, 8.dp),
    color = Color(0x09000000)
)

@Composable
fun LiquidButton(
    onClick: () -> Unit,
    backdrop: Backdrop,
    modifier: Modifier = Modifier,
    isInteractive: Boolean = true,
    menu: Boolean = false,
    dark: Boolean = androidx.compose.foundation.isSystemInDarkTheme(),
    tint: Color = Color.Unspecified,
    surfaceColor: Color = Color.Unspecified,
    adaptive: Float = 0f,
    chroma: Float = 0f,
    content: @Composable RowScope.() -> Unit
) {
    LiquidButton(onClick, backdrop, modifier, isInteractive, menu, dark, tint,
        { surfaceColor }, { adaptive }, { chroma }, content)
}

@Composable
internal fun LiquidButton(
    onClick: () -> Unit,
    backdrop: Backdrop,
    modifier: Modifier,
    isInteractive: Boolean,
    menu: Boolean,
    dark: Boolean,
    tint: Color,
    surfaceColor: () -> Color,
    adaptive: () -> Float,
    chroma: () -> Float,
    content: @Composable RowScope.() -> Unit
) {
    val animationScope = rememberCoroutineScope()

    val interactiveHighlight by remember(animationScope) {
        lazy(LazyThreadSafetyMode.NONE) { InteractiveHighlight(animationScope) }
    }

    Row(
        modifier
            .drawBackdrop(
                backdrop = backdrop,
                shape = { Capsule() },
                shadow = {
                    when {
                        !menu -> Shadow.Default
                        dark -> darkMenuShadow
                        else -> menuShadow
                    }
                },
                highlight = {
                    com.kyant.backdrop.highlight.Highlight(alpha = if (dark) .25f else .5f)
                },
                effects = {
                    val adaptive = adaptive()
                    val chroma = chroma()
                    colorControls(
                        brightness = (if (dark) -.27f else .27f) * adaptive +
                            (if (dark) .012f else .10f) * chroma * (1f - adaptive),
                        contrast = 1f - .6f * adaptive, saturation = 1.5f - .22f * chroma
                    )
                    blur((2f + adaptive).dp.toPx())
                    lens((12f + 6f * adaptive).dp.toPx(), 24f.dp.toPx(), depthEffect = true)
                },
                layerBlock = if (isInteractive) {
                    {
                        val width = size.width
                        val height = size.height

                        val progress = interactiveHighlight.pressProgress
                        val scale = lerp(1f, if (menu) 1.18f else 1.105f, progress.coerceIn(0f, 1.03f))

                        val maxOffset = size.minDimension
                        val initialDerivative = 0.05f
                        val offset = interactiveHighlight.offset
                        translationX = maxOffset * tanh(initialDerivative * offset.x / maxOffset)
                        translationY = maxOffset * tanh(initialDerivative * offset.y / maxOffset)

                        val maxDragScale = 1f.dp.toPx() / size.height
                        val offsetAngle = atan2(offset.y, offset.x)
                        scaleX =
                            scale +
                                    maxDragScale * abs(cos(offsetAngle) * offset.x / size.maxDimension) *
                                    (width / height).fastCoerceAtMost(1f)
                        scaleY =
                            scale +
                                    maxDragScale * abs(sin(offsetAngle) * offset.y / size.maxDimension) *
                                    (height / width).fastCoerceAtMost(1f)
                    }
                } else {
                    null
                },
                onDrawSurface = {
                    if (tint.isSpecified) {
                        drawRect(tint, blendMode = BlendMode.Hue)
                        drawRect(tint.copy(alpha = 0.75f))
                    }
                    val surfaceColor = surfaceColor()
                    if (surfaceColor.isSpecified) {
                        drawRect(surfaceColor)
                    }
                }
            )
            .clickable(
                interactionSource = null,
                indication = if (isInteractive) null else LocalIndication.current,
                role = Role.Button,
                onClick = onClick
            )
            .then(
                if (isInteractive) {
                    Modifier
                        .then(interactiveHighlight.modifier)
                        .then(interactiveHighlight.gestureModifier)
                } else {
                    Modifier
                }
            )
            .height(48f.dp)
            .padding(horizontal = 16f.dp),
        horizontalArrangement = Arrangement.spacedBy(8f.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
        content = content
    )
}
