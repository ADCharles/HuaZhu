// Copyright 2025 Kyant. Apache-2.0. Adapted from AndroidLiquidGlass DialogContent
// for a destructive confirmation hosted in a sampled Android texture.
// Alert geometry and colors adapted from Liquidum 1.1.0 glass_alert.dart (MIT).
package com.kyant.backdrop.catalog.destinations

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.remember
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import androidx.compose.ui.text.style.TextOverflow
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.colorControls
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.highlight.Highlight
import com.kyant.shapes.Capsule
import com.kyant.shapes.RoundedRectangle

@Composable
internal fun DialogContent(
    backdrop: Backdrop,
    labels: List<String>,
    onAnswer: (Double) -> Unit,
) {
    if (labels.size != 4) return
    val isLightTheme = !isSystemInDarkTheme()
    val contentColor = if (isLightTheme) Color.Black else Color.White
    val containerColor =
        if (isLightTheme) Color(0xFFFAFAFA).copy(0.6f)
        else Color(0xFF161618).copy(0.76f)

    Column(
        Modifier
            .drawBackdrop(
                backdrop = backdrop,
                shape = { RoundedRectangle(34f.dp) },
                effects = {
                    colorControls(
                        brightness = if (isLightTheme) 0.2f else 0f,
                        saturation = if (isLightTheme) 1.5f else 1.12f
                    )
                    blur(if (isLightTheme) 16f.dp.toPx() else 10f.dp.toPx())
                    lens(18f.dp.toPx(), 28f.dp.toPx(), depthEffect = true)
                },
                highlight = {
                    Highlight.Default.copy(
                        blurRadius = .65f.dp,
                        alpha = if (isLightTheme) .72f else .44f
                    )
                },
                onDrawSurface = { drawRect(containerColor) }
            )
            .fillMaxWidth()
    ) {
        BasicText(
            labels[0],
            modifier = Modifier.padding(start = 30.dp, top = 22.dp, end = 30.dp),
            style = TextStyle(contentColor, 17.sp, FontWeight.SemiBold,
                lineHeight = 22.sp, letterSpacing = (-0.43).sp)
        )
        BasicText(
            labels[3],
            maxLines = 3, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(start = 30.dp, top = 7.4.dp, end = 30.dp),
            style = TextStyle(contentColor.copy(if (isLightTheme) .548f else .6f), 15.sp,
                lineHeight = 20.sp, letterSpacing = (-0.23).sp)
        )

        Row(
            Modifier
                .padding(16.dp, 20.dp, 16.dp, 16.dp)
                .fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            for (index in 1..2) {
                val source = remember { MutableInteractionSource() }
                val pressed = source.collectIsPressedAsState().value
                val fill = if (isLightTheme) .12f else .108f
                val ink = if (index == 1) contentColor else if (isLightTheme)
                    Color(0xFFFF383C) else Color(0xFFFF4245)
                Row(
                    Modifier
                        .weight(1f)
                        .height(48.dp)
                        .clip(Capsule())
                        .background(contentColor.copy(fill * if (pressed) .4f else 1f))
                        .clickable(interactionSource = source, indication = null) {
                            onAnswer((index - 1).toDouble())
                        },
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BasicText(labels[index], style = TextStyle(ink, 17.sp, FontWeight.Medium))
                }
            }
        }
    }
}
