package com.retty.mobile.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Exact 16x16 Lucide-style stroke icons matching macOS Retty (`src/ui/icons.rs`).
 * Same optical weight (1.35-1.6 stroke on 16x16 viewport), rounded caps & joins.
 */
object RettyIcons {

    @Composable
    private fun StrokeIcon(
        size: Dp,
        tint: Color,
        strokeWidth16: Float = 1.4f,
        modifier: Modifier = Modifier,
        draw: DrawScope.(scale: Float, stroke: Stroke, color: Color) -> Unit,
    ) {
        Canvas(modifier = modifier.size(size)) {
            val s = this.size.minDimension / 16f
            val stroke = Stroke(
                width = strokeWidth16 * s,
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            )
            draw(s, stroke, tint)
        }
    }

    @Composable
    fun Sidebar(tint: Color, size: Dp = 16.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(2f * s, 2.5f * s),
                size = Size(12f * s, 11f * s),
                cornerRadius = CornerRadius(2f * s, 2f * s),
                style = stroke,
            )
            drawLine(c, Offset(6f * s, 2.5f * s), Offset(6f * s, 13.5f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun PhoneMode(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(4.2f * s, 1.8f * s),
                size = Size(7.6f * s, 12.4f * s),
                cornerRadius = CornerRadius(1.6f * s, 1.6f * s),
                style = stroke,
            )
            drawLine(c, Offset(6.8f * s, 11.9f * s), Offset(9.2f * s, 11.9f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun TabletMode(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(2f * s, 2.5f * s),
                size = Size(12f * s, 11f * s),
                cornerRadius = CornerRadius(2f * s, 2f * s),
                style = stroke,
            )
            drawLine(c, Offset(5.6f * s, 2.5f * s), Offset(5.6f * s, 13.5f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(5.6f * s, 8f * s), Offset(14f * s, 8f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun Eye(tint: Color, size: Dp = 16.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(1.5f * s, 8f * s)
                cubicTo(3.9f * s, 3.8f * s, 6f * s, 3.8f * s, 8f * s, 3.8f * s)
                cubicTo(10f * s, 3.8f * s, 12.1f * s, 3.8f * s, 14.5f * s, 8f * s)
                cubicTo(12.1f * s, 12.2f * s, 10f * s, 12.2f * s, 8f * s, 12.2f * s)
                cubicTo(6f * s, 12.2f * s, 3.9f * s, 12.2f * s, 1.5f * s, 8f * s)
                close()
            }
            drawPath(p, c, style = stroke)
            drawCircle(c, radius = 1.9f * s, center = Offset(8f * s, 8f * s), style = stroke)
        }
    }

    @Composable
    fun GitBranch(tint: Color, size: Dp = 13.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawLine(c, Offset(4.5f * s, 3f * s), Offset(4.5f * s, 10.7f * s), stroke.width, StrokeCap.Round)
            drawCircle(c, radius = 1.8f * s, center = Offset(11.5f * s, 4.5f * s), style = stroke)
            drawCircle(c, radius = 1.8f * s, center = Offset(4.5f * s, 12.5f * s), style = stroke)
            val p = Path().apply {
                moveTo(11.5f * s, 6.3f * s)
                cubicTo(11.5f * s, 9.6f * s, 8.2f * s, 10.7f * s, 4.5f * s, 10.7f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun Plus(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.6f, modifier) { s, stroke, c ->
            drawLine(c, Offset(8f * s, 3.2f * s), Offset(8f * s, 12.8f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(3.2f * s, 8f * s), Offset(12.8f * s, 8f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun Close(tint: Color, size: Dp = 13.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.6f, modifier) { s, stroke, c ->
            drawLine(c, Offset(4.2f * s, 4.2f * s), Offset(11.8f * s, 11.8f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(11.8f * s, 4.2f * s), Offset(4.2f * s, 11.8f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun SplitRight(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(2f * s, 2.5f * s),
                size = Size(12f * s, 11f * s),
                cornerRadius = CornerRadius(2f * s, 2f * s),
                style = stroke,
            )
            drawLine(c, Offset(8f * s, 2.5f * s), Offset(8f * s, 13.5f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun SplitDown(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(2f * s, 2.5f * s),
                size = Size(12f * s, 11f * s),
                cornerRadius = CornerRadius(2f * s, 2f * s),
                style = stroke,
            )
            drawLine(c, Offset(2f * s, 8f * s), Offset(14f * s, 8f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun Zoom(zoomed: Boolean, tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.45f, modifier) { s, stroke, c ->
            if (!zoomed) {
                val p1 = Path().apply {
                    moveTo(10f * s, 2.5f * s)
                    lineTo(13.5f * s, 2.5f * s)
                    lineTo(13.5f * s, 6f * s)
                }
                val p2 = Path().apply {
                    moveTo(6f * s, 13.5f * s)
                    lineTo(2.5f * s, 13.5f * s)
                    lineTo(2.5f * s, 10f * s)
                }
                drawPath(p1, c, style = stroke)
                drawPath(p2, c, style = stroke)
                drawLine(c, Offset(13.5f * s, 2.5f * s), Offset(9.3f * s, 6.7f * s), stroke.width, StrokeCap.Round)
                drawLine(c, Offset(2.5f * s, 13.5f * s), Offset(6.7f * s, 9.3f * s), stroke.width, StrokeCap.Round)
            } else {
                val p1 = Path().apply {
                    moveTo(9.5f * s, 3f * s)
                    lineTo(9.5f * s, 6.5f * s)
                    lineTo(13f * s, 6.5f * s)
                }
                val p2 = Path().apply {
                    moveTo(6.5f * s, 13f * s)
                    lineTo(6.5f * s, 9.5f * s)
                    lineTo(3f * s, 9.5f * s)
                }
                drawPath(p1, c, style = stroke)
                drawPath(p2, c, style = stroke)
                drawLine(c, Offset(13.5f * s, 2.5f * s), Offset(9.5f * s, 6.5f * s), stroke.width, StrokeCap.Round)
                drawLine(c, Offset(2.5f * s, 13.5f * s), Offset(6.5f * s, 9.5f * s), stroke.width, StrokeCap.Round)
            }
        }
    }

    @Composable
    fun FloatToggle(isFloating: Boolean, tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            if (!isFloating) {
                // SVG_FLOAT: outer frame open at top-right + floating mini window
                val outer = Path().apply {
                    moveTo(5.8f * s, 3f * s)
                    lineTo(3.5f * s, 3f * s)
                    arcTo(Rect(2f * s, 3f * s, 5f * s, 6f * s), 270f, -90f, false)
                    lineTo(2f * s, 11.5f * s)
                    arcTo(Rect(2f * s, 10f * s, 5f * s, 13f * s), 180f, -90f, false)
                    lineTo(10.5f * s, 13f * s)
                    arcTo(Rect(9f * s, 10f * s, 12f * s, 13f * s), 90f, -90f, false)
                    lineTo(12f * s, 9.8f * s)
                }
                drawPath(outer, c, style = stroke)
                drawRoundRect(
                    color = c,
                    topLeft = Offset(6.5f * s, 2.2f * s),
                    size = Size(7.3f * s, 5.6f * s),
                    cornerRadius = CornerRadius(1.2f * s, 1.2f * s),
                    style = stroke,
                )
            } else {
                // SVG_DOCK
                drawRoundRect(
                    color = c,
                    topLeft = Offset(2f * s, 2.5f * s),
                    size = Size(12f * s, 11f * s),
                    cornerRadius = CornerRadius(2f * s, 2f * s),
                    style = stroke,
                )
                val arrow = Path().apply {
                    moveTo(10.2f * s, 6f * s)
                    lineTo(7.5f * s, 8.7f * s)
                    lineTo(7.5f * s, 6.2f * s)
                }
                drawPath(arrow, c, style = stroke)
                drawLine(c, Offset(10.5f * s, 5.7f * s), Offset(7.5f * s, 8.7f * s), stroke.width, StrokeCap.Round)
                drawRoundRect(
                    color = c,
                    topLeft = Offset(3.5f * s, 9.6f * s),
                    size = Size(9f * s, 2.2f * s),
                    cornerRadius = CornerRadius(0.6f * s, 0.6f * s),
                    style = stroke,
                )
            }
        }
    }

    @Composable
    fun NewFloat(tint: Color, size: Dp = 15.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            val outer = Path().apply {
                moveTo(5.8f * s, 3f * s)
                lineTo(3.5f * s, 3f * s)
                arcTo(Rect(2f * s, 3f * s, 5f * s, 6f * s), 270f, -90f, false)
                lineTo(2f * s, 11.5f * s)
                arcTo(Rect(2f * s, 10f * s, 5f * s, 13f * s), 180f, -90f, false)
                lineTo(10.5f * s, 13f * s)
                arcTo(Rect(9f * s, 10f * s, 12f * s, 13f * s), 90f, -90f, false)
                lineTo(12f * s, 9.5f * s)
            }
            drawPath(outer, c, style = stroke)
            drawRoundRect(
                color = c,
                topLeft = Offset(6.8f * s, 2f * s),
                size = Size(7.2f * s, 5.8f * s),
                cornerRadius = CornerRadius(1.2f * s, 1.2f * s),
                style = stroke,
            )
            drawLine(c, Offset(10.4f * s, 3.6f * s), Offset(10.4f * s, 6.2f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(9.1f * s, 4.9f * s), Offset(11.7f * s, 4.9f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun Settings(tint: Color, size: Dp = 16.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawCircle(c, radius = 2.2f * s, center = Offset(8f * s, 8f * s), style = stroke)
            // Exact 6-tooth gear contour matching macOS Retty SVG_SETTINGS
            val p = Path().apply {
                moveTo(13.0f * s, 8.0f * s)
                lineTo(12.92f * s, 7.12f * s)
                lineTo(14.25f * s, 6.09f * s)
                lineTo(13.05f * s, 4.01f * s)
                lineTo(11.48f * s, 4.54f * s)
                lineTo(9.96f * s, 3.66f * s)
                lineTo(9.6f * s, 2.0f * s)
                lineTo(6.4f * s, 2.0f * s)
                lineTo(6.04f * s, 3.66f * s)
                lineTo(4.52f * s, 4.54f * s)
                lineTo(2.95f * s, 4.01f * s)
                lineTo(1.75f * s, 6.09f * s)
                lineTo(3.08f * s, 7.12f * s)
                lineTo(3.08f * s, 8.88f * s)
                lineTo(1.75f * s, 9.91f * s)
                lineTo(2.95f * s, 11.99f * s)
                lineTo(4.52f * s, 11.46f * s)
                lineTo(6.04f * s, 12.34f * s)
                lineTo(6.4f * s, 14.0f * s)
                lineTo(9.6f * s, 14.0f * s)
                lineTo(9.96f * s, 12.34f * s)
                lineTo(11.48f * s, 11.46f * s)
                lineTo(13.05f * s, 11.99f * s)
                lineTo(14.25f * s, 9.91f * s)
                lineTo(12.92f * s, 8.88f * s)
                close()
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun Globe(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawCircle(c, radius = 5.6f * s, center = Offset(8f * s, 8f * s), style = stroke)
            drawLine(c, Offset(2.5f * s, 8f * s), Offset(13.5f * s, 8f * s), stroke.width, StrokeCap.Round)
            val meridian = Path().apply {
                moveTo(8f * s, 2.4f * s)
                cubicTo(10.6f * s, 4.4f * s, 10.6f * s, 11.6f * s, 8f * s, 13.6f * s)
                cubicTo(5.4f * s, 11.6f * s, 5.4f * s, 4.4f * s, 8f * s, 2.4f * s)
            }
            drawPath(meridian, c, style = stroke)
        }
    }

    @Composable
    fun Laptop(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(3f * s, 3.5f * s),
                size = Size(10f * s, 7f * s),
                cornerRadius = CornerRadius(1.2f * s, 1.2f * s),
                style = stroke,
            )
            drawLine(c, Offset(1.8f * s, 12.5f * s), Offset(14.2f * s, 12.5f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun ArrowUp(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.5f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(4.5f * s, 9.8f * s)
                lineTo(8f * s, 6.2f * s)
                lineTo(11.5f * s, 9.8f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun ArrowDown(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.5f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(4.5f * s, 6.2f * s)
                lineTo(8f * s, 9.8f * s)
                lineTo(11.5f * s, 6.2f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun ArrowLeft(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.5f, modifier) { s, stroke, c ->
            drawLine(c, Offset(12.5f * s, 8f * s), Offset(3.5f * s, 8f * s), stroke.width, StrokeCap.Round)
            val p = Path().apply {
                moveTo(7.5f * s, 4f * s)
                lineTo(3.5f * s, 8f * s)
                lineTo(7.5f * s, 12f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun Trash(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            drawLine(c, Offset(2.8f * s, 4.5f * s), Offset(13.2f * s, 4.5f * s), stroke.width, StrokeCap.Round)
            val body = Path().apply {
                moveTo(4.2f * s, 4.5f * s)
                lineTo(4.9f * s, 12.7f * s)
                lineTo(11.1f * s, 12.7f * s)
                lineTo(11.8f * s, 4.5f * s)
            }
            drawPath(body, c, style = stroke)
            val handle = Path().apply {
                moveTo(6.2f * s, 4.5f * s)
                lineTo(6.2f * s, 2.8f * s)
                lineTo(9.8f * s, 2.8f * s)
                lineTo(9.8f * s, 4.5f * s)
            }
            drawPath(handle, c, style = stroke)
        }
    }

    @Composable
    fun Refresh(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.45f, modifier) { s, stroke, c ->
            val arc = Path().apply {
                arcTo(Rect(2.8f * s, 2.8f * s, 13.2f * s, 13.2f * s), 0f, 305f, false)
            }
            drawPath(arc, c, style = stroke)
            val head = Path().apply {
                moveTo(13.5f * s, 2.5f * s)
                lineTo(13.5f * s, 5.5f * s)
                lineTo(10.5f * s, 5.5f * s)
            }
            drawPath(head, c, style = stroke)
        }
    }

    @Composable
    fun Edit(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.4f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(11.3f * s, 2.7f * s)
                lineTo(13.4f * s, 4.8f * s)
                lineTo(5.8f * s, 12.4f * s)
                lineTo(3.0f * s, 13.1f * s)
                lineTo(3.7f * s, 10.3f * s)
                close()
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun Search(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.45f, modifier) { s, stroke, c ->
            drawCircle(c, radius = 4.3f * s, center = Offset(7.2f * s, 7.2f * s), style = stroke)
            drawLine(c, Offset(10.5f * s, 10.5f * s), Offset(13.5f * s, 13.5f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun ChevronDown(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.5f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(4.5f * s, 6.2f * s)
                lineTo(8f * s, 9.8f * s)
                lineTo(11.5f * s, 6.2f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun ChevronRight(tint: Color, size: Dp = 14.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.5f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(6.2f * s, 4.5f * s)
                lineTo(9.8f * s, 8f * s)
                lineTo(6.2f * s, 11.5f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun ChevronLeft(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.6f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(10.0f * s, 3.8f * s)
                lineTo(5.8f * s, 8.0f * s)
                lineTo(10.0f * s, 12.2f * s)
            }
            drawPath(p, c, style = stroke)
        }
    }

    @Composable
    fun Command(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            // ⌘ looped square
            drawRoundRect(c, Offset(5.8f * s, 5.8f * s), Size(4.4f * s, 4.4f * s), CornerRadius(0.6f * s, 0.6f * s), style = stroke)
            drawRoundRect(c, Offset(2.4f * s, 2.4f * s), Size(3.4f * s, 3.4f * s), CornerRadius(1.7f * s, 1.7f * s), style = stroke)
            drawRoundRect(c, Offset(10.2f * s, 2.4f * s), Size(3.4f * s, 3.4f * s), CornerRadius(1.7f * s, 1.7f * s), style = stroke)
            drawRoundRect(c, Offset(2.4f * s, 10.2f * s), Size(3.4f * s, 3.4f * s), CornerRadius(1.7f * s, 1.7f * s), style = stroke)
            drawRoundRect(c, Offset(10.2f * s, 10.2f * s), Size(3.4f * s, 3.4f * s), CornerRadius(1.7f * s, 1.7f * s), style = stroke)
        }
    }

    @Composable
    fun Copy(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawRoundRect(c, Offset(5.5f * s, 5.5f * s), Size(8.0f * s, 8.0f * s), CornerRadius(1.6f * s, 1.6f * s), style = stroke)
            val back = Path().apply {
                moveTo(10.5f * s, 5.5f * s)
                lineTo(10.5f * s, 3.5f * s)
                arcTo(Rect(8.9f * s, 2.5f * s, 10.5f * s, 4.1f * s), 0f, -90f, false)
                lineTo(3.5f * s, 2.5f * s)
                arcTo(Rect(2.5f * s, 2.5f * s, 4.1f * s, 4.1f * s), 270f, -90f, false)
                lineTo(2.5f * s, 9.5f * s)
                arcTo(Rect(2.5f * s, 8.9f * s, 4.1f * s, 10.5f * s), 180f, -90f, false)
                lineTo(5.5f * s, 10.5f * s)
            }
            drawPath(back, c, style = stroke)
        }
    }

    @Composable
    fun Eraser(tint: Color, size: Dp = 14.5.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            val p = Path().apply {
                moveTo(2.5f * s, 10.2f * s)
                lineTo(8.8f * s, 3.8f * s)
                lineTo(13.2f * s, 8.2f * s)
                lineTo(8.4f * s, 13.0f * s)
                lineTo(5.0f * s, 13.0f * s)
                close()
            }
            drawPath(p, c, style = stroke)
            drawLine(c, Offset(8.4f * s, 13.0f * s), Offset(13.5f * s, 13.0f * s), stroke.width, StrokeCap.Round)
        }
    }

    @Composable
    fun KeyboardHide(tint: Color, size: Dp = 16.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawRoundRect(
                color = c,
                topLeft = Offset(1.8f * s, 2.4f * s),
                size = Size(12.4f * s, 7.2f * s),
                cornerRadius = CornerRadius(1.5f * s, 1.5f * s),
                style = stroke,
            )
            // Tiny key dots
            drawLine(c, Offset(4.2f * s, 4.9f * s), Offset(4.8f * s, 4.9f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(7.7f * s, 4.9f * s), Offset(8.3f * s, 4.9f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(11.2f * s, 4.9f * s), Offset(11.8f * s, 4.9f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(5.2f * s, 7.3f * s), Offset(10.8f * s, 7.3f * s), stroke.width, StrokeCap.Round)
            // Down chevron
            val chev = Path().apply {
                moveTo(5.6f * s, 11.7f * s)
                lineTo(8.0f * s, 14.0f * s)
                lineTo(10.4f * s, 11.7f * s)
            }
            drawPath(chev, c, style = stroke)
        }
    }

    @Composable
    fun FourWayArrows(tint: Color, size: Dp = 15.dp, modifier: Modifier = Modifier) {
        StrokeIcon(size, tint, 1.35f, modifier) { s, stroke, c ->
            drawLine(c, Offset(8f * s, 2.2f * s), Offset(8f * s, 13.8f * s), stroke.width, StrokeCap.Round)
            drawLine(c, Offset(2.2f * s, 8f * s), Offset(13.8f * s, 8f * s), stroke.width, StrokeCap.Round)
            val heads = Path().apply {
                // Up
                moveTo(6.1f * s, 4.1f * s); lineTo(8f * s, 2.2f * s); lineTo(9.9f * s, 4.1f * s)
                // Down
                moveTo(6.1f * s, 11.9f * s); lineTo(8f * s, 13.8f * s); lineTo(9.9f * s, 11.9f * s)
                // Left
                moveTo(4.1f * s, 6.1f * s); lineTo(2.2f * s, 8f * s); lineTo(4.1f * s, 9.9f * s)
                // Right
                moveTo(11.9f * s, 6.1f * s); lineTo(13.8f * s, 8f * s); lineTo(11.9f * s, 9.9f * s)
            }
            drawPath(heads, c, style = stroke)
        }
    }
}
