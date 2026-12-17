package com.retty.mobile.terminal

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.util.LruCache
import android.util.TypedValue
import android.view.GestureDetector
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.widget.OverScroller
import com.retty.mobile.nativebridge.CellFlags
import com.retty.mobile.nativebridge.DetectedLinkKind
import com.retty.mobile.nativebridge.DetectedTerminalLink
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.nativebridge.TerminalFrame
import com.retty.mobile.ui.ActiveShortcutRegistry
import com.retty.mobile.ui.L10n
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Hardware-accelerated native Android View rendering `libghostty-vt` frames from `retty-core`.
 * Supports full CJK IME, hardware keyboard Kitty key encoding, smooth sub-pixel scrolling + inertia,
 * double-tap Tab, hollow unfocused cursor, cursor-pinned vertical origin for split-pane/keyboard resize,
 * long-press selection, pinch-to-zoom font size, Kitty Graphics images, and Fit-Width / Desktop-Width modes.
 */
class TerminalSurfaceView(context: Context) : View(context) {
    var hostId: String = ""
    var sessionId: String = ""
    var blockId: String = ""
    var isActivePane: Boolean = true
        set(value) {
            if (field != value) {
                field = value
                invalidate()
            }
        }
    var resizeEvenWhenInactive: Boolean = false
    var smoothScrolling: Boolean = true
        set(value) {
            if (field != value) {
                field = value
                if (!value) {
                    visualScrollOffsetY = 0f
                    invalidate()
                }
            }
        }
    var fitWidth: Boolean = true
        set(value) {
            if (field != value) {
                field = value
                panX = 0f
                scheduleResize(immediate = true)
                invalidate()
            }
        }
    var ctrlArmed: Boolean = false
    var altArmed: Boolean = false
    var onConsumeStickyMods: (() -> Unit)? = null
    var onSelectionModeChanged: ((Boolean) -> Unit)? = null
    var onFontSizeChanged: ((Float) -> Unit)? = null
    var onOpenUrl: ((String) -> Unit)? = null
    var onOpenTerminalLink: ((DetectedTerminalLink) -> Unit)? = null
    var onOpenKittyImage: ((Bitmap, String) -> Unit)? = null
    var onFocusRequested: (() -> Unit)? = null

    private var frame: TerminalFrame? = null
    private var lastFrameGen: Long = 0L
    private var fontSizeSp: Float = 13f
    private var cellWidth: Float = 20f
    private var cellHeight: Float = 40f
    private var baselineOffset: Float = 30f
    private var panX: Float = 0f
    private var visualScrollOffsetY: Float = 0f
    private var selecting: Boolean = false
    private var lastSentCols = 0
    private var lastSentRows = 0

    private val handler = Handler(Looper.getMainLooper())
    private val scroller = OverScroller(context)
    private var scrollAccumPx = 0f
    private var lastFlingY = 0
    private var lastScrollCol = 0
    private var lastScrollRow = 0

    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        typeface = Typeface.MONOSPACE
    }
    private val bgPaint = Paint()
    private val cursorPaint = Paint()
    private val cursorOutlinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 2.5f
    }
    private val selPaint = Paint().apply { color = 0x555B9BF8 }
    private val searchMatchPaint = Paint().apply { color = 0x55E0AF68 }
    private val searchSelectedPaint = Paint().apply { color = 0xAAFE8019.toInt() }
    private val linePaint = Paint().apply { strokeWidth = 2f }
    private val rectF = RectF()
    private val srcRect = Rect()
    private val dstRect = RectF()

    private val typefaceRegular: Typeface
    private val typefaceBold: Typeface
    private val typefaceItalic: Typeface
    private val typefaceBoldItalic: Typeface
    private val runBuilder = StringBuilder(256)

    private val kittyCache = object : LruCache<String, Bitmap>(16) {}

    private val resizeRunnable = Runnable { performResizeIfNeeded() }

    private val scaleDetector = ScaleGestureDetector(
        context,
        object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
            override fun onScale(detector: ScaleGestureDetector): Boolean {
                val next = (fontSizeSp * detector.scaleFactor).coerceIn(9f, 26f)
                if (abs(next - fontSizeSp) >= 0.25f) {
                    setFontSizeSp(next)
                    onFontSizeChanged?.invoke(next)
                }
                return true
            }
        }
    )

    private val gestureDetector = GestureDetector(
        context,
        object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean {
                if (!scroller.isFinished) scroller.forceFinished(true)
                val (col, row) = pixelToCell(e.x, e.y)
                lastScrollCol = col
                lastScrollRow = row
                return true
            }

            override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                onFocusRequested?.invoke()
                if (selecting) {
                    clearSelection()
                    return true
                }
                // 1. Check inline Kitty Graphics image hit first
                val kittyHit = hitTestKittyImage(e.x, e.y)
                if (kittyHit != null) {
                    performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                    onOpenKittyImage?.invoke(kittyHit.first, kittyHit.second)
                    return true
                }
                // 2. Check OSC 8 hyperlink, plain-text URL, image URL, or remote/local image path
                val (col, row) = pixelToCell(e.x, e.y)
                val detected = RettyNativeBridge.detectLinkAt(hostId, blockId, col, row)
                if (detected != null) {
                    performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                    val linkCb = onOpenTerminalLink
                    if (linkCb != null) {
                        linkCb(detected)
                    } else if (detected.kind != DetectedLinkKind.IMAGE_PATH) {
                        onOpenUrl?.invoke(detected.target)
                    }
                    return true
                }
                requestFocusAndShowIme()
                return true
            }

            override fun onDoubleTap(e: MotionEvent): Boolean {
                onFocusRequested?.invoke()
                if (selecting) {
                    clearSelection()
                    return true
                }
                if (hostId.isNotEmpty() && blockId.isNotEmpty()) {
                    performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                    RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, "tab", 0, "\t")
                }
                return true
            }

            override fun onLongPress(e: MotionEvent) {
                val (col, row) = pixelToCell(e.x, e.y)
                selecting = true
                onSelectionModeChanged?.invoke(true)
                RettyNativeBridge.nativeSelectionBegin(hostId, blockId, col, row, 1)
                refreshFrame(force = true)
                parent?.requestDisallowInterceptTouchEvent(true)
            }

            override fun onScroll(
                e1: MotionEvent?,
                e2: MotionEvent,
                distanceX: Float,
                distanceY: Float,
            ): Boolean {
                if (selecting) {
                    val (col, row) = pixelToCell(e2.x, e2.y)
                    RettyNativeBridge.nativeSelectionUpdate(hostId, blockId, col, row)
                    refreshFrame(force = true)
                    return true
                }

                // In Desktop-Width mode, allow horizontal panning across wider remote columns
                if (!fitWidth && abs(distanceX) > abs(distanceY) * 1.15f) {
                    val f = frame
                    if (f != null) {
                        val contentW = f.cols * cellWidth
                        val maxPan = max(0f, contentW - width + paddingLeft + paddingRight)
                        val nextPan = (panX + distanceX).coerceIn(0f, maxPan)
                        if (abs(nextPan - panX) > 0.5f) {
                            panX = nextPan
                            parent?.requestDisallowInterceptTouchEvent(true)
                            invalidate()
                            return true
                        }
                    }
                    return false
                }

                // Vertical scrollback / TUI mouse wheel at the touched cell coordinate
                if (abs(distanceY) > abs(distanceX) * 1.1f) {
                    parent?.requestDisallowInterceptTouchEvent(true)
                    val (col, row) = pixelToCell(e2.x, e2.y)
                    lastScrollCol = col
                    lastScrollRow = row
                    applyScrollDeltaPx(distanceY, col, row)
                    return true
                }
                return false
            }

            override fun onFling(
                e1: MotionEvent?,
                e2: MotionEvent,
                velocityX: Float,
                velocityY: Float,
            ): Boolean {
                if (selecting || abs(velocityY) <= abs(velocityX)) return false
                lastFlingY = 0
                scroller.fling(0, 0, 0, (-velocityY).roundToInt(), 0, 0, -50_000, 50_000)
                postInvalidateOnAnimation()
                return true
            }
        }
    )

    init {
        val fonts = loadTerminalFonts(context)
        typefaceRegular = fonts.regular
        typefaceBold = fonts.bold
        typefaceItalic = fonts.italic
        typefaceBoldItalic = fonts.boldItalic
        textPaint.typeface = typefaceRegular
        isFocusable = true
        isFocusableInTouchMode = true
        updateFontMetrics()
    }

    private fun applyScrollDeltaPx(dy: Float, col: Int, row: Int) {
        scrollAccumPx += dy
        val lines = (scrollAccumPx / cellHeight).toInt()
        if (lines != 0) {
            scrollAccumPx -= lines * cellHeight
            RettyNativeBridge.nativeScrollTerminal(
                hostId,
                sessionId,
                blockId,
                col,
                row,
                lines,
            )
            refreshFrame(force = true)
        }
        if (smoothScrolling) {
            val f = frame
            val atBottom = f != null && f.viewportActive && scrollAccumPx > 0f
            val atTop = f != null && f.scrollbackRows > 0 && f.viewportOffset == 0 && scrollAccumPx < 0f
            if (atBottom || atTop) {
                scrollAccumPx = 0f
                visualScrollOffsetY = 0f
            } else {
                visualScrollOffsetY = (-scrollAccumPx).coerceIn(-cellHeight * 0.9f, cellHeight * 0.9f)
            }
            invalidate()
        } else if (visualScrollOffsetY != 0f) {
            visualScrollOffsetY = 0f
            invalidate()
        }
    }

    fun bind(hostId: String, sessionId: String, blockId: String, active: Boolean) {
        val changed = this.hostId != hostId || this.blockId != blockId
        this.hostId = hostId
        this.sessionId = sessionId
        this.blockId = blockId
        val becameActive = !this.isActivePane && active
        this.isActivePane = active
        if (changed) {
            lastFrameGen = 0L
            lastSentCols = 0
            lastSentRows = 0
            panX = 0f
            visualScrollOffsetY = 0f
            scrollAccumPx = 0f
            selecting = false
            RettyNativeBridge.nativeEnsureTerminal(hostId, sessionId, blockId)
            refreshFrame(force = true)
            if (active || resizeEvenWhenInactive) scheduleResize(immediate = false)
        } else if (becameActive) {
            scheduleResize(immediate = false)
            refreshFrame(force = true)
        }
    }

    fun setFontSizeSp(sp: Float) {
        val clamped = sp.coerceIn(9f, 28f)
        if (abs(clamped - fontSizeSp) < 0.05f) return
        fontSizeSp = clamped
        updateFontMetrics()
        scheduleResize(immediate = false)
        invalidate()
    }

    private fun updateFontMetrics() {
        val px = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_SP,
            fontSizeSp,
            resources.displayMetrics,
        )
        textPaint.textSize = px
        textPaint.typeface = typefaceRegular
        val fm = textPaint.fontMetrics
        cellWidth = max(6f, textPaint.measureText("0"))
        // Snap cellHeight to an exact integer pixel height so adjacent cell background rows share
        // exact integer pixel boundaries with zero subpixel hairline seams bleeding the default bg.
        cellHeight = max(12f, ceil((fm.descent - fm.ascent + fm.leading).coerceAtLeast(px * 1.24f)))
        baselineOffset = -fm.ascent + (cellHeight - (fm.descent - fm.ascent)) * 0.5f
        linePaint.strokeWidth = max(1.5f, px * 0.08f)
        cursorOutlinePaint.strokeWidth = max(1.8f, px * 0.09f)
    }

    fun refreshFrame(force: Boolean = false) {
        if (hostId.isEmpty() || blockId.isEmpty()) return
        val bytes = RettyNativeBridge.nativeReadTerminalFrame(
            hostId,
            blockId,
            if (force) 0L else lastFrameGen,
        ) ?: return
        val decoded = TerminalFrame.decode(bytes) ?: return
        frame = decoded
        lastFrameGen = decoded.frameGen
        invalidate()
    }

    fun clearSelection() {
        if (selecting) {
            selecting = false
            onSelectionModeChanged?.invoke(false)
        }
        RettyNativeBridge.nativeSelectionClear(hostId, blockId)
        refreshFrame(force = true)
    }

    fun requestFocusAndShowIme() {
        requestFocus()
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        imm?.showSoftInput(this, InputMethodManager.SHOW_IMPLICIT)
    }

    fun hideIme() {
        clearFocus()
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        imm?.hideSoftInputFromWindow(windowToken, 0)
    }

    private fun scheduleResize(immediate: Boolean) {
        handler.removeCallbacks(resizeRunnable)
        handler.postDelayed(resizeRunnable, if (immediate) 0L else 80L)
    }

    private fun performResizeIfNeeded() {
        if ((!isActivePane && !resizeEvenWhenInactive) || !fitWidth || width <= 0 || height <= 0) return
        if (hostId.isEmpty() || sessionId.isEmpty() || blockId.isEmpty()) return
        val usableW = (width - paddingLeft - paddingRight).coerceAtLeast(1)
        val usableH = (height - paddingTop - paddingBottom).coerceAtLeast(1)
        val cols = floor(usableW / cellWidth).toInt().coerceIn(24, 400)
        val rows = floor(usableH / cellHeight).toInt().coerceIn(4, 200)
        val frameMatches = frame?.let { it.cols == cols && it.rows == rows } ?: false
        if (cols == lastSentCols && rows == lastSentRows && frameMatches) return
        lastSentCols = cols
        lastSentRows = rows
        RettyNativeBridge.nativeResizeTerminal(
            hostId = hostId,
            sessionId = sessionId,
            blockId = blockId,
            cols = cols,
            rows = rows,
            cellW = cellWidth.roundToInt().coerceAtLeast(4),
            cellH = cellHeight.roundToInt().coerceAtLeast(8),
            takeOver = true,
        )
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w > 0 && h > 0) {
            scheduleResize(immediate = false)
            invalidate()
        }
    }

    override fun onDetachedFromWindow() {
        handler.removeCallbacks(resizeRunnable)
        super.onDetachedFromWindow()
    }

    override fun computeScroll() {
        if (scroller.computeScrollOffset()) {
            val curY = scroller.currY
            val dy = (curY - lastFlingY).toFloat()
            lastFlingY = curY
            applyScrollDeltaPx(dy, lastScrollCol, lastScrollRow)
            postInvalidateOnAnimation()
        } else if (visualScrollOffsetY != 0f) {
            // Gently settle fractional sub-pixel offset back to 0 when fling ends
            visualScrollOffsetY *= 0.65f
            if (abs(visualScrollOffsetY) < 0.5f) {
                visualScrollOffsetY = 0f
                scrollAccumPx = 0f
            } else {
                postInvalidateOnAnimation()
            }
            invalidate()
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        scaleDetector.onTouchEvent(event)
        if (scaleDetector.isInProgress) {
            parent?.requestDisallowInterceptTouchEvent(true)
            return true
        }
        val handled = gestureDetector.onTouchEvent(event)
        if (event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL) {
            if (scroller.isFinished) {
                scrollAccumPx = 0f
                if (visualScrollOffsetY != 0f) {
                    visualScrollOffsetY = 0f
                    invalidate()
                }
            }
            if (!selecting) {
                parent?.requestDisallowInterceptTouchEvent(false)
            }
        }
        return handled || super.onTouchEvent(event)
    }

    private fun effectiveVerticalOriginY(f: TerminalFrame): Float {
        var oy = paddingTop.toFloat() + if (smoothScrolling) visualScrollOffsetY else 0f
        // When a remote pane is taller than our visible viewport (e.g., mid split-drag or keyboard popup),
        // pin the active cursor row inside the visible area so the prompt is never clipped below the bottom.
        if (f.viewportActive && f.cursorY >= 0 && height > 0) {
            val usableBottom = (height - paddingBottom).toFloat()
            val cursorBottom = paddingTop + (f.cursorY + 1) * cellHeight
            if (cursorBottom > usableBottom) {
                oy -= (cursorBottom - usableBottom)
            }
        }
        return oy
    }

    private fun pixelToCell(x: Float, y: Float): Pair<Int, Int> {
        val f = frame ?: return 0 to 0
        val oy = effectiveVerticalOriginY(f)
        val col = floor((x - paddingLeft + panX) / cellWidth).toInt().coerceIn(0, (f.cols - 1).coerceAtLeast(0))
        val row = floor((y - oy) / cellHeight).toInt().coerceIn(0, (f.rows - 1).coerceAtLeast(0))
        return col to row
    }

    override fun onCheckIsTextEditor(): Boolean = true

    override fun onCreateInputConnection(outAttrs: EditorInfo): InputConnection {
        // Avoid TYPE_TEXT_VARIATION_VISIBLE_PASSWORD because OEM ROMs (ColorOS/MIUI/HarmonyOS)
        // force their built-in "Secure Keyboard" and block third-party IMEs (Gboard/WeType/Sogou).
        outAttrs.inputType = InputType.TYPE_CLASS_TEXT or
            InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or
            InputType.TYPE_TEXT_FLAG_MULTI_LINE
        outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_FULLSCREEN or
            EditorInfo.IME_FLAG_NO_EXTRACT_UI or
            EditorInfo.IME_ACTION_NONE
        return TerminalInputConnection(this)
    }

    private fun sendTextWithStickyMods(rawText: String) {
        if (rawText.isEmpty() || hostId.isEmpty() || blockId.isEmpty()) return
        val text = rawText.replace("\r\n", "\r").replace('\n', '\r')
        if ((ctrlArmed || altArmed) && text.length == 1) {
            val ch = text[0]
            var mods = 0
            if (ctrlArmed) mods = mods or 2
            if (altArmed) mods = mods or 4
            val keyName = ch.lowercaseChar().toString()
            RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, keyName, mods, text)
            onConsumeStickyMods?.invoke()
            return
        }
        RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, text)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (hostId.isEmpty() || blockId.isEmpty()) return super.onKeyDown(keyCode, event)
        // Let app-level bound shortcuts pass through cleanly
        if (ActiveShortcutRegistry.isBound(event)) return false

        var mods = 0
        if (event.isShiftPressed) mods = mods or 1
        if (event.isCtrlPressed || ctrlArmed) mods = mods or 2
        if (event.isAltPressed || altArmed) mods = mods or 4
        if (event.isMetaPressed) mods = mods or 8

        val named = mapAndroidKeyToGhostty(keyCode)
        if (named != null) {
            val unicodeChar = event.getUnicodeChar(event.metaState)
            val utf8 = if (unicodeChar > 0 && !event.isCtrlPressed && !event.isAltPressed) {
                String(Character.toChars(unicodeChar))
            } else {
                ""
            }
            RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, named, mods, utf8)
            if (ctrlArmed || altArmed) onConsumeStickyMods?.invoke()
            return true
        }

        val unicode = event.getUnicodeChar(event.metaState)
        if (unicode != 0 && (unicode and android.view.KeyCharacterMap.COMBINING_ACCENT) == 0) {
            val ch = String(Character.toChars(unicode))
            if (mods and (2 or 4) != 0) {
                val base = event.getUnicodeChar(0).toChar().lowercaseChar().toString()
                RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, base, mods, ch)
                if (ctrlArmed || altArmed) onConsumeStickyMods?.invoke()
            } else {
                RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, ch)
            }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private inner class TerminalInputConnection(targetView: View) : BaseInputConnection(targetView, false) {
        private var lastComposing = ""

        override fun commitText(text: CharSequence?, newCursorPosition: Int): Boolean {
            val str = text?.toString().orEmpty()
            lastComposing = ""
            if (str.isNotEmpty()) {
                sendTextWithStickyMods(str)
            }
            return true
        }

        override fun setComposingText(text: CharSequence?, newCursorPosition: Int): Boolean {
            lastComposing = text?.toString().orEmpty()
            return true
        }

        override fun finishComposingText(): Boolean {
            if (lastComposing.isNotEmpty()) {
                val toSend = lastComposing
                lastComposing = ""
                sendTextWithStickyMods(toSend)
            }
            return true
        }

        override fun deleteSurroundingText(beforeLength: Int, afterLength: Int): Boolean {
            if (beforeLength > 0) {
                repeat(beforeLength) {
                    RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, "backspace", 0, "")
                }
                return true
            }
            return super.deleteSurroundingText(beforeLength, afterLength)
        }

        override fun sendKeyEvent(event: KeyEvent): Boolean {
            if (event.action == KeyEvent.ACTION_DOWN) {
                return this@TerminalSurfaceView.onKeyDown(event.keyCode, event)
            }
            return true
        }
    }

    private fun hitTestKittyImage(x: Float, y: Float): Pair<Bitmap, String>? {
        val f = frame ?: return null
        if (f.images.isEmpty()) return null
        val ox = paddingLeft - panX
        val oy = effectiveVerticalOriginY(f)
        for (targetLayer in intArrayOf(2, 1, 0)) {
            for (i in f.images.indices.reversed()) {
                val p = f.images[i]
                if (p.layer != targetLayer) continue
                val bmp = getOrLoadKittyBitmap(p.imageId, p.generation) ?: continue
                val left = ox + p.viewportCol * cellWidth + p.cellOffsetX
                val top = oy + p.viewportRow * cellHeight + p.cellOffsetY
                val w = if (p.pixelWidth > 0) p.pixelWidth.toFloat() else bmp.width.toFloat()
                val h = if (p.pixelHeight > 0) p.pixelHeight.toFloat() else bmp.height.toFloat()
                if (x >= left && x <= left + w && y >= top && y <= top + h) {
                    val outBmp = if (p.srcW > 0 && p.srcH > 0) {
                        val sx = p.srcX.coerceIn(0, (bmp.width - 1).coerceAtLeast(0))
                        val sy = p.srcY.coerceIn(0, (bmp.height - 1).coerceAtLeast(0))
                        val sw = p.srcW.coerceIn(1, (bmp.width - sx).coerceAtLeast(1))
                        val sh = p.srcH.coerceIn(1, (bmp.height - sy).coerceAtLeast(1))
                        runCatching { Bitmap.createBitmap(bmp, sx, sy, sw, sh) }.getOrDefault(bmp)
                    } else {
                        bmp
                    }
                    return outBmp to "image-${p.imageId}.png"
                }
            }
        }
        return null
    }

    private fun getOrLoadKittyBitmap(imageId: Int, generation: Long): Bitmap? {
        val key = "$imageId:$generation"
        kittyCache.get(key)?.let { return it }
        val bytes = RettyNativeBridge.nativeGetKittyImage(hostId, blockId, imageId, generation) ?: return null
        if (bytes.size < 8) return null
        val hdr = ByteBuffer.wrap(bytes, 0, 8).order(ByteOrder.LITTLE_ENDIAN)
        val w = hdr.int
        val h = hdr.int
        if (w <= 0 || h <= 0 || bytes.size < 8 + w * h * 4) return null
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        bmp.copyPixelsFromBuffer(ByteBuffer.wrap(bytes, 8, w * h * 4))
        kittyCache.put(key, bmp)
        return bmp
    }

    private fun drawKittyLayer(canvas: Canvas, f: TerminalFrame, targetLayer: Int, ox: Float, oy: Float) {
        if (f.images.isEmpty()) return
        for (p in f.images) {
            if (p.layer != targetLayer) continue
            val bmp = getOrLoadKittyBitmap(p.imageId, p.generation) ?: continue
            val left = ox + p.viewportCol * cellWidth + p.cellOffsetX
            val top = oy + p.viewportRow * cellHeight + p.cellOffsetY
            val w = if (p.pixelWidth > 0) p.pixelWidth.toFloat() else bmp.width.toFloat()
            val h = if (p.pixelHeight > 0) p.pixelHeight.toFloat() else bmp.height.toFloat()
            dstRect.set(left, top, left + w, top + h)
            if (p.srcW > 0 && p.srcH > 0) {
                srcRect.set(p.srcX, p.srcY, p.srcX + p.srcW, p.srcY + p.srcH)
                canvas.drawBitmap(bmp, srcRect, dstRect, null)
            } else {
                canvas.drawBitmap(bmp, null, dstRect, null)
            }
        }
    }

    override fun onDraw(canvas: Canvas) {
        val f = frame
        if (f == null) {
            bgPaint.color = 0xFF17181B.toInt()
            canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)
            return
        }

        val defaultBgArgb = 0xFF000000.toInt() or (f.defaultBg and 0x00FFFFFF)
        val defaultFgArgb = 0xFF000000.toInt() or (f.defaultFg and 0x00FFFFFF)
        bgPaint.color = defaultBgArgb
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)

        val ox = paddingLeft - panX
        val oy = effectiveVerticalOriginY(f)

        // Layer 0: Kitty images below cell backgrounds
        drawKittyLayer(canvas, f, 0, ox, oy)

        val cols = f.cols
        val rows = f.rows
        val totalCells = f.cellOffsets.size

        // Pass 1: Custom cell backgrounds & inverse backgrounds (coalesced by row & pixel-snapped)
        bgPaint.isAntiAlias = false
        for (r in 0 until rows) {
            val rowTop = floor(oy + r * cellHeight)
            val rowBottom = ceil(oy + (r + 1) * cellHeight)
            if (rowBottom < 0f || rowTop > height) continue
            val rowStart = r * cols
            var c = 0
            while (c < cols) {
                val idx = rowStart + c
                if (idx >= totalCells) break
                val flags = f.cellFlags[idx]
                val inverse = (flags and CellFlags.INVERSE) != 0
                val hasCustomBg = (flags and CellFlags.BG_CUSTOM) != 0
                if (inverse || hasCustomBg) {
                    val bgRgb = if (inverse) {
                        if ((flags and CellFlags.FG_CUSTOM) != 0) f.cellFg[idx] else f.defaultFg
                    } else {
                        f.cellBg[idx]
                    }
                    if (bgRgb != f.defaultBg || inverse) {
                        val startC = c
                        var endC = c + if ((flags and CellFlags.WIDE) != 0) 2 else 1
                        while (endC < cols) {
                            val nIdx = rowStart + endC
                            if (nIdx >= totalCells) break
                            val nFlags = f.cellFlags[nIdx]
                            val nInv = (nFlags and CellFlags.INVERSE) != 0
                            val nCustom = (nFlags and CellFlags.BG_CUSTOM) != 0
                            if (!nInv && !nCustom) break
                            val nBg = if (nInv) {
                                if ((nFlags and CellFlags.FG_CUSTOM) != 0) f.cellFg[nIdx] else f.defaultFg
                            } else {
                                f.cellBg[nIdx]
                            }
                            if (nBg != bgRgb) break
                            endC += if ((nFlags and CellFlags.WIDE) != 0) 2 else 1
                        }
                        bgPaint.color = 0xFF000000.toInt() or (bgRgb and 0x00FFFFFF)
                        rectF.set(
                            floor(ox + startC * cellWidth),
                            rowTop,
                            ceil(ox + endC * cellWidth),
                            rowBottom,
                        )
                        canvas.drawRect(rectF, bgPaint)
                        c = endC
                        continue
                    }
                }
                c++
            }
        }

        // Layer 1: Kitty images below text
        drawKittyLayer(canvas, f, 1, ox, oy)

        // Pass 2: Search match highlights
        for (m in f.searchMatches) {
            val paint = if (m.isSelected) searchSelectedPaint else searchMatchPaint
            for (r in m.startRow..m.endRow) {
                val sc = if (r == m.startRow) m.startCol else 0
                val ec = if (r == m.endRow) m.endCol else (cols - 1)
                rectF.set(
                    ox + sc * cellWidth,
                    oy + r * cellHeight,
                    ox + (ec + 1) * cellWidth,
                    oy + (r + 1) * cellHeight,
                )
                canvas.drawRect(rectF, paint)
            }
        }

        // Pass 3: Selection highlight
        if (f.hasSelection) {
            for (r in 0 until rows) {
                var c = 0
                while (c < cols) {
                    if (f.isCellSelected(c, r)) {
                        val startC = c
                        while (c < cols && f.isCellSelected(c, r)) c++
                        rectF.set(
                            ox + startC * cellWidth,
                            oy + r * cellHeight,
                            ox + c * cellWidth,
                            oy + (r + 1) * cellHeight,
                        )
                        canvas.drawRect(rectF, selPaint)
                    } else {
                        c++
                    }
                }
            }
        }

        // Pass 4: Text glyphs (batched ASCII runs + exact-grid CJK/emoji/box-drawing) + decorations
        for (r in 0 until rows) {
            val rowTop = oy + r * cellHeight
            val rowBottom = rowTop + cellHeight
            if (rowBottom < 0f || rowTop > height) continue
            val baseline = rowTop + baselineOffset
            val rowStart = r * cols
            var c = 0
            while (c < cols) {
                val idx = rowStart + c
                if (idx >= totalCells) break
                val flags = f.cellFlags[idx]
                if ((flags and CellFlags.SPACER_TAIL) != 0 || (flags and CellFlags.INVISIBLE) != 0) {
                    c++
                    continue
                }
                val txt = f.cellText(idx)
                val wide = (flags and CellFlags.WIDE) != 0
                val spanCols = if (wide) 2 else 1

                if (txt.isEmpty() || txt == " ") {
                    c += spanCols
                    continue
                }

                val styleColor = resolveCellFgColor(f, idx, flags)
                val bold = (flags and CellFlags.BOLD) != 0
                val italic = (flags and CellFlags.ITALIC) != 0
                textPaint.color = styleColor
                textPaint.typeface = when {
                    bold && italic -> typefaceBoldItalic
                    bold -> typefaceBold
                    italic -> typefaceItalic
                    else -> typefaceRegular
                }

                // Batch contiguous single-width printable ASCII cells sharing the same style
                if (!wide && txt.length == 1 && txt[0].code in 0x21..0x7E) {
                    val runStartCol = c
                    runBuilder.setLength(0)
                    runBuilder.append(txt[0])
                    var nextC = c + 1
                    while (nextC < cols) {
                        val nIdx = rowStart + nextC
                        if (nIdx >= totalCells) break
                        val nFlags = f.cellFlags[nIdx]
                        if ((nFlags and (CellFlags.SPACER_TAIL or CellFlags.INVISIBLE or CellFlags.WIDE)) != 0) break
                        val nTxt = f.cellText(nIdx)
                        if (nTxt.length != 1) break
                        val ch = nTxt[0]
                        if (ch == ' ') {
                            if ((nFlags and (CellFlags.UNDERLINE or CellFlags.STRIKETHROUGH)) != (flags and (CellFlags.UNDERLINE or CellFlags.STRIKETHROUGH))) break
                            runBuilder.append(' ')
                            nextC++
                            continue
                        }
                        if (ch.code !in 0x21..0x7E) break
                        if (resolveCellFgColor(f, nIdx, nFlags) != styleColor) break
                        if (((nFlags and (CellFlags.BOLD or CellFlags.ITALIC or CellFlags.UNDERLINE or CellFlags.STRIKETHROUGH)) !=
                                (flags and (CellFlags.BOLD or CellFlags.ITALIC or CellFlags.UNDERLINE or CellFlags.STRIKETHROUGH)))
                        ) break
                        runBuilder.append(ch)
                        nextC++
                    }
                    val xStart = ox + runStartCol * cellWidth
                    val xEnd = ox + nextC * cellWidth
                    canvas.drawText(runBuilder, 0, runBuilder.length, xStart, baseline, textPaint)
                    if ((flags and CellFlags.UNDERLINE) != 0) {
                        linePaint.color = styleColor
                        val uy = baseline + cellHeight * 0.12f
                        canvas.drawLine(xStart, uy, xEnd, uy, linePaint)
                    }
                    if ((flags and CellFlags.STRIKETHROUGH) != 0) {
                        linePaint.color = styleColor
                        val sy = rowTop + cellHeight * 0.52f
                        canvas.drawLine(xStart, sy, xEnd, sy, linePaint)
                    }
                    c = nextC
                } else {
                    val xStart = ox + c * cellWidth
                    canvas.drawText(txt, xStart, baseline, textPaint)
                    if ((flags and CellFlags.UNDERLINE) != 0) {
                        linePaint.color = styleColor
                        val uy = baseline + cellHeight * 0.12f
                        canvas.drawLine(xStart, uy, ox + (c + spanCols) * cellWidth, uy, linePaint)
                    }
                    if ((flags and CellFlags.STRIKETHROUGH) != 0) {
                        linePaint.color = styleColor
                        val sy = rowTop + cellHeight * 0.52f
                        canvas.drawLine(xStart, sy, ox + (c + spanCols) * cellWidth, sy, linePaint)
                    }
                    c += spanCols
                }
            }
        }

        // Layer 2: Kitty images above text
        drawKittyLayer(canvas, f, 2, ox, oy)

        // Pass 5: Cursor (hollow/empty block when pane is unfocused, matching macOS & iOS Retty)
        if (f.cursorVisible && f.viewportActive && f.cursorY in 0 until rows && f.cursorX in 0 until cols) {
            val cx = ox + f.cursorX * cellWidth
            val cy = oy + f.cursorY * cellHeight
            val cArgb = 0xFF000000.toInt() or (f.cursorRgb and 0x00FFFFFF)
            if (!isActivePane) {
                cursorOutlinePaint.color = (cArgb and 0x00FFFFFF) or 0xCC000000.toInt()
                val halfStroke = cursorOutlinePaint.strokeWidth * 0.5f
                rectF.set(cx + halfStroke, cy + halfStroke, cx + cellWidth - halfStroke, cy + cellHeight - halfStroke)
                canvas.drawRect(rectF, cursorOutlinePaint)
            } else {
                cursorPaint.color = cArgb
                when (f.cursorStyle) {
                    2 -> { // bar
                        rectF.set(cx, cy, cx + max(3f, cellWidth * 0.14f), cy + cellHeight)
                        canvas.drawRect(rectF, cursorPaint)
                    }
                    3 -> { // underline
                        rectF.set(cx, cy + cellHeight - max(3f, cellHeight * 0.12f), cx + cellWidth, cy + cellHeight)
                        canvas.drawRect(rectF, cursorPaint)
                    }
                    else -> { // solid block
                        cursorPaint.color = (cArgb and 0x00FFFFFF) or 0xAA000000.toInt()
                        rectF.set(cx, cy, cx + cellWidth, cy + cellHeight)
                        canvas.drawRect(rectF, cursorPaint)
                    }
                }
            }
        }

        // Subtle status hint when terminal stream is not yet live
        if (f.statusCode != 1 && f.utf8.isEmpty()) {
            val statusMsg = when (f.statusCode) {
                0 -> L10n.tr("stream.connecting")
                2 -> L10n.tr("stream.reconnecting")
                else -> L10n.tr("stream.offline")
            }
            textPaint.color = (defaultFgArgb and 0x00FFFFFF) or 0x88000000.toInt()
            textPaint.typeface = typefaceRegular
            canvas.drawText(statusMsg, paddingLeft.toFloat(), paddingTop + cellHeight * 2f, textPaint)
        }

        // Subtle scrollback thumb when scrolled up
        if (!f.viewportActive && f.scrollbackRows > 0) {
            val totalLines = (f.scrollbackRows + f.rows).toFloat()
            val thumbH = max(24f, (f.rows / totalLines) * height)
            val ratio = (f.viewportOffset.toFloat() / f.scrollbackRows.coerceAtLeast(1)).coerceIn(0f, 1f)
            val thumbTop = ratio * (height - thumbH)
            bgPaint.color = (defaultFgArgb and 0x00FFFFFF) or 0x55000000
            rectF.set(width - 10f, thumbTop, width - 3f, thumbTop + thumbH)
            canvas.drawRoundRect(rectF, 4f, 4f, bgPaint)
        }
    }

    private fun resolveCellFgColor(f: TerminalFrame, idx: Int, flags: Int): Int {
        val inverse = (flags and CellFlags.INVERSE) != 0
        val fgRgb = if (inverse) {
            if ((flags and CellFlags.BG_CUSTOM) != 0) f.cellBg[idx] else f.defaultBg
        } else {
            if ((flags and CellFlags.FG_CUSTOM) != 0) f.cellFg[idx] else f.defaultFg
        }
        var color = 0xFF000000.toInt() or (fgRgb and 0x00FFFFFF)
        if ((flags and CellFlags.DIM) != 0) {
            color = (color and 0x00FFFFFF) or 0x99000000.toInt()
        }
        return color
    }

    companion object {
        private data class TerminalFonts(
            val regular: Typeface,
            val bold: Typeface,
            val italic: Typeface,
            val boldItalic: Typeface,
        )

        @Volatile
        private var cachedFonts: TerminalFonts? = null

        private fun loadTerminalFonts(context: Context): TerminalFonts {
            cachedFonts?.let { return it }
            val reg = runCatching {
                Typeface.createFromAsset(context.assets, "fonts/JetBrainsMono-Regular.ttf")
            }.getOrDefault(Typeface.MONOSPACE)
            val bold = runCatching {
                Typeface.createFromAsset(context.assets, "fonts/JetBrainsMono-Bold.ttf")
            }.getOrElse { Typeface.create(reg, Typeface.BOLD) }
            val italic = runCatching {
                Typeface.createFromAsset(context.assets, "fonts/JetBrainsMono-Italic.ttf")
            }.getOrElse { Typeface.create(reg, Typeface.ITALIC) }
            val boldItalic = runCatching {
                Typeface.createFromAsset(context.assets, "fonts/JetBrainsMono-BoldItalic.ttf")
            }.getOrElse { Typeface.create(reg, Typeface.BOLD_ITALIC) }
            return TerminalFonts(reg, bold, italic, boldItalic).also { cachedFonts = it }
        }

        fun mapAndroidKeyToGhostty(keyCode: Int): String? = when (keyCode) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> "enter"
            KeyEvent.KEYCODE_DEL -> "backspace"
            KeyEvent.KEYCODE_FORWARD_DEL -> "delete"
            KeyEvent.KEYCODE_TAB -> "tab"
            KeyEvent.KEYCODE_ESCAPE -> "escape"
            KeyEvent.KEYCODE_DPAD_UP -> "up"
            KeyEvent.KEYCODE_DPAD_DOWN -> "down"
            KeyEvent.KEYCODE_DPAD_LEFT -> "left"
            KeyEvent.KEYCODE_DPAD_RIGHT -> "right"
            KeyEvent.KEYCODE_MOVE_HOME -> "home"
            KeyEvent.KEYCODE_MOVE_END -> "end"
            KeyEvent.KEYCODE_PAGE_UP -> "pageup"
            KeyEvent.KEYCODE_PAGE_DOWN -> "pagedown"
            KeyEvent.KEYCODE_INSERT -> "insert"
            KeyEvent.KEYCODE_F1 -> "f1"
            KeyEvent.KEYCODE_F2 -> "f2"
            KeyEvent.KEYCODE_F3 -> "f3"
            KeyEvent.KEYCODE_F4 -> "f4"
            KeyEvent.KEYCODE_F5 -> "f5"
            KeyEvent.KEYCODE_F6 -> "f6"
            KeyEvent.KEYCODE_F7 -> "f7"
            KeyEvent.KEYCODE_F8 -> "f8"
            KeyEvent.KEYCODE_F9 -> "f9"
            KeyEvent.KEYCODE_F10 -> "f10"
            KeyEvent.KEYCODE_F11 -> "f11"
            KeyEvent.KEYCODE_F12 -> "f12"
            else -> null
        }
    }
}
