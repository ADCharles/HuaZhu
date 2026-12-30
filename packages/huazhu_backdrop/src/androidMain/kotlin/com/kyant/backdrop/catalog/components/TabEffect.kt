package com.kyant.backdrop.catalog.components

import androidx.compose.ui.graphics.RenderEffect
import androidx.compose.ui.graphics.asComposeRenderEffect
import com.kyant.backdrop.RuntimeShader
import com.kyant.backdrop.asAndroidRuntimeShader

internal actual fun RuntimeShader.tabEffect(): RenderEffect =
    android.graphics.RenderEffect.createRuntimeShaderEffect(asAndroidRuntimeShader(), "content").asComposeRenderEffect()
