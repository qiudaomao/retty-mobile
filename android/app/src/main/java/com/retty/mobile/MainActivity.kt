package com.retty.mobile

import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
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
import androidx.core.view.WindowCompat
import com.retty.mobile.model.rgbColor
import com.retty.mobile.ui.CompactLevel
import com.retty.mobile.ui.HostConfigDialog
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
            viewModel.reconnectAllOnForeground()
        }
    }

    override fun onStop() {
        super.onStop()
        wentToBackground = true
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        val dark = (newConfig.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        viewModel.updateSystemDark(dark)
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
        // < 700dp  -> 2-level phone layout (Level 1 Sidebar <-> Level 2 swipeable Pane Pager)
        // >= 700dp -> Exact macOS 3-level tablet layout (Sidebar + Capsule Tabs + Split Panes)
        val isCompact = maxWidth < 700.dp

        Box(modifier = Modifier.fillMaxSize()) {
            if (isCompact) {
                when (state.compactLevel) {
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

        if (state.showHostDialog) {
            HostConfigDialog(
                editing = state.editingHost,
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

        state.renameTarget?.let { target ->
            RenameDialog(
                target = target,
                onSubmit = { label -> viewModel.submitRename(target, label) },
                onDismiss = { viewModel.setRenameTarget(null) },
            )
        }
    }
}
