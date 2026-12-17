package com.retty.mobile.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor
import java.util.concurrent.ConcurrentHashMap

private object GlyphCache {
    private val map = ConcurrentHashMap<String, ImageBitmap?>()

    fun get(context: Context, key: String): ImageBitmap? {
        val clean = key.lowercase().replace('-', '_').ifBlank { "terminal" }
        return map.getOrPut(clean) {
            val candidates = listOf("glyphs/rex_glyph_$clean.png", "glyphs/rex_glyph_terminal.png")
            for (path in candidates) {
                val bmp = runCatching {
                    context.assets.open(path).use { BitmapFactory.decodeStream(it) }
                }.getOrNull()
                if (bmp != null) return@getOrPut bmp.asImageBitmap()
            }
            null
        }
    }
}

private data class GlyphCardStyle(
    val bg: Int?,
    val fg: Int?,
    val colored: Boolean = false,
)

private fun glyphCardStyle(glyph: String): GlyphCardStyle = when (glyph.lowercase()) {
    "amp" -> GlyphCardStyle(0xF04838, 0xFFFFFF)
    "android" -> GlyphCardStyle(0x30B866, 0xFFFFFF)
    "antigravity" -> GlyphCardStyle(0x3888F8, 0xFFFFFF)
    "azure" -> GlyphCardStyle(0x0078D4, 0xFFFFFF)
    "bash", "zsh", "fish", "nushell", "pwsh", "cmd", "terminal", "rex", "minimal" ->
        GlyphCardStyle(0x2B2D31, 0xFFFFFF)
    "bat" -> GlyphCardStyle(0x31369E, 0xFFFFFF)
    "bazel" -> GlyphCardStyle(0x43A047, 0xFFFFFF)
    "brew" -> GlyphCardStyle(0xFBB040, 0x000000)
    "btop" -> GlyphCardStyle(0x1E0A08, 0xFFFFFF, colored = true)
    "buck" -> GlyphCardStyle(0xFFFFFF, 0x000000, colored = true)
    "bun" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "cargo" -> GlyphCardStyle(0xCE422B, 0xFFFFFF)
    "clang" -> GlyphCardStyle(0x262D3A, 0xFFFFFF)
    "claude" -> GlyphCardStyle(0xD97757, 0xFFFFFF)
    "cloudflare" -> GlyphCardStyle(0xF38020, 0xFFFFFF)
    "codex" -> GlyphCardStyle(0x111111, 0xFFFFFF)
    "copilot" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "crush" -> GlyphCardStyle(0x6B50FF, 0xFFFFFF)
    "cursor" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "d2" -> GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored = true)
    "dart" -> GlyphCardStyle(0x0175C2, 0xFFFFFF)
    "devin" -> GlyphCardStyle(0x20C098, 0xFFFFFF)
    "docker" -> GlyphCardStyle(0x2496ED, 0xFFFFFF)
    "dotnet" -> GlyphCardStyle(0x512BD4, 0xFFFFFF)
    "droid" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "elixir" -> GlyphCardStyle(0x8847B9, 0xFFFFFF)
    "emacs" -> GlyphCardStyle(0x7F5AB6, 0xFFFFFF)
    "flutter" -> GlyphCardStyle(0x02569B, 0xFFFFFF)
    "gemini" -> GlyphCardStyle(0x8E75B2, 0xFFFFFF)
    "git" -> GlyphCardStyle(0xF03C2E, 0xFFFFFF)
    "github" -> GlyphCardStyle(0x181717, 0xFFFFFF)
    "gitlab" -> GlyphCardStyle(0xFC6D26, 0xFFFFFF)
    "go" -> GlyphCardStyle(0x00ADD8, 0xFFFFFF)
    "grok" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "herdr" -> GlyphCardStyle(0xDF7334, 0xFFFFFF)
    "hermes" -> GlyphCardStyle(0x5B46E8, 0xFFFFFF)
    "heroku" -> GlyphCardStyle(0xFFFFFF, 0x000000, colored = true)
    "homey" -> GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored = true)
    "htop" -> GlyphCardStyle(0x009020, 0xFFFFFF)
    "hugging-face" -> GlyphCardStyle(0xFFD21E, 0x000000)
    "hx" -> GlyphCardStyle(0x281733, 0xFFFFFF)
    "jj" -> GlyphCardStyle(0xA9BEDD, 0xFFFFFF, colored = true)
    "jupyter" -> GlyphCardStyle(0xF37626, 0xFFFFFF)
    "k9s" -> GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored = true)
    "kakoune" -> GlyphCardStyle(0x1E1E1E, 0xFFFFFF, colored = true)
    "kiro" -> GlyphCardStyle(0x9040F8, 0xFFFFFF)
    "kube" -> GlyphCardStyle(0x326CE5, 0xFFFFFF)
    "leaf" -> GlyphCardStyle(0x0B1E17, 0xFFFFFF, colored = true)
    "llama-cpp" -> GlyphCardStyle(0x1F1F1F, 0xFFFFFF)
    "mistral" -> GlyphCardStyle(0xFA520F, 0xFFFFFF)
    "neovim" -> GlyphCardStyle(0x57A143, 0xFFFFFF)
    "nix" -> GlyphCardStyle(0x5277C3, 0xFFFFFF)
    "node" -> GlyphCardStyle(0x5FA04E, 0xFFFFFF)
    "ollama" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "openclaw" -> GlyphCardStyle(0xC83030, 0xFFFFFF)
    "opencode" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "php" -> GlyphCardStyle(0x777BB4, 0xFFFFFF)
    "pi" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "pnpm" -> GlyphCardStyle(0xF69220, 0xFFFFFF)
    "podman" -> GlyphCardStyle(0x892CA0, 0xFFFFFF)
    "postgres" -> GlyphCardStyle(0x4169E1, 0xFFFFFF)
    "python" -> GlyphCardStyle(0x3776AB, 0xFFFFFF)
    "ruby" -> GlyphCardStyle(0xCC342D, 0xFFFFFF)
    "rust" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "ssh" -> GlyphCardStyle(0x0D9488, 0xFFFFFF)
    "swift" -> GlyphCardStyle(0xF05138, 0xFFFFFF)
    "tailscale" -> GlyphCardStyle(0x242424, 0xFFFFFF)
    "terraform" -> GlyphCardStyle(0x844FBA, 0xFFFFFF)
    "tmux" -> GlyphCardStyle(0x1BB91F, 0xFFFFFF)
    "top" -> GlyphCardStyle(0x2B2D31, 0x98E491)
    "uv" -> GlyphCardStyle(0xDE5FE9, 0xFFFFFF)
    "vercel" -> GlyphCardStyle(0x000000, 0xFFFFFF)
    "vim" -> GlyphCardStyle(0x019733, 0xFFFFFF)
    "vite", "vite-plus" -> GlyphCardStyle(0x9135FF, 0xFFFFFF)
    "waypoint" -> GlyphCardStyle(0xFFFFFF, 0x000000, colored = true)
    "yazi" -> GlyphCardStyle(0x1E1E1E, 0xFFFFFF, colored = true)
    "zellij" -> GlyphCardStyle(0x181924, 0xFFFFFF, colored = true)
    "zig" -> GlyphCardStyle(0xF7A41D, 0x000000)
    else -> GlyphCardStyle(null, null)
}

/** Program priority tier matching macOS Retty `program_priority`: 2 = AI Agent, 1 = Tool/Editor, 0 = Shell. */
private fun glyphProgramTier(glyph: String): Int = when (glyph.lowercase()) {
    "claude", "codex", "gemini", "opencode", "cursor", "antigravity", "hermes", "copilot",
    "devin", "amp", "crush", "droid", "kiro", "openclaw", "pi", "grok", "ollama", "llama-cpp",
    "mistral", "prime-agent" -> 2
    "terminal", "zsh", "bash", "fish", "nushell", "pwsh", "cmd", "rex", "" -> 0
    else -> 1
}

fun isAgentGlyph(glyph: String): Boolean = glyphProgramTier(glyph) == 2

/**
 * Luminous brand accent color used for WorkingIconGlow (matches macOS/iOS Retty `programAccentColor`).
 */
fun programAccentRgb(glyph: String, dark: Boolean, fallbackRgb: Int): Int {
    val style = glyphCardStyle(glyph)
    val bg = style.bg ?: return fallbackRgb
    // Neutral/black/white glyph cards fall back to the theme's luminous working color
    val r = (bg shr 16) and 0xFF
    val g = (bg shr 8) and 0xFF
    val b = bg and 0xFF
    val maxC = maxOf(r, g, b)
    val minC = minOf(r, g, b)
    val isNeutral = (maxC - minC) < 22 || maxC < 45 || minC > 225
    return if (isNeutral) fallbackRgb else bg
}

private object DinoAssetCache {
    @Volatile
    private var bmp: ImageBitmap? = null
    @Volatile
    private var loaded = false

    fun get(context: Context): ImageBitmap? {
        if (loaded) return bmp
        synchronized(this) {
            if (!loaded) {
                bmp = runCatching {
                    context.assets.open("retty_dino.png").use { BitmapFactory.decodeStream(it) }?.asImageBitmap()
                }.getOrNull()
                loaded = true
            }
        }
        return bmp
    }
}

/**
 * Official Retty Triceratops head brand mark (`retty_dino.png`).
 */
@Composable
fun RettyDinoIcon(
    size: Dp = 24.dp,
    modifier: Modifier = Modifier,
) {
    val ctx = LocalContext.current
    val bmp = remember { DinoAssetCache.get(ctx) }
    if (bmp != null) {
        Image(
            bitmap = bmp,
            contentDescription = "Retty",
            contentScale = ContentScale.Fit,
            modifier = modifier.size(size),
        )
    }
}

/**
 * Frosted glass-like translucent circle button matching iOS Liquid Glass styling on Android.
 */
@Composable
fun FrostedGlassCircleButton(
    theme: ThemePalette,
    onClick: () -> Unit,
    size: Dp = 36.dp,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    val fill = if (theme.dark) {
        rgbColor(theme.sidebarHover).copy(alpha = 0.86f)
    } else {
        Color.White.copy(alpha = 0.88f)
    }
    val rim = if (theme.dark) {
        Color.White.copy(alpha = 0.14f)
    } else {
        Color.Black.copy(alpha = 0.08f)
    }
    Box(
        modifier = modifier
            .size(size)
            .shadow(if (theme.dark) 4.dp else 5.dp, CircleShape, clip = false)
            .clip(CircleShape)
            .background(fill)
            .border(0.75.dp, rim, CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
        content = content,
    )
}

/**
 * Breathing yellow reconnect status dot -> turns red ONLY after 8s timeout (`errorTimedOut`).
 */
@Composable
fun HostStatusDot(
    status: String,
    errorTimedOut: Boolean,
    theme: ThemePalette,
    size: Dp = 7.dp,
    modifier: Modifier = Modifier,
) {
    when {
        status == "online" -> {
            Box(
                modifier = modifier
                    .size(size)
                    .clip(CircleShape)
                    .background(rgbColor(theme.online)),
            )
        }
        errorTimedOut -> {
            Box(
                modifier = modifier
                    .size(size)
                    .clip(CircleShape)
                    .background(rgbColor(theme.error)),
            )
        }
        else -> {
            val transition = rememberInfiniteTransition(label = "hostBreathe")
            val pulse by transition.animateFloat(
                initialValue = 0.35f,
                targetValue = 1.0f,
                animationSpec = infiniteRepeatable(
                    animation = tween(durationMillis = 950, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Reverse,
                ),
                label = "hostBreatheAlpha",
            )
            val yellow = Color(0xFFF2C94C)
            Box(
                modifier = modifier
                    .size(size)
                    .clip(CircleShape)
                    .background(yellow.copy(alpha = pulse)),
            )
        }
    }
}

fun statusBadgeColor(state: String?, unseen: Boolean, theme: ThemePalette): Color? = when (state) {
    "blocked" -> rgbColor(theme.blocked)
    "error" -> rgbColor(theme.error)
    "working" -> rgbColor(theme.working)
    "done" -> rgbColor(theme.online)
    else -> if (unseen) rgbColor(theme.accent) else null
}

/**
 * Single rounded-square Rex brand glyph card (pane headers, waiting list, sheets).
 */
@Composable
fun ProgramGlyphCard(
    glyph: String,
    theme: ThemePalette,
    size: Dp = 20.dp,
    statusColor: Color? = null,
    ringColor: Color = rgbColor(theme.sidebarBg),
    modifier: Modifier = Modifier,
) {
    val ctx = LocalContext.current
    val bitmap = remember(glyph) { GlyphCache.get(ctx, glyph) }
    val style = remember(glyph) { glyphCardStyle(glyph) }
    val cardBg = style.bg?.let { rgbColor(it) } ?: if (theme.dark) Color(0xFF313339) else Color(0xFF2B2D31)
    val tint = style.fg?.let { rgbColor(it) } ?: Color.White
    val corner = (size * 0.27f).coerceAtLeast(4.dp)

    Box(modifier = modifier.size(size)) {
        Box(
            modifier = Modifier
                .size(size)
                .clip(RoundedCornerShape(corner))
                .background(cardBg),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(
                    bitmap = bitmap,
                    contentDescription = glyph,
                    modifier = Modifier.size(size * 0.68f),
                    colorFilter = if (style.colored) null else ColorFilter.tint(tint),
                )
            }
        }
        if (statusColor != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .offset(x = 2.dp, y = (-2).dp)
                    .size(8.dp)
                    .clip(CircleShape)
                    .background(ringColor),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(5.5.dp)
                        .clip(CircleShape)
                        .background(statusColor),
                )
            }
        }
    }
}

/**
 * Landscape pill-rectangle card used inside the Sidebar's vertical card-deck stack
 * (matching macOS Retty `rex_session_card_icon`).
 */
@Composable
private fun SessionLandscapeCard(
    glyph: String,
    cardW: Dp,
    cardH: Dp,
    bezelBg: Color,
    bezelBorder: Color,
    modifier: Modifier = Modifier,
) {
    val ctx = LocalContext.current
    val bitmap = remember(glyph) { GlyphCache.get(ctx, glyph) }
    val style = remember(glyph) { glyphCardStyle(glyph) }
    val cardBg = style.bg?.let { rgbColor(it) } ?: Color(0xFF2B2D31)
    val tint = style.fg?.let { rgbColor(it) } ?: Color.White
    val pad = 0.75.dp
    val border = 0.75.dp
    val outerW = cardW + (pad + border) * 2
    val outerH = cardH + (pad + border) * 2
    val innerRadius = (cardH * 0.34f).coerceAtLeast(3.8.dp)
    val outerRadius = (innerRadius + pad + border).coerceAtLeast(4.8.dp)
    val glyphSize = (cardH * 0.70f).coerceAtLeast(8.dp)

    Box(
        modifier = modifier
            .size(outerW, outerH)
            .shadow(1.dp, RoundedCornerShape(outerRadius), clip = false)
            .clip(RoundedCornerShape(outerRadius))
            .background(bezelBg)
            .border(border, bezelBorder, RoundedCornerShape(outerRadius)),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(cardW, cardH)
                .clip(RoundedCornerShape(innerRadius))
                .background(cardBg),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(
                    bitmap = bitmap,
                    contentDescription = glyph,
                    modifier = Modifier.size(glyphSize),
                    colorFilter = if (style.colored) null else ColorFilter.tint(tint),
                )
            }
        }
    }
}

data class SessionStackEntry(
    val glyph: String,
    val statusPriority: Int = 0,
    val isActive: Boolean = false,
    val lastActivityMs: Long = 0L,
)

/**
 * Select up to `maxCount` glyphs for the Sidebar vertical stack (most-active/agent in front,
 * distinct glyphs first, then filling remaining slots with duplicates up to `min(entries, maxCount)`).
 */
private fun pickVerticalStackGlyphs(entries: List<SessionStackEntry>, maxCount: Int = 3): List<String> {
    if (entries.isEmpty()) return listOf("terminal")
    val ranked = entries.withIndex().sortedWith(
        compareByDescending<IndexedValue<SessionStackEntry>> { if (it.value.statusPriority >= 2) it.value.statusPriority else 0 }
            .thenByDescending { glyphProgramTier(it.value.glyph) }
            .thenByDescending { it.value.isActive }
            .thenByDescending { it.value.lastActivityMs }
            .thenByDescending { if (it.value.statusPriority == 1) 1 else 0 }
            .thenBy { it.index }
    )
    val picked = mutableListOf<String>()
    val seen = mutableSetOf<String>()
    val leftovers = mutableListOf<String>()
    for (entry in ranked) {
        val g = entry.value.glyph.ifBlank { "terminal" }
        if (seen.add(g)) {
            if (picked.size < maxCount) picked.add(g)
        } else {
            leftovers.add(g)
        }
    }
    for (g in leftovers) {
        if (picked.size >= maxCount) break
        picked.add(g)
    }
    return picked.ifEmpty { listOf("terminal") }
}

/**
 * Exact macOS Retty Sidebar Vertical Perspective Card-Deck Stack (`rex_vertical_stacked_icons`):
 * Up to 3 landscape rounded cards stacked vertically (back cards narrower & higher, most-active
 * front card at the bottom), with outer bezel frame, hairline border, and top-right status dot.
 */
@Composable
fun StackedSessionGlyphs(
    entries: List<SessionStackEntry>,
    theme: ThemePalette,
    statusColor: Color?,
    slotWidth: Dp = 28.dp,
    modifier: Modifier = Modifier,
) {
    val picked = remember(entries) { pickVerticalStackGlyphs(entries, maxCount = 3) }
    val count = picked.size
    val bezelBg = if (theme.dark) Color(0xFF353840) else Color.White
    val bezelBorder = if (theme.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.13f)
    val padBorder = 1.5.dp // (0.75 pad + 0.75 border) per side

    if (count == 1) {
        val cardW = (slotWidth - 4.dp).coerceIn(19.dp, 24.5.dp)
        val cardH = (cardW * 0.72f)
        val outerW = cardW + padBorder * 2
        val outerH = cardH + padBorder * 2
        val frontLeft = ((slotWidth - outerW) / 2f).coerceAtLeast(0.dp)
        Box(
            modifier = modifier.size(slotWidth, outerH),
            contentAlignment = Alignment.Center,
        ) {
            SessionLandscapeCard(
                glyph = picked[0],
                cardW = cardW,
                cardH = cardH,
                bezelBg = bezelBg,
                bezelBorder = bezelBorder,
            )
            if (statusColor != null) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .offset(x = frontLeft + outerW - 7.5.dp, y = (-2.5).dp)
                        .size(10.dp)
                        .clip(CircleShape)
                        .background(bezelBg),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(
                        modifier = Modifier
                            .size(6.5.dp)
                            .clip(CircleShape)
                            .background(statusColor),
                    )
                }
            }
        }
        return
    }

    val stepY = if (count == 2) 4.2.dp else 3.8.dp
    val frontW = (slotWidth - padBorder * 2 - 0.5.dp).coerceIn(19.dp, 24.5.dp)
    val frontH = if (count == 2) 17.dp else 16.dp
    val taperW = 2.6.dp
    val taperH = 1.4.dp
    val frontOuterW = frontW + padBorder * 2
    val frontOuterH = frontH + padBorder * 2
    val frontTop = stepY * (count - 1)
    val frontLeft = ((slotWidth - frontOuterW) / 2f).coerceAtLeast(0.dp)
    val totalH = frontOuterH + frontTop

    // Draw back-to-front: idx = count-1 (topmost back card) down to idx = 0 (bottom front card).
    Box(modifier = modifier.size(slotWidth, totalH)) {
        for (idx in (count - 1) downTo 0) {
            val cardW = (frontW - taperW * idx).coerceAtLeast(12.dp)
            val cardH = (frontH - taperH * idx).coerceAtLeast(10.dp)
            val outerW = cardW + padBorder * 2
            val top = stepY * (count - 1 - idx)
            val left = ((slotWidth - outerW) / 2f).coerceAtLeast(0.dp)
            SessionLandscapeCard(
                glyph = picked[idx],
                cardW = cardW,
                cardH = cardH,
                bezelBg = bezelBg,
                bezelBorder = bezelBorder,
                modifier = Modifier.offset(x = left, y = top),
            )
        }
        if (statusColor != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .offset(x = frontLeft + frontOuterW - 7.5.dp, y = (frontTop - 3.5.dp).coerceAtLeast(0.dp))
                    .size(10.dp)
                    .clip(CircleShape)
                    .background(bezelBg),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(6.5.dp)
                        .clip(CircleShape)
                        .background(statusColor),
                )
            }
        }
    }
}

/**
 * Exact macOS Retty Tab Bar Horizontal Overlapping Stack (`rex_stacked_icons`):
 * Up to 4 overlapping rounded-square brand cards stepped horizontally with a crisp separating ring,
 * drawn back-to-front so the primary (leftmost) card sits cleanly on top.
 */
@Composable
fun HorizontalStackedTabGlyphs(
    glyphs: List<String>,
    theme: ThemePalette,
    ringColor: Color,
    tileSize: Dp = 17.dp,
    statusColor: Color? = null,
    modifier: Modifier = Modifier,
) {
    val picked = remember(glyphs) {
        val maxStack = 4
        val distinct = mutableListOf<String>()
        val seen = mutableSetOf<String>()
        val leftovers = mutableListOf<String>()
        for (raw in glyphs) {
            val g = raw.ifBlank { "terminal" }
            if (seen.add(g)) {
                if (distinct.size < maxStack) distinct.add(g)
            } else {
                leftovers.add(g)
            }
        }
        for (g in leftovers) {
            if (distinct.size >= maxStack) break
            distinct.add(g)
        }
        distinct.ifEmpty { listOf("terminal") }
    }

    if (picked.size == 1) {
        ProgramGlyphCard(
            glyph = picked[0],
            theme = theme,
            size = tileSize,
            statusColor = statusColor,
            ringColor = ringColor,
            modifier = modifier,
        )
        return
    }

    val step = (tileSize * 0.36f).coerceAtLeast(5.5.dp)
    val ring = 1.dp
    val outer = tileSize + ring * 2
    val totalW = outer + step * (picked.size - 1)
    val outerRadius = (tileSize * 0.27f + ring).coerceAtLeast(4.dp)

    // Draw back-to-front so idx 0 (leftmost primary card) sits cleanly on top
    Box(modifier = modifier.size(totalW, outer)) {
        for (idx in (picked.size - 1) downTo 0) {
            val left = step * idx
            Box(
                modifier = Modifier
                    .offset(x = left, y = 0.dp)
                    .size(outer)
                    .clip(RoundedCornerShape(outerRadius))
                    .background(ringColor),
                contentAlignment = Alignment.Center,
            ) {
                ProgramGlyphCard(
                    glyph = picked[idx],
                    theme = theme,
                    size = tileSize,
                    statusColor = null,
                    ringColor = ringColor,
                )
            }
        }
        if (statusColor != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .offset(x = outer - 6.dp, y = (-2).dp)
                    .size(8.5.dp)
                    .clip(CircleShape)
                    .background(ringColor),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(5.5.dp)
                        .clip(CircleShape)
                        .background(statusColor),
                )
            }
        }
    }
}
