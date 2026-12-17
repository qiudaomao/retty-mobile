package com.retty.mobile.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.retty.mobile.model.rgbColor
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

enum class WorkingIconEffect(val id: String) {
    COMET("comet"),
    BREATHE("breathe"),
    OFF("off");

    fun label(lang: AppLanguage): String = when (this) {
        COMET -> L10n.tr("settings.glow_comet", lang)
        BREATHE -> L10n.tr("settings.glow_breathe", lang)
        OFF -> L10n.tr("settings.glow_off", lang)
    }

    companion object {
        fun fromId(raw: String?): WorkingIconEffect =
            entries.firstOrNull { it.id == raw } ?: COMET
    }
}

/**
 * Exact macOS Retty notched pane geometry (`src/ui/workspace/effects.rs`).
 */
object PaneCutoutMetrics {
    val cornerRadius: Dp = 12.dp
    val cornerIconSize: Dp = 22.dp
    val cornerIconInset: Dp = 4.dp
    val headerHeight: Dp = 30.dp
    val notchSize: Dp = 31.dp
    val notchOuterR: Dp = 8.dp
    val notchInnerR: Dp = 11.dp
}

/**
 * Build the closed vector path for a pane card whose top-left corner curves smoothly around
 * the floating 22×22 process/agent icon (`build_notched_pane_path` in macOS Retty).
 */
fun buildNotchedPanePath(
    size: Size,
    density: Density,
    cornerRadiusDp: Dp = PaneCutoutMetrics.cornerRadius,
    insetPx: Float = 0f,
): Path {
    val path = Path()
    val k = 0.552_284_75f
    val w = size.width
    val h = size.height
    if (w <= 2f || h <= 2f) return path

    val cornerRadius = with(density) { cornerRadiusDp.toPx() }
    val nx = with(density) { PaneCutoutMetrics.notchSize.toPx() }
    val ny = with(density) { PaneCutoutMetrics.notchSize.toPx() }
    val rn = with(density) { PaneCutoutMetrics.notchOuterR.toPx() }
    val ri = with(density) { PaneCutoutMetrics.notchInnerR.toPx() }
    val minPad = with(density) { 4.dp.toPx() }

    val s = -insetPx
    val xl = -s
    val xr = w + s
    val yt = -s
    val yb = h + s
    val rOut = min(min(max(cornerRadius + s, 1f), (xr - xl) * 0.45f), (yb - yt) * 0.45f)

    val canNotch = w >= nx + rn + cornerRadius + minPad && h >= ny + rn + cornerRadius + minPad
    if (!canNotch) {
        path.addRoundRect(
            RoundRect(
                rect = Rect(xl, yt, xr, yb),
                cornerRadius = CornerRadius(rOut, rOut),
            )
        )
        return path
    }

    val xN = nx - s
    val yN = ny - s
    val rN = max(rn + s, 1f)
    val rIn = max(ri - s, 0.75f)

    // 1. Start on top edge immediately after the top-left notch entry arc
    path.moveTo(xN + rN, yt)

    // 2. Top edge -> top-right convex corner
    path.lineTo(xr - rOut, yt)
    path.cubicTo(
        xr - rOut + k * rOut, yt,
        xr, yt + rOut - k * rOut,
        xr, yt + rOut,
    )

    // 3. Right edge -> bottom-right convex corner
    path.lineTo(xr, yb - rOut)
    path.cubicTo(
        xr, yb - rOut + k * rOut,
        xr - rOut + k * rOut, yb,
        xr - rOut, yb,
    )

    // 4. Bottom edge -> bottom-left convex corner
    path.lineTo(xl + rOut, yb)
    path.cubicTo(
        xl + rOut - k * rOut, yb,
        xl, yb - rOut + k * rOut,
        xl, yb - rOut,
    )

    // 5. Left edge up -> notch left-exit convex corner
    path.lineTo(xl, yN + rN)
    path.cubicTo(
        xl, yN + rN - k * rN,
        xl + rN - k * rN, yN,
        xl + rN, yN,
    )

    // 6. Notch bottom shelf -> inner CONCAVE fillet hugging the floating icon
    path.lineTo(xN - rIn, yN)
    path.cubicTo(
        xN - rIn + k * rIn, yN,
        xN, yN - rIn + k * rIn,
        xN, yN - rIn,
    )

    // 7. Notch vertical wall up -> top-entry convex corner back onto top edge
    path.lineTo(xN, yt + rN)
    path.cubicTo(
        xN, yt + rN - k * rN,
        xN + rN - k * rN, yt,
        xN + rN, yt,
    )

    path.close()
    return path
}

@Composable
fun rememberNotchedPaneShape(cornerRadius: Dp = PaneCutoutMetrics.cornerRadius): Shape {
    val density = LocalDensity.current
    return remember(density, cornerRadius) {
        GenericShape { size, _ ->
            addPath(buildNotchedPanePath(size, density, cornerRadius))
        }
    }
}

/**
 * Animated macOS Retty active-agent icon halo (`Comet` 1.45s orbiting tail or `Breathe` 1.90s cosine ring).
 */
@Composable
fun WorkingIconGlow(
    effect: WorkingIconEffect,
    colorRgb: Int,
    isDark: Boolean,
    size: Dp,
    modifier: Modifier = Modifier,
) {
    if (effect == WorkingIconEffect.OFF) return

    val durationMs = if (effect == WorkingIconEffect.COMET) 1450 else 1900
    val transition = rememberInfiniteTransition(label = "workingGlow")
    val progress by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = durationMs, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "workingGlowProgress",
    )

    Canvas(modifier = modifier.size(size)) {
        when (effect) {
            WorkingIconEffect.COMET -> drawComet(progress, colorRgb, isDark)
            WorkingIconEffect.BREATHE -> drawBreathe(progress, colorRgb, isDark)
            WorkingIconEffect.OFF -> Unit
        }
    }
}

private fun DrawScope.drawComet(progress: Float, colorRgb: Int, isDark: Boolean) {
    val inset = 1.5.dp.toPx()
    val x0 = inset
    val y0 = inset
    val w = max(size.width - inset * 2f, 2f)
    val h = max(size.height - inset * 2f, 2f)
    val r = min(max(w * 0.30f, 5.5.dp.toPx()), 7.6.dp.toPx())
    val baseColor = rgbColor(colorRgb)

    // 1. Subtle orbital guide ring
    drawRoundRect(
        color = baseColor.copy(alpha = if (isDark) 0.15f else 0.12f),
        topLeft = Offset(x0, y0),
        size = Size(w, h),
        cornerRadius = CornerRadius(r, r),
        style = Stroke(width = 1.dp.toPx()),
    )

    // 2. Tapering luminous comet tail (14 segments)
    val tailLen = 0.44f
    val segs = 14
    val pts = Array(segs + 1) { i ->
        val u = i.toFloat() / segs.toFloat()
        val t = progress - (1f - u) * tailLen
        sampleRoundedRectPoint(x0, y0, w, h, r, t)
    }

    for (i in 0 until segs) {
        val u = (i + 0.5f) / segs.toFloat()
        val ease = u * u

        // Outer optical bloom halo
        val glowW = (1.4f + 3.0f * ease).dp.toPx()
        val glowA = ((if (isDark) 0.34f else 0.24f) * ease).coerceIn(0f, 1f)
        if (glowA > 0.004f) {
            drawLine(
                color = baseColor.copy(alpha = glowA),
                start = pts[i],
                end = pts[i + 1],
                strokeWidth = glowW,
                cap = StrokeCap.Round,
            )
        }

        // Core bright light tail (warms toward luminous white near head)
        val coreW = (0.75f + 1.45f * ease).dp.toPx()
        val coreA = (0.94f * ease).coerceIn(0f, 1f)
        if (coreA > 0.004f) {
            val u4 = u * u * u * u
            val hotColor = rgbColor(lerpRgb(colorRgb, 0xFFFFFF, u4 * if (isDark) 0.72f else 0.55f))
            drawLine(
                color = hotColor.copy(alpha = coreA),
                start = pts[i],
                end = pts[i + 1],
                strokeWidth = coreW,
                cap = StrokeCap.Round,
            )
        }
    }

    // 3. Hot bright comet head point + soft bloom circle
    val head = pts.last()
    drawCircle(
        color = baseColor.copy(alpha = if (isDark) 0.28f else 0.21f),
        radius = 3.2.dp.toPx(),
        center = head,
    )
    val headColor = rgbColor(lerpRgb(colorRgb, 0xFFFFFF, if (isDark) 0.85f else 0.72f))
    drawCircle(
        color = headColor.copy(alpha = 0.96f),
        radius = 1.45.dp.toPx(),
        center = head,
    )
}

private fun DrawScope.drawBreathe(progress: Float, colorRgb: Int, isDark: Boolean) {
    val inset = 1.5.dp.toPx()
    val x0 = inset
    val y0 = inset
    val w = max(size.width - inset * 2f, 2f)
    val h = max(size.height - inset * 2f, 2f)
    val r = min(max(w * 0.30f, 5.5.dp.toPx()), 7.6.dp.toPx())
    val baseColor = rgbColor(colorRgb)

    // Smooth cosine breath: 0 -> 1 -> 0
    val breath = (0.5 - 0.5 * cos(progress * PI * 2.0)).toFloat()

    // 1. Wide ambient aura
    val auraW = (3.2f + 2.4f * breath).dp.toPx()
    val auraA = (if (isDark) 0.10f + 0.24f * breath else 0.08f + 0.18f * breath).coerceIn(0f, 1f)
    drawRoundRect(
        color = baseColor.copy(alpha = auraA),
        topLeft = Offset(x0, y0),
        size = Size(w, h),
        cornerRadius = CornerRadius(r, r),
        style = Stroke(width = auraW),
    )

    // 2. Mid optical bloom ring
    val bloomW = (1.8f + 1.3f * breath).dp.toPx()
    val bloomA = (if (isDark) 0.18f + 0.36f * breath else 0.14f + 0.28f * breath).coerceIn(0f, 1f)
    drawRoundRect(
        color = baseColor.copy(alpha = bloomA),
        topLeft = Offset(x0, y0),
        size = Size(w, h),
        cornerRadius = CornerRadius(r, r),
        style = Stroke(width = bloomW),
    )

    // 3. Crisp luminous core rim
    val coreW = (1.0f + 0.65f * breath).dp.toPx()
    val coreA = (0.34f + 0.62f * breath).coerceIn(0f, 1f)
    val coreColor = rgbColor(lerpRgb(colorRgb, 0xFFFFFF, breath * breath * if (isDark) 0.55f else 0.42f))
    drawRoundRect(
        color = coreColor.copy(alpha = coreA),
        topLeft = Offset(x0, y0),
        size = Size(w, h),
        cornerRadius = CornerRadius(r, r),
        style = Stroke(width = coreW),
    )
}

private fun sampleRoundedRectPoint(
    x0: Float,
    y0: Float,
    w: Float,
    h: Float,
    rawR: Float,
    t: Float,
): Offset {
    val r = max(min(rawR, min(w * 0.5f, h * 0.5f)), 0f)
    val sx = max(w - 2f * r, 0f)
    val sy = max(h - 2f * r, 0f)
    val arc = (PI * 0.5).toFloat() * r
    val total = 2f * (sx + sy) + 4f * arc
    if (total <= 1e-4f) return Offset(x0, y0)

    var fracT = t % 1f
    if (fracT < 0f) fracT += 1f
    var d = fracT * total

    // 1. Top straight
    if (d <= sx) return Offset(x0 + r + d, y0)
    d -= sx
    // 2. Top-right arc (-π/2 -> 0)
    if (d <= arc) {
        val a = (-PI * 0.5 + (d / arc) * PI * 0.5)
        return Offset(x0 + w - r + (r * cos(a)).toFloat(), y0 + r + (r * sin(a)).toFloat())
    }
    d -= arc
    // 3. Right straight
    if (d <= sy) return Offset(x0 + w, y0 + r + d)
    d -= sy
    // 4. Bottom-right arc (0 -> π/2)
    if (d <= arc) {
        val a = (d / arc) * PI * 0.5
        return Offset(x0 + w - r + (r * cos(a)).toFloat(), y0 + h - r + (r * sin(a)).toFloat())
    }
    d -= arc
    // 5. Bottom straight
    if (d <= sx) return Offset(x0 + w - r - d, y0 + h)
    d -= sx
    // 6. Bottom-left arc (π/2 -> π)
    if (d <= arc) {
        val a = PI * 0.5 + (d / arc) * PI * 0.5
        return Offset(x0 + r + (r * cos(a)).toFloat(), y0 + h - r + (r * sin(a)).toFloat())
    }
    d -= arc
    // 7. Left straight
    if (d <= sy) return Offset(x0, y0 + h - r - d)
    d -= sy
    // 8. Top-left arc (π -> 3π/2)
    val frac = if (arc > 1e-4f) (d / arc).coerceIn(0f, 1f) else 0f
    val a = PI + frac * PI * 0.5
    return Offset(x0 + r + (r * cos(a)).toFloat(), y0 + r + (r * sin(a)).toFloat())
}

private fun lerpRgb(a: Int, b: Int, rawT: Float): Int {
    val t = rawT.coerceIn(0f, 1f)
    fun mix(ca: Int, cb: Int): Int = (ca + (cb - ca) * t).roundToInt().coerceIn(0, 255)
    val r = mix((a shr 16) and 0xFF, (b shr 16) and 0xFF)
    val g = mix((a shr 8) and 0xFF, (b shr 8) and 0xFF)
    val bl = mix(a and 0xFF, b and 0xFF)
    return (r shl 16) or (g shl 8) or bl
}
