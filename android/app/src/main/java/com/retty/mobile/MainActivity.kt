package com.retty.mobile

import android.content.res.Configuration
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.retty.mobile.model.rgbColor
import com.retty.mobile.ui.ActionMenuOverlay
import com.retty.mobile.ui.ActiveShortcutRegistry
import com.retty.mobile.ui.CompactLevel
import com.retty.mobile.ui.HostConfigDialog
import com.retty.mobile.ui.ImagePreviewDialog
import com.retty.mobile.ui.KeyboardShortcutsSheet
import com.retty.mobile.ui.PhonePanePagerScreen
import com.retty.mobile.ui.RenameDialog
import com.retty.mobile.ui.RettyViewModel
import com.retty.mobile.ui.SessionPanesBottomSheet
import com.retty.mobile.ui.SettingsBottomSheet
import com.retty.mobile.ui.SidebarPane
import com.retty.mobile.ui.TabletWorkspaceScreen
import com.retty.mobile.ui.WaitingAgentsSheet

class MainActivity : ComponentActivity() {
    private val viewModel: RettyViewModel by viewModels()
    private var wentToBackground = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val state by viewModel.ui.collectAsState()
            val theme = state.theme

            LaunchedEffect(theme.dark) {
                val controller = WindowCompat.getInsetsController(window, window.decorView)
                controller.isAppearanceLightStatusBars = !theme.dark
                controller.isAppearanceLightNavigationBars = !theme.dark
            }

            val colors = if (theme.dark) {
                darkColorScheme(
                    primary = rgbColor(theme.accent),
                    background = rgbColor(theme.workspaceBg),
                    surface = rgbColor(theme.sidebarBg),
                    onBackground = rgbColor(theme.text),
                    onSurface = rgbColor(theme.text),
                )
            } else {
                lightColorScheme(
                    primary = rgbColor(theme.accent),
                    background = rgbColor(theme.workspaceBg),
                    surface = rgbColor(theme.sidebarBg),
                    onBackground = rgbColor(theme.text),
                    onSurface = rgbColor(theme.text),
                )
            }

            MaterialTheme(colorScheme = colors) {
                RettyRootScreen(viewModel = viewModel)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        if (wentToBackground) {
            wentToBackground = false
            viewModel.onForeground()
        }
    }

    override fun onStop() {
        super.onStop()
        wentToBackground = true
        viewModel.onBackground()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        val dark = (newConfig.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        viewModel.updateSystemDark(dark)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN) {
            val uiState = viewModel.ui.value
            if (uiState.imagePreview != null && event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
                viewModel.closeImagePreview()
                return true
            }
            // When recording a shortcut or editing text inside a dialog, let the dialog handle keys
            if (uiState.imagePreview == null && !uiState.showShortcutsSheet && !uiState.showHostDialog && uiState.renameTarget == null) {
                val matched = ActiveShortcutRegistry.matchAction(event)
                if (matched != null) {
                    viewModel.runAction(matched)
                    return true
                }
                if ((event.isMetaPressed || (event.isCtrlPressed && event.isAltPressed)) &&
                    !event.isShiftPressed &&
                    event.keyCode in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9
                ) {
                    val tabIndex = event.keyCode - KeyEvent.KEYCODE_1 + 1
                    viewModel.selectTabNumber(tabIndex)
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }
}

@Composable
private fun RettyRootScreen(viewModel: RettyViewModel) {
    val state by viewModel.ui.collectAsState()
    val snackbarHost = remember { SnackbarHostState() }

    LaunchedEffect(state.toastMessage) {
        val msg = state.toastMessage ?: return@LaunchedEffect
        snackbarHost.showSnackbar(msg)
        viewModel.clearToast()
    }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        // Adaptive breakpoint:
        // < 700dp  -> 2-level phone layout (Level 1 Sessions Home <-> Level 2 swipeable Pane Pager)
        // >= 700dp -> Exact macOS 3-level tablet layout (Sidebar + Capsule Tabs + Split Panes)
        val isCompact = maxWidth < 700.dp

        Box(modifier = Modifier.fillMaxSize()) {
            // Native 0x0 WindowInsets observer so both docked and floating keyboards
            // (where ime.bottom == 0 while Type.ime() isVisible == true) are detected reliably.
            AndroidView(
                modifier = Modifier.size(0.dp),
                factory = { ctx ->
                    object : View(ctx) {
                        override fun onAttachedToWindow() {
                            super.onAttachedToWindow()
                            ViewCompat.getRootWindowInsets(this)?.let { compat ->
                                val vis = compat.isVisible(WindowInsetsCompat.Type.ime()) ||
                                    compat.getInsets(WindowInsetsCompat.Type.ime()).bottom > 0
                                viewModel.setImeVisible(vis)
                            }
                            requestApplyInsets()
                        }

                        override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
                            val compat = WindowInsetsCompat.toWindowInsetsCompat(insets, this)
                            val vis = compat.isVisible(WindowInsetsCompat.Type.ime()) ||
                                compat.getInsets(WindowInsetsCompat.Type.ime()).bottom > 0
                            viewModel.setImeVisible(vis)
                            return super.onApplyWindowInsets(insets)
                        }
                    }
                },
            )

            if (isCompact) {
                AnimatedContent(
                    targetState = state.compactLevel,
                    transitionSpec = {
                        if (targetState == CompactLevel.PANE_PAGER) {
                            (slideInHorizontally(tween(240)) { it / 3 } + fadeIn(tween(220)))
                                .togetherWith(slideOutHorizontally(tween(240)) { -it / 4 } + fadeOut(tween(180)))
                        } else {
                            (slideInHorizontally(tween(240)) { -it / 4 } + fadeIn(tween(220)))
                                .togetherWith(slideOutHorizontally(tween(240)) { it / 3 } + fadeOut(tween(180)))
                        }
                    },
                    label = "compactNavigation",
                ) { level ->
                    when (level) {
                        CompactLevel.SIDEBAR -> SidebarPane(
                            state = state,
                            viewModel = viewModel,
                            isCompact = true,
                        )
                        CompactLevel.PANE_PAGER -> PhonePanePagerScreen(
                            state = state,
                            viewModel = viewModel,
                        )
                    }
                }
            } else {
                TabletWorkspaceScreen(
                    state = state,
                    viewModel = viewModel,
                )
            }

            SnackbarHost(
                hostState = snackbarHost,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(12.dp),
            ) { data ->
                Snackbar(snackbarData = data)
            }
        }

        if (state.actionMenuOpen) {
            ActionMenuOverlay(
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.setActionMenuOpen(false) },
            )
        }

        if (state.showHostDialog) {
            HostConfigDialog(
                editing = state.editingHost,
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.closeHostDialog() },
            )
        }

        if (state.showWaitingSheet) {
            WaitingAgentsSheet(
                state = state,
                isCompact = isCompact,
                viewModel = viewModel,
                onDismiss = { viewModel.openWaitingSheet(false) },
            )
        }

        if (state.showSessionPanesSheet) {
            SessionPanesBottomSheet(
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.openSessionPanesSheet(false) },
            )
        }

        if (state.showSettingsSheet) {
            SettingsBottomSheet(
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.openSettingsSheet(false) },
            )
        }

        if (state.showShortcutsSheet) {
            KeyboardShortcutsSheet(
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.openShortcutsSheet(false) },
            )
        }

        state.renameTarget?.let { target ->
            RenameDialog(
                target = target,
                lang = state.appLanguage,
                onSubmit = { label -> viewModel.submitRename(target, label) },
                onDismiss = { viewModel.setRenameTarget(null) },
            )
        }

        state.imagePreview?.let { preview ->
            ImagePreviewDialog(
                preview = preview,
                lang = state.appLanguage,
                viewModel = viewModel,
            )
        }
    }
}
