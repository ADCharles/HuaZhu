@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class, androidx.compose.ui.ExperimentalComposeUiApi::class)

package com.huazhu.backdrop

import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.window.ComposeUIViewController
import kotlinx.cinterop.*
import org.jetbrains.skia.Image
import org.jetbrains.skia.ImageInfo
import org.jetbrains.skia.ColorType
import org.jetbrains.skia.ColorAlphaType
import platform.Foundation.NSData
import platform.UIKit.UIViewController
import platform.posix.memcpy

private fun NSData.copyBytes(): ByteArray {
    val bytes = ByteArray(length.toInt())
    bytes.usePinned { memcpy(it.addressOf(0), this.bytes, length) }
    return bytes
}

class IosGlass(kind: String, emit: (Double) -> Unit) {
    private val controls = Controls(kind, emit)
    private var source by mutableStateOf<ImageBitmap?>(null)

    fun controller(): UIViewController = ComposeUIViewController(configure = { opaque = false }) {
        controls.Content {
            source?.let {
                drawImage(it, dstSize = IntSize(size.width.toInt(), size.height.toInt()))
            }
        }
    }

    fun configure(value: Double, dark: Boolean, enabled: Boolean, labels: List<String>,
                  tint: Long, surface: Long, radius: Double, bar: Boolean, showIcons: Boolean,
                  materialBlur: Double, refractionHeight: Double, refractionAmount: Double) {
        controls.materialBlur = materialBlur.toFloat()
        controls.refractionHeight = refractionHeight.toFloat()
        controls.refractionAmount = refractionAmount.toFloat()
        controls.radius = radius.toFloat()
        controls.bar = bar
        controls.showIcons = showIcons
        controls.value = value
        controls.dark = dark
        controls.enabled = enabled
        controls.labels = labels
        controls.tint = if (tint < 0) Color.Unspecified else Color(tint.toInt())
        controls.surface = if (surface < 0) Color.Unspecified else Color(surface.toInt())
    }

    fun icons(images: List<NSData>) { controls.icons = images.map { Image.makeFromEncoded(it.copyBytes()).toComposeImageBitmap() } }
    fun background(image: NSData, width: Int, height: Int) {
        if (width <= 0 || height <= 0 || width.toLong() * height * 4 != image.length.toLong()) return
        val info = ImageInfo(width, height, ColorType.RGBA_8888, ColorAlphaType.PREMUL)
        val bytes = image.copyBytes()
        controls.observeBackdrop(bytes, width, height, platform.UIKit.UIScreen.mainScreen.scale.toFloat())
        source = Image.makeRaster(info, bytes, width * 4).toComposeImageBitmap()
    }
}
