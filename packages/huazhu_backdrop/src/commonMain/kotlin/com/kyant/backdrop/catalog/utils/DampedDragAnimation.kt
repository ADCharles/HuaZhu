package com.kyant.backdrop.catalog.utils

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FloatSpringSpec
import androidx.compose.animation.core.spring
import androidx.compose.foundation.MutatorMutex
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.roundToInt
import kotlin.math.sign
import kotlin.math.tanh
import kotlin.time.Clock

class DampedDragAnimation(
    private val animationScope: CoroutineScope,
    val initialValue: Float,
    val valueRange: ClosedRange<Float>,
    val visibilityThreshold: Float,
    val initialScale: Float,
    val pressedScale: Float,
    private val animateTabExpansion: Boolean = false,
    private val navigation: BottomTabMotion? = null,
    val onDragStarted: DampedDragAnimation.(position: Offset) -> Unit,
    val onDragStopped: DampedDragAnimation.() -> Unit,
    private val dragEnabled: (() -> Boolean)? = null,
    private val onDragCancelled: (() -> Unit)? = null,
    val onDrag: DampedDragAnimation.(size: IntSize, dragAmount: Offset) -> Unit,
) {

    private val valueAnimationSpec =
        spring(1f, 1000f, visibilityThreshold)
    private val velocityAnimationSpec =
        spring(0.5f, 300f, visibilityThreshold * 10f)
    private val pressProgressAnimationSpec =
        spring(1f, 1000f, 0.001f)
    private val scaleXAnimationSpec =
        spring(0.6f, 250f, 0.001f)
    private val scaleYAnimationSpec =
        spring(0.7f, 250f, 0.001f)

    private val valueAnimation =
        Animatable(initialValue, visibilityThreshold)
    private val velocityAnimation =
        Animatable(0f, 5f)
    private val pressProgressAnimation =
        Animatable(0f, 0.001f)
    private val tabExpansion by lazy(LazyThreadSafetyMode.NONE) { Animatable(0f, .001f) }
    val expansion: Float get() = tabExpansion.value
    private val scaleXAnimation =
        Animatable(initialScale, 0.001f)
    private val scaleYAnimation =
        Animatable(initialScale, 0.001f)

    private val mutatorMutex = MutatorMutex()
    private var pendingRelease: Job? = null

    private val velocityTracker = VelocityTracker()

    val value: Float get() = navigation?.position ?: valueAnimation.value
    val progress: Float get() = (value - valueRange.start) / (valueRange.endInclusive - valueRange.start)
    val targetValue: Float get() = navigation?.dragTarget ?: valueAnimation.targetValue
    val pressProgress: Float get() = navigation?.lift ?: pressProgressAnimation.value
    val scaleX: Float get() = scaleXAnimation.value
    val scaleY: Float get() = scaleYAnimation.value
    val velocity: Float get() = velocityAnimation.value

    val modifier: Modifier = Modifier.pointerInput(navigation ?: Unit) {
        var dragging = false
        fun finish(cancelled: Boolean) {
            if (!dragging) return
            dragging = false
            if (cancelled && onDragCancelled != null) onDragCancelled() else onDragStopped()
            if (navigation == null) release()
        }

        try {
            inspectDragGestures(
                onDragStart = { down ->
                    if (dragEnabled?.invoke() != false) {
                        dragging = true
                        onDragStarted(down.position)
                        if (navigation == null) press()
                    }
                },
                onDragEnd = { finish(dragEnabled?.invoke() == false) },
                onDragCancel = { finish(true) }
            ) { _, dragAmount ->
                if (dragging) {
                    if (dragEnabled?.invoke() == false) finish(true) else onDrag(size, dragAmount)
                }
            }
        } finally {
            // Removing the pointer modifier can cancel its coroutine without an up event.
            if (onDragCancelled != null) finish(true)
        }
    }

    fun press() {
        pendingRelease?.cancel()
        pendingRelease = null
        velocityTracker.resetTracking()
        animationScope.launch {
            launch { pressProgressAnimation.animateTo(1f, pressProgressAnimationSpec) }
            if (animateTabExpansion) launch { tabExpansion.animateTo(1f, pressProgressAnimationSpec) }
            launch { scaleXAnimation.animateTo(pressedScale, scaleXAnimationSpec) }
            launch { scaleYAnimation.animateTo(pressedScale, scaleYAnimationSpec) }
        }
    }

    fun release() {
        // A previous gesture may still be waiting for the thumb to reach its target.
        pendingRelease?.cancel()
        pendingRelease = animationScope.launch {
            awaitFrame()
            if (value != targetValue) {
                val threshold = (valueRange.endInclusive - valueRange.start) * 0.025f
                snapshotFlow { abs(valueAnimation.value - valueAnimation.targetValue) < threshold }
                    .first { it }
            }
            pendingRelease = null
            launch { pressProgressAnimation.animateTo(0f, pressProgressAnimationSpec) }
            if (animateTabExpansion) launch { tabExpansion.animateTo(0f, pressProgressAnimationSpec) }
            launch { scaleXAnimation.animateTo(initialScale, scaleXAnimationSpec) }
            launch { scaleYAnimation.animateTo(initialScale, scaleYAnimationSpec) }
        }
    }

    fun updateValue(value: Float) {
        val targetValue = value.coerceIn(valueRange)
        if (navigation != null) {
            navigation.dragTarget = targetValue
            return
        }
        animationScope.launch {
            valueAnimation.animateTo(targetValue, valueAnimationSpec) { updateVelocity() }
        }
    }

    fun settleTab(index: Float) {
        if (navigation != null) {
            navigation.selectTab(index)
            return
        }
        animationScope.launch { valueAnimation.animateTo(index, valueAnimationSpec) }
        animationScope.launch { velocityAnimation.animateTo(0f, velocityAnimationSpec) }
    }

    fun animateToValue(value: Float) {
        animationScope.launch {
            mutatorMutex.mutate {
                press()
                val targetValue = value.coerceIn(valueRange)
                launch { valueAnimation.animateTo(targetValue, valueAnimationSpec) }
                if (velocity != 0f) {
                    launch { velocityAnimation.animateTo(0f, velocityAnimationSpec) }
                }
                release()
            }
        }
    }

    private fun updateVelocity() {
        velocityTracker.addPosition(
            Clock.System.now().toEpochMilliseconds(),
            Offset(value, 0f)
        )
        val targetVelocity = velocityTracker.calculateVelocity().x / (valueRange.endInclusive - valueRange.start)
        animationScope.launch { velocityAnimation.animateTo(targetVelocity, velocityAnimationSpec) }
    }
}

// Liquidum 1.1.0 tab_bar/physics.dart and lens/lens_flex.dart (MIT).
// Compose's scalar spring spec lets a moving target retain both displacement
// and velocity without starting a coroutine for every pointer sample.
private class TabSpring(private val tolerance: Float) {
    var value = 0f
    var velocity = 0f

    fun snap(value: Float) {
        this.value = value
        velocity = 0f
    }

    fun step(spec: FloatSpringSpec, nanos: Long, target: Float): Boolean {
        if (abs(value - target) <= tolerance && abs(velocity) <= tolerance * 10f) {
            snap(target)
            return false
        }
        val start = value
        value = spec.getValueFromNanos(nanos, start, target, velocity)
        velocity = spec.getVelocityFromNanos(nanos, start, target, velocity)
        return true
    }
}

private fun responseSpring(response: Double, dampingRatio: Float): FloatSpringSpec {
    val omega = 2.0 * PI / response
    return FloatSpringSpec(dampingRatio, (omega * omega).toFloat())
}

class BottomTabMotion internal constructor(
    private val scope: CoroutineScope,
    initialValue: Float,
    private val count: Int,
    private val density: Float,
    private val ltr: Boolean
) {
    private val catchUp = responseSpring(.405, .85f)
    private val trail = responseSpring(.2618, .75f)
    private val liftSpring = FloatSpringSpec(dampingRatio = 1f, stiffness = 631.6547f)
    private val hangGrowth = FloatSpringSpec(dampingRatio = 1f, stiffness = 157.91367f)
    private val swell = FloatSpringSpec(dampingRatio = .625f, stiffness = 541.5421f)
    private val unswell = FloatSpringSpec(dampingRatio = .6f, stiffness = 304.61743f)
    private val follow = responseSpring(.314, 1f)
    private val ease = responseSpring(.314, 1.15f)
    private val pressRise = responseSpring(.181, .865f)
    private val pressFall = responseSpring(.499, 1f)
    private val spreading = responseSpring(.53, .96f)

    private val offset = TabSpring(.0002f)
    private val shadow = TabSpring(.0002f).apply { snap(initialValue) }
    private val platter = TabSpring(.00001f)
    private val stretchX = TabSpring(.000001f)
    private val stretchY = TabSpring(.000001f)
    private val optics = TabSpring(.0001f)
    private val growth = TabSpring(.0001f)
    private val press = TabSpring(.001f)
    private val spread = TabSpring(.001f)
    private val flex = TabSpring(.00001f)
    private val flexX = TabSpring(.00001f)
    private val flexY = TabSpring(.00001f)
    private val flexShift = TabSpring(.001f)
    private var filteredVelocity = 0f

    internal var dragTarget = initialValue
    private var selected = initialValue
    private var anchor = initialValue
    private var cell = 1f
    private var width = 0f
    private var height = 0f
    private var down = false
    private var hanging = false
    private var startTime = 0L
    private var pressedFrame = false
    private var start = Offset.Zero
    private var finger = Offset.Zero
    private var startTab = 0
    private var crossed = false
    private var running = false

    internal var position by mutableFloatStateOf(initialValue)
        private set
    internal var lift by mutableFloatStateOf(0f)
        private set
    internal var grow by mutableFloatStateOf(0f)
        private set
    internal var scaleX by mutableFloatStateOf(1f)
        private set
    internal var scaleY by mutableFloatStateOf(1f)
        private set
    internal var shiftX by mutableFloatStateOf(0f)
        private set
    internal var shiftY by mutableFloatStateOf(0f)
        private set
    internal var lensScaleX by mutableFloatStateOf(1f)
        private set
    internal var lensScaleY by mutableFloatStateOf(1f)
        private set
    internal var lensShift by mutableFloatStateOf(0f)
        private set
    internal var glow by mutableFloatStateOf(0f)
        private set
    internal var glowSpread by mutableFloatStateOf(0f)
        private set
    private var glowX by mutableFloatStateOf(0f)
    private var glowY by mutableFloatStateOf(0f)

    internal fun glowPoint(size: Size) = Offset(
        size.width / 2f + (glowX - shiftX) / scaleX,
        size.height / 2f + (glowY - shiftY) / scaleY
    )

    private fun tabAt(x: Float): Float {
        val physical = (x - width / 2f) / cell
        return ((count - 1) / 2f + if (ltr) physical else -physical).coerceIn(0f, count - 1f)
    }

    internal fun begin(point: Offset, time: Long) {
        start = point
        startTime = time
        down = true
        pressedFrame = false
        hanging = false
        crossed = false
        spread.snap(0f)
        glowSpread = 0f
        move(point)
        startTab = tabAt(point.x).roundToInt()
        offset.value = position - fingerAnchor()
    }

    private fun fingerAnchor() = tabAt(width / 2f + (glowX - shiftX) / scaleX)

    internal fun resize(size: IntSize) {
        width = size.width.toFloat()
        height = size.height.toFloat()
        cell = ((width - 8f * density) / count).coerceAtLeast(1f)
        if (down) move(finger)
    }

    internal fun move(point: Offset) {
        if (!down) return
        finger = point
        glowX = point.x - width / 2f
        glowY = point.y - height / 2f
        anchor = tabAt(point.x)
        runFrames()
    }

    internal fun end(time: Long, cancelled: Boolean) {
        if (!down) return
        down = false
        val held = time - startTime
        hanging = !cancelled && held in 0L until 220L
        if (cancelled) dragTarget = selected
        if (!cancelled && !pressedFrame) {
            // Down and up can be delivered together before the next frame.
            val elapsed = if (held > 0L) held.coerceAtMost(100L) else 8L
            val nanos = elapsed * 1_000_000L
            press.step(pressRise, nanos, 1f)
            platter.step(swell, nanos, .0355f)
            optics.step(liftSpring, nanos, 1f)
        }
        returnToSelection()
    }

    internal fun selectTab(index: Float) {
        selected = index
        dragTarget = index
        if (!down && anchor != index) returnToSelection()
    }

    private fun returnToSelection() {
        anchor = selected
        offset.value = position - anchor
        runFrames()
    }

    private fun runFrames() {
        if (running) return
        running = true
        scope.launch {
            try {
                var previous = 0L
                while (true) {
                    val now = withFrameNanos { it } / 1_000_000L
                    val elapsed = when {
                        previous != 0L -> now - previous
                        down && now - startTime in 1L..50L -> now - startTime
                        else -> 8L
                    }
                    previous = now
                    if (!advance(elapsed.coerceIn(1L, 100L))) break
                }
            } finally {
                running = false
            }
        }
    }

    private fun stretch(point: Float, from: Float, length: Float): Float {
        if (!down) return 0f
        val delta = point - from
        val outside = maxOf(0f, -point, point - length)
        return (delta * .0000277f + delta.sign * outside * .000082f) / density
    }

    private fun advance(millis: Long): Boolean {
        val nanos = millis * 1_000_000L
        if (down) pressedFrame = true
        val pressed = if (down) 1f else 0f
        var active = platter.step(if (down) swell else unswell, nanos, .0355f * pressed)
        val stretchSpec = if (down) follow else unswell
        active = stretchX.step(stretchSpec, nanos, stretch(finger.x, start.x, width)) || active
        active = stretchY.step(stretchSpec, nanos, stretch(finger.y, start.y, height)) || active
        val ratio = (1f + abs(stretchX.value)) / (1f + abs(stretchY.value))
        scaleX = (1f + platter.value) * ratio
        scaleY = (1f + platter.value) / ratio
        shiftX = 1.075f * width * stretchX.value
        shiftY = 1.075f * height * stretchY.value

        val lifted = if (down || hanging) 1f else 0f
        active = optics.step(liftSpring, nanos, lifted) || active
        active = growth.step(if (hanging) hangGrowth else liftSpring, nanos, lifted) || active
        lift = optics.value.coerceIn(0f, 1f)
        grow = growth.value.coerceAtLeast(-.25f)
        // The critical growth spring reaches 76.28% in Liquidum's 0.22 s tap window.
        if (hanging && grow >= .762826f) {
            hanging = false
            active = true
        }

        active = offset.step(catchUp, nanos, 0f) || active
        val center = if (down) fingerAnchor() else anchor
        position = (center + offset.value).coerceIn(0f, count - 1f)
        active = advanceFlex(millis) || active
        if (down && shadow.value.roundToInt() != startTab) crossed = true
        active = press.step(if (down) pressRise else pressFall, nanos, pressed) || active
        glow = press.value.coerceIn(0f, 1f)
        if (down || glow > 0f) {
            val spreadTo = if (!down) 3f else if (crossed) 1f else 0f
            active = spread.step(spreading, nanos, spreadTo) || active
            glowSpread = spread.value.coerceIn(0f, 3f)
        }
        return active
    }

    private fun advanceFlex(millis: Long): Boolean {
        val nanos = millis * 1_000_000L
        val m = flex.value.coerceIn(-.46f, .46f)
        val vertical = when {
            m < 0f -> .28f * tanh(-m / .28f)
            m <= .3f -> -m
            else -> -.3f - .1f * tanh((m - .3f) / .1f)
        }
        var active = flexX.step(ease, nanos, .6f * m)
        active = flexY.step(ease, nanos, vertical) || active
        active = flexShift.step(ease, nanos, -14.8f * m) || active
        lensScaleX = 1f + flexX.value
        lensScaleY = 1f + flexY.value
        lensShift = flexShift.value * density

        // Only the acceleration-driven flex needs substeps. The other springs
        // evaluate their whole frame analytically.
        val signedCell = if (ltr) cell else -cell
        val instantaneousScale = (1f + abs(stretchX.value)) / (1f + abs(stretchY.value))
        val scaleVelocity = platter.velocity * instantaneousScale + scaleX * (
            stretchX.value.sign * stretchX.velocity / (1f + abs(stretchX.value)) -
                stretchY.value.sign * stretchY.velocity / (1f + abs(stretchY.value))
            )
        val driftVelocity = 1.075f * width * stretchX.velocity
        val following = down && finger.x != start.x
        var remaining = millis
        while (remaining > 0L) {
            val dt = minOf(4L, remaining)
            remaining -= dt
            val step = dt * 1_000_000L
            active = shadow.step(if (following) trail else catchUp, step, anchor) || active
            active = flex.step(hangGrowth, step, 0f) || active
            val fromCenter = shadow.value - (count - 1) / 2f
            val speed = (driftVelocity + signedCell * (shadow.velocity * scaleX + fromCenter * scaleVelocity)) / density
            val change = (speed - filteredVelocity) * (1f - exp(-dt / 20f))
            filteredVelocity += change
            flex.velocity += .0173f * change
        }
        if (abs(filteredVelocity) <= .001f) filteredVelocity = 0f
        return active || filteredVelocity != 0f
    }
}
