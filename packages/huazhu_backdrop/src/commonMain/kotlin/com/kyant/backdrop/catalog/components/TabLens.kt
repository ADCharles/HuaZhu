package com.kyant.backdrop.catalog.components

import androidx.compose.ui.graphics.RenderEffect
import androidx.compose.ui.unit.dp
import com.kyant.backdrop.BackdropEffectScope
import com.kyant.backdrop.RuntimeShader
import com.kyant.backdrop.isRuntimeShaderSupported

internal expect fun RuntimeShader.tabEffect(): RenderEffect

internal fun BackdropEffectScope.tabLens(progress: Float) {
    if (!isRuntimeShaderSupported() || progress <= 0f || size.isEmpty()) return
    val radius = size.minDimension / 2f
    val press = progress.coerceAtMost(1f)
    renderEffect = obtainRuntimeShader("TabLens", tabShader).apply {
        setFloatUniform("size", size.width, size.height)
        setFloatUniform("offset", -padding, -padding)
        setFloatUniform("cornerRadii", radius, radius, radius, radius)
        setFloatUniform("refractionHeight", minOf(radius, 14.dp.toPx()) * press)
        setFloatUniform("refractionAmount", -16.dp.toPx() * press)
        setFloatUniform("depthEffect", 0f)
        setFloatUniform("chromaticAberration", 1f)
    }.tabEffect()
}
