package com.kyant.backdrop.catalog.components

import androidx.compose.ui.graphics.RenderEffect
import androidx.compose.ui.graphics.asComposeRenderEffect
import com.kyant.backdrop.RuntimeShader
import com.kyant.backdrop.asSkikoRuntimeShader

internal actual fun RuntimeShader.tabEffect(): RenderEffect =
    org.jetbrains.skia.ImageFilter.makeRuntimeShader(asSkikoRuntimeShader(), "content", null).asComposeRenderEffect()
