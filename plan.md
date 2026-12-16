# Retty Mobile Implementation Plan (Shared `retty-core` + Native iOS & Android)

## 1. Architecture & Goals

Build native **iOS/iPadOS** and **Android (phone/tablet/foldable)** Retty clients powered by a single shared Rust engine (**`retty-core`**) that retains **`libghostty-vt`**, full **`rex` + `herdr-core`** dual-backend parity, and Retty’s theme/glyph identity.

### Core Decisions
- **Shared Engine (`retty-core`, Rust + C11 + Zig):** Extracts ~22k LOC of already GPUI-free logic from `../Retty` (`state/host.rs`, `rex/*`, `herdr/*`, `vt/*`, `native/retty_vt.c`, `config.rs`, themes/glyph metadata) so Desktop and Mobile never drift.
- **Terminal Emulation (`libghostty-vt`):** Keep Ghostty’s VT parser, scrollback, search, selection, key/mouse encoder, and Kitty Graphics at the pinned commit (`native/GHOSTTY_COMMIT`: `f54340ad77814fe319d136e5e915d6a48de8dd23`). Cross-compile as static `libghostty-vt.a` linked inside `retty-core` so neither Swift nor Kotlin ever deals with raw Ghostty C ABI.
- **Native UI Shells:**
  - **iOS / iPadOS (`iOS/`):** SwiftUI + UIKit `UITextInput` + Metal (`MTKView`) / CoreText terminal renderer.
  - **Android (`android/`):** Jetpack Compose + custom `TerminalSurfaceView` (`BaseInputConnection` + hardware-accelerated Canvas/Skia renderer).
- **Responsive Layout Contract:**
  - **Compact / Phones (`< 700pt/dp`):** **2-level structure** — **Level 1** is the current Retty Sidebar (`Hosts → Sessions`); **Level 2** is a full-screen single Pane with **horizontal swipe left/right across all panes of all tabs** in the active session.
  - **Wide / Tablets (`>= 700pt/dp` — iPad, Android tablets, unfolded foldables):** **Exact same 3-level layout as macOS Retty** (collapsible Sidebar + horizontal capsule Tab Bar + tiled/floating Split Panes).

---

## 2. Repository & Workspace Structure

Keep `retty-core` in `../Retty` as a Cargo workspace shared by Desktop and Mobile, and keep mobile FFI bindings, cross-compile scripts, and native apps in `../Retty-mobile`:

```text
../Retty/
├── Cargo.toml                      # Workspace: crates/retty-core, crates/retty-desktop
├── native/
│   ├── GHOSTTY_COMMIT
│   ├── include/ghostty/
│   ├── retty_vt.c
│   └── macos_app.m                 # Desktop macOS only
├── assets/glyphs/*.png             # Single source of truth for agent/tool glyphs
└── crates/
    ├── retty-core/                 # GPUI-free engine + libghostty-vt + russh
    └── retty-desktop/              # Existing GPUI macOS/Windows/Linux app

../Retty-mobile/
├── plan.md
├── rust/
│   └── retty-mobile-ffi/           # UniFFI control/state API + flat C/JNI RenderedFrame API
├── scripts/
│   ├── build-libghostty-ios.sh     # Zig cross-compile -> aarch64-ios / simulator
│   ├── build-libghostty-android.sh # Zig + Android NDK ZIG_LIBC + 16KB page alignment
│   ├── build-ios-xcframework.sh    # Cargo + UniFFI Swift bindings -> RettyCore.xcframework
│   ├── build-android-jni.sh        # cargo-ndk + UniFFI Kotlin bindings -> jniLibs/
│   └── sync-glyphs.sh              # Copies ../Retty/assets/glyphs into iOS & Android assets
├── iOS/                            # Xcode / SwiftPM project (iPhone + iPad)
└── android/                        # Gradle / Jetpack Compose project (Phone + Tablet)
```

---

## 3. Phase 0 — Extract `retty-core` & Add Mobile-Safe SSH (`russh`)

### 3.1 Cargo Workspace Split in `../Retty`
Move GPUI-free modules into `crates/retty-core`:

| Module | Action | Notes |
| :--- | :--- | :--- |
| `src/vt/*` + `native/retty_vt.c` | Move to `retty-core` | Update `build.rs` to locate `libghostty-vt.a` for `ios` and `android` targets. |
| `src/rex/*` | Move to `retty-core` | Pure Tokio + `tokio-tungstenite` (`rustls`). |
| `src/herdr/*` | Move to `retty-core` | Pure Tokio framed JSON-RPC 2.0 + layout sync. |
| `src/state/host.rs` | Move to `retty-core` | Already 0 GPUI imports (`Backend`, `HostCommand`, `HostSnapshot`, `BlockMeta`). |
| `src/config.rs` | Move to `retty-core` | Feature-gate the 4 `gpui::Keystroke` helper methods behind `#[cfg(feature = "gpui")]`. |
| `src/ssh.rs`, `src/git.rs`, `src/shells.rs`, `src/discovery.rs` | Move to `retty-core` | Gate desktop-only local subprocess helpers (`Command::new`) behind `#[cfg(not(any(target_os = "ios", target_os = "android")))]`. |
| `src/ui/theme.rs` (data), `src/ui/glyphs.rs` (mapping), `src/ui/i18n.rs` (strings) | Split pure data into `retty-core` | Export `Theme`, `TerminalThemeSpec`, `program -> glyph_key` / accent RGB map, and EN/ZH strings without GPUI types. |
| `src/ui/*`, `src/main.rs`, `src/menu.rs`, `src/window_state.rs`, `src/updater.rs`, `src/onboarding.rs`, `src/notify.rs` | Keep in `retty-desktop` | Desktop GPUI app remains unchanged functionally. |

### 3.2 Pure-Rust In-Process SSH Transport (`russh`)
Currently `src/ssh.rs`, `src/rex/transport.rs`, and `src/herdr/client.rs` spawn OpenSSH (`tokio::process::Command::new("ssh")` + `SSH_ASKPASS` self-exec), which cannot run on iOS or standard Android.

1. Define a unified internal `SshChannelStream: AsyncRead + AsyncWrite + Send + Unpin` abstraction.
2. Add a `russh`-based implementation (`russh` + `russh-keys` / `russh-sftp` or `exec` base64 upload):
   - **Auth methods:** Ed25519 / RSA / ECDSA private keys (PEM/OpenSSH loaded from OS Keychain/Keystore in memory), key passphrase, password auth, keyboard-interactive.
   - **Multi-hop `ProxyJump`:** Chain hops via `direct-tcpip` channels over outer `russh::client::Handle` sessions (matching Retty’s `JumpHopConfig` model).
   - **Host key verification:** Callback into mobile UI for TOFU ("Trust on First Use") prompt; persist known hosts in platform secure storage.
   - **Command execution:** Open `exec` channels running `rex __internal dial-stdio` (for Rex WebSocket over stdio) and `herdr-core` framed stdio (for Herdr).
   - **Direct HTTP/HTTPS/Tailscale:** Continue using existing `tokio-tungstenite` with `rustls` (already mobile-safe; verify platform root certs via `rustls-platform-verifier` for iOS/Android).
3. **Mobile lifecycle hooks in `Backend`:**
   - `Backend::on_app_foreground()`: trigger immediate keepalive check + fast reconnect for sleeping sockets and Rex stream `resume` / Herdr re-attach.
   - `Backend::on_app_background()`: pause non-essential background probes (git polling, discovery) to preserve battery and avoid OS termination.

### 3.3 Shared Mobile Layout Helper in `retty-core`
Add deterministic helper functions in `retty-core` so iOS and Android produce identical pane ordering:
- `ordered_session_panes(snap: &HostSnapshot, session_id: &str) -> Vec<OrderedPaneRef>`:
  - Iterates `session.windows` (tabs) in tab-bar order.
  - Within each tab, walks the tiled `LayoutNode` tree in deterministic visual order (top-left → right → bottom) followed by floating layer blocks.
  - Each `OrderedPaneRef` includes: `host_id`, `session_id`, `window_id`, `window_index`, `window_title`, `block_id`, `pane_index_in_tab`, `global_pane_index`, `total_panes`.
- `encode_key_event(...)` / `encode_mouse_event(...)` / `encode_bracketed_paste(...)` exposed cleanly for native key/IME handlers.

---

## 4. Phase 1 — Cross-Compiling `libghostty-vt` & `retty-mobile-ffi`

### 4.1 Cross-Compiling `libghostty-vt`
Both scripts check out the pinned Ghostty commit from `../Retty/native/GHOSTTY_COMMIT` and match its required Zig version:

- **`scripts/build-libghostty-ios.sh`**
  - Build static libraries:
    - Device: `zig build -Demit-lib-vt=true -Demit-xcframework=false -Dtarget=aarch64-ios.16.0 -Doptimize=ReleaseFast`
    - Simulator (Apple Silicon): `-Dtarget=aarch64-ios-simulator.16.0`
    - Simulator (x86_64, optional): `-Dtarget=x86_64-ios-simulator.16.0`
  - Output to `native/ios-arm64/libghostty-vt.a` and `native/ios-sim-arm64/libghostty-vt.a`.
- **`scripts/build-libghostty-android.sh`**
  - Generate per-ABI `libc.txt` pointing `ZIG_LIBC` at the Android NDK (r27+) Bionic sysroot (`include_dir`, `sys_include_dir`, `crt_dir` at API 26+).
  - Compile `libghostty-vt.a` for `aarch64-linux-android` (`arm64-v8a`) and `x86_64-linux-android` (`x86_64`).
  - Enforce **16 KB ELF page alignment** (`-z max-page-size=16384` in Zig/Rust linker flags) for Android 15+ and Google Play compliance.
  - Link `libghostty-vt.a` + `retty_vt.c` statically into `libretty_mobile_ffi.so` via `cargo-ndk`.

### 4.2 Two-Layer FFI Design (`rust/retty-mobile-ffi`)

Use **two complementary boundaries** so app state stays ergonomic while terminal rendering stays 120fps and allocation-free:

1. **Control & Workspace State Layer (UniFFI → Swift & Kotlin):**
   - `RettyEngine` singleton managing the Tokio runtime and `Arc<Backend>`.
   - `RettyObserver` callback interface (`onSnapshotsUpdated`, `onTerminalDirty(hostId, blockId, frameGen)`, `onHostKeyVerifyPrompt`, `onToast`).
   - Methods: `getSnapshots()`, `getOrderedSessionPanes(hostId, sessionId)`, `dispatch(MobileCommand)`, `ensureTerminal(hostId, sessionId, blockId) -> TerminalHandle`, `dropTerminal(...)`, `setTheme(themeId)`, `setSshCredentials(...)`, `uploadFile(...)`, `onForeground()`, `onBackground()`.
   - `TerminalHandle` control methods: `sendText(utf8)`, `sendKey(keyName, mods, press)`, `sendPaste(text)`, `resize(cols, rows, cellW, cellH)`, `scrollLines(delta)`, `scrollToBottom()`, `startSelection(col, row)` / `updateSelection(col, row)` / `clearSelection()` / `getSelectedText()`, `search(query)` / `searchNext()` / `searchPrev()`, `openLinkAt(col, row)`.

2. **Hot Frame-Buffer Layer (Direct C ABI on iOS / Direct JNI `ByteBuffer` on Android):**
   - **Never serialize `Vec<RettyCell>` cell-by-cell through UniFFI or JSON.**
   - Expose lock-guarded frame snapshot access returning:
     - `frame_gen: u64` (skip repaint when unchanged).
     - Header struct: `cols`, `rows`, `cursor_x`, `cursor_y`, `cursor_visible`, `cursor_style`, `scrollback_rows`, `viewport_offset`, `is_alt_screen`, `mouse_tracking`, `default_fg`, `default_bg`, `cursor_rgb`, `selection`, `search_matches`.
     - Contiguous `RettyCell*` (`16 bytes/cell`: `utf8_offset`, `utf8_len`, `flags`, `fg_rgb`, `bg_rgb`) + contiguous `utf8*` buffer.
     - `RettyImagePlacement*` + on-demand Kitty BGRA8 pixel buffer lookup by `(image_id, generation)` (cached by UI as `MTLTexture` / Android `Bitmap`).

---

## 5. Phase 2 — Adaptive Layout & UX Specification

Both iOS and Android implement the **exact same responsive rules** and visual language (Retty dark/light palettes, agent/toolchain glyph badges, status dots).

### 5.1 Breakpoint Rule
- **Compact (Phone):** `width < 700pt` (iOS) / `width < 700dp` (Android) → **2-Level Navigation**.
- **Wide (Tablet / iPad / Unfolded Foldable):** `width >= 700pt` / `>= 700dp` → **Exact macOS 3-Level Layout**.
- Rotating a foldable or resizing an iPad Split View / Stage Manager window dynamically switches between Compact and Wide while preserving `(selectedHostId, selectedSessionId, selectedWindowId, focusedBlockId)`.

### 5.2 Compact / Phone Layout (2-Level)

```text
┌─────────────────────────┐          ┌─────────────────────────┐
│ Level 1: Sidebar        │          │ Level 2: Pane Pager     │
│ [Filter...] [Eye] [⚙]   │   tap    │ [<] Tab 1 · claude  2/5 │
├─────────────────────────┤ ───────► ├─────────────────────────┤
│ ▾ ● Mac Studio     [+]  │  session │                         │
│   [icons] Retty     2m  │          │   <--- swipe left/right │
│   [icons] Server    ●   │ ◄─────── │    across ALL panes of  │
│ ▾ ● Linux Box      [+]  │   back   │    ALL tabs in session  │
│   [icons] Agent     ●   │          │                         │
│                         │          ├─────────────────────────┤
│                         │          │ Esc Tab Ctrl Alt ←↓↑→ 📎│
│                         │          │   [Software Keyboard]   │
└─────────────────────────┘          └─────────────────────────┘
```

- **Level 1 (Sidebar Screen):**
  - Exact visual match to desktop `sidebar.rs`: collapsible host groups with connection dot (`online`/`connecting`/`offline`), host actions (reconnect, new session `+`), session rows with stacked agent/program icons (`assets/glyphs/`), priority status badge (`blocked`/`error`/`working`/`done`), relative time, and search/filter input.
  - Top bar shortcuts: **Waiting / Eye** modal (jump straight to any waiting/blocked agent pane across all hosts), **Git Branches** modal, **Settings** (Hosts + SSH keys, Appearance, General/Language).
  - Long-press session row → context sheet (Rename, New Tab, Close Session).
- **Level 2 (Full-Screen Swipeable Pane Pager):**
  - Horizontal pager bound to `ordered_session_panes(hostId, sessionId)`: swiping left/right smoothly transitions through **every pane of every tab** in the session (e.g. `Tab 1 Pane 1 → Tab 1 Pane 2 → Tab 2 Pane 1 → ...`).
  - Keep `current - 1`, `current`, `current + 1` terminal streams warm via `ensure_terminal(...)` so swipes feel instantaneous; drop distant terminals under memory pressure.
  - **Compact top bar:**
    - Back chevron → Level 1 Sidebar.
    - Center tappable pill: `Tab Title · Pane Title` + `2 / 5` counter + agent status dot. Tapping opens a **Session Overview Bottom Sheet** showing all Tabs and their Panes, plus quick actions: **New Tab**, **Split Pane**, **Close Pane**, **Rename**, **Find in Scrollback**, **Git Worktree Switcher**.
    - Right compact toggle: **Fit Width** vs **Desktop Width** (see §5.4).
  - **Sticky Terminal Accessory Bar (above software keyboard):**
    - `Esc`, `Tab`, sticky `Ctrl`, sticky `Alt`, `←`, `↓`, `↑`, `→`, `^C`, `Paste`, `Upload Image/File`, and `Dismiss Keyboard`.
    - Optional swipe-on-arrow-pad or long-press repeat for arrow keys.

### 5.3 Wide / Tablet Layout (Exact macOS 3-Level Parity)

Matches Retty’s macOS workspace (`sidebar.rs` + `tab_bar.rs` + `panes.rs`) pixel-for-pixel in structure:
1. **Level 1 — Collapsible Left Sidebar (`240–280pt/dp`):** Same host/session list, filter bar, sidebar collapse button (`Cmd+B` / `Ctrl+Shift+B`), pin/unpin behavior.
2. **Level 2 — Top Horizontal Capsule Tab Bar:** Capsule tabs for each `WindowView` with stacked program icons, status dot, close button, `+` New Tab button, and right-aligned toolbar (`Eye / Waiting` popover, `Git Branches` popover, `Action Menu`, `Settings`).
3. **Level 3 — Tiled & Floating Split Panes:**
   - Recursive `LayoutNode` horizontal/vertical split renderer with draggable split dividers (`ratio` updates synced to Rex / Herdr).
   - Per-pane header bar: program icon, title, clickable CWD path (copy path), Git branch/worktree badge (tap to open worktree popover), Zoom toggle, Split Right / Split Down, Close Pane.
   - Floating pane layer support (draggable/resizable cards on top of tiled splits).
   - Full hardware keyboard shortcut dispatch (iPad Magic Keyboard / Bluetooth keyboards / Android DeX) + pointer/trackpad hover & secondary-click context menus.

### 5.4 Touch Gesture Arbitration & Shared-Session Resize Policy
- **Gesture Arbitration (Level 2):**
  - **Horizontal swipe:** Switches panes in the pager (disabled automatically while in active text selection mode or when Desktop-Width horizontal pan is active; edge-start swipe or top-bar swipe still navigates).
  - **Vertical drag:** Smooth inertial scrollback via `scrollLines` (or mouse wheel escape sequences when `frame.mouse_tracking == true`).
  - **Tap:** Focuses terminal & summons keyboard; tapping a detected URL/image path opens preview/browser.
  - **Long-press:** Enters selection mode with native drag handles + floating Copy / Paste / Search menu.
  - **Pinch:** Adjusts terminal font size smoothly.
- **Shared-Session PTY Resize Policy (Crucial for Rex & Herdr):**
  - Never send `resize` while a page is mid-swipe; debounce `~200ms` after the pager settles on the active pane.
  - Provide two viewport modes:
    1. **Fit Screen (default on phone):** Reflows PTY `cols × rows` to the phone viewport and claims resize ownership.
    2. **Desktop Width (pan/zoom):** Leaves remote PTY columns untouched so desktop splits are never squeezed; renders at desktop width with smooth horizontal pan + pinch-to-zoom.

---

## 6. Phase 3 — iOS & iPadOS Implementation (`iOS/`)

- **Project Setup:** Xcode project / SwiftPM package linking `RettyCore.xcframework` + generated UniFFI Swift bindings + synced `assets/glyphs/*.png` + bundled monospace font (`JetBrains Mono` / `SF Mono` fallback).
- **Terminal Renderer (`GhosttyMetalView`):**
  - `UIViewRepresentable` wrapping an `MTKView` (`isPaused = true`, `enableSetNeedsDisplay = true` driven by `onTerminalDirty` + `CADisplayLink` only while animating/scrolling — near-zero idle battery).
  - Reads `RettyFrame` zero-copy via `UnsafeBufferPointer<RettyCell>`.
  - **CoreText + Metal Glyph Atlas:** Rasterizes monospace + CJK (`PingFang`) + Emoji glyphs on demand into an LRU `MTLTexture` atlas (`R8Unorm` for mono text + `BGRA8Unorm` for color emoji).
  - **Render Passes:** (1) Instanced background quads, (2) Kitty Graphics `layer 0/1` `MTLTexture`s, (3) Instanced glyph quads + underline/strikethrough + search/selection highlights + cursor, (4) Kitty Graphics `layer 2`.
- **Keyboard & IME (`TerminalInputView: UIView, UITextInput`):**
  - Implements full `UITextInput` marked-text lifecycle so iOS Pinyin/Japanese/Korean IME, swipe typing, and hardware keyboards work seamlessly.
  - Routes `pressesBegan` / `UIKeyCommand` (with `Cmd`/`Ctrl`/`Opt`/`Shift`) through `retty-core`’s `libghostty-vt` key encoder (preserving Kitty keyboard protocol).
  - Attaches custom `UIInputView` accessory bar (`Esc`, `Tab`, `Ctrl`, `Alt`, arrows, `^C`, paste, upload).
- **Navigation & Adaptive UI:**
  - `RootView` switches on `horizontalSizeClass` + `geometry.size.width >= 700`:
    - Compact: `NavigationStack` → `SidebarView` (Level 1) → `PhonePanePagerView` (Level 2 using `UIPageViewController` for crisp 120fps swipe + gesture delegate control).
    - Wide (iPad): `TabletWorkspaceView` mirroring macOS `WorkspaceView` (Sidebar + TabBar + recursive `SplitNodeView` + popovers + `UIKeyCommand` desktop shortcuts).
- **Platform Services:**
  - **Keychain Services** for SSH private keys, passphrases, host passwords, and TOFU host keys.
  - **`PhotosPicker` / `UIDocumentPickerViewController`** for clipboard/file uploads.
  - **ScenePhase** hooks calling `engine.onForeground()` / `engine.onBackground()`.

---

## 7. Phase 4 — Android Phone & Tablet Implementation (`android/`)

- **Project Setup:** Gradle Kotlin DSL + Jetpack Compose (Material 3 + custom Retty `Theme` tokens from `retty-core`) + `androidx.window:window` (`WindowSizeClass`) + `jniLibs/{arm64-v8a,x86_64}/libretty_mobile_ffi.so` + UniFFI Kotlin bindings + synced `assets/glyphs/*.png`.
- **Terminal Renderer (`TerminalSurfaceView`):**
  - Custom Android `View` hosted inside Compose via `AndroidView`, invalidated strictly when `frame_gen` advances.
  - Consumes `RettyFrame` via a direct JNI `ByteBuffer` (zero per-cell JNI allocations).
  - Hardware-accelerated Android `Canvas` (Skia/Vulkan) with row-level `Paint` / glyph-run caching (only re-shaping rows whose cell hash changed) + LRU `Bitmap` cache for Kitty Graphics BGRA images.
  - *(Upgrade path if needed later: swap the draw loop to `SurfaceView` + Vulkan/GLES glyph atlas without touching any Compose or FFI code.)*
- **Keyboard & IME (`BaseInputConnection`):**
  - `TerminalSurfaceView.onCreateInputConnection` returns a custom `TerminalInputConnection` supporting `setComposingText`, `commitText`, `finishComposingText`, `deleteSurroundingText`, and `sendKeyEvent` (handling Gboard, Samsung Keyboard, Sogou/CJK IMEs, and backspace-on-empty-buffer).
  - `onKeyDown` / `onKeyUp` handles Bluetooth keyboards & Android DeX modifiers (`Ctrl`, `Alt`, `Meta`) through `libghostty-vt`’s key encoder.
  - Compose `imePadding()` pins the terminal accessory bar cleanly above the soft keyboard.
- **Navigation & Adaptive UI:**
  - `RettyApp` observes `WindowSizeClass` + `BoxWithConstraints` (`maxWidth >= 700.dp`):
    - Compact (Phones / Folded): 2-level navigation (`SidebarScreen` → `PhonePanePagerScreen` backed by Compose `HorizontalPager` over `ordered_session_panes`, toggling `userScrollEnabled` during active selection or horizontal pan).
    - Expanded (Tablets / Unfolded Foldables / DeX): `TabletWorkspaceScreen` mirroring macOS `WorkspaceView` (collapsible Sidebar + capsule Tab Bar + recursive `SplitPaneTree` with `detectDragGestures` dividers + floating panes + hover/right-click mouse support).
- **Platform Services:**
  - **Android Keystore + Tink** encrypted storage for SSH private keys, passphrases, passwords, and TOFU host keys.
  - **Optional Foreground Service** (user-configurable toggle) to prevent Android from killing active SSH/Rex/Herdr connections during brief app switches; `LifecycleEventEffect(ON_START/ON_STOP)` drives `onForeground()` / `onBackground()`.
  - **Android Photo Picker & SAF `ActivityResultContracts.OpenDocument`** for file/image uploads.

---

## 8. Milestones & Verification Plan

| Milestone | Scope | Exit Criteria |
| :--- | :--- | :--- |
| **M1: `retty-core` Workspace Split** | Refactor `../Retty` into `crates/retty-core` + `crates/retty-desktop`; decouple `gpui::Keystroke` in `config.rs` and split theme/glyph data. | `cargo test --workspace` passes; desktop Retty runs identically on macOS/Windows/Linux. |
| **M2: `russh` + Mobile Cross-Compile + FFI** | Add in-process `russh` transport (keys, password, ProxyJump, TOFU); write iOS & Android `libghostty-vt` Zig scripts (with 16KB Android alignment); build `retty-mobile-ffi` (UniFFI + flat `RenderedFrame` C/JNI API). | `RettyCore.xcframework` and `libretty_mobile_ffi.so` (`arm64-v8a`, `x86_64`) compile cleanly; Rust integration test connects to live `rex` & `herdr-core` over `russh` and renders `libghostty-vt` frames. |
| **M3: Android Vertical Slice (Phone 2-Level)** | Build `android/` host config/Keystore, Level 1 Sidebar, Level 2 `HorizontalPager` across all tabs’ panes, `TerminalSurfaceView`, IME + accessory bar, Fit-Width/Desktop-Width toggle. | End-to-end usable on physical Android phone: connect to Rex + Herdr via SSH & HTTPS, swipe smoothly across panes of multiple tabs, type CJK + Ctrl/Esc/arrows, scrollback & copy/paste. |
| **M4: Android Tablet 3-Level Layout** | Add `>= 700dp` `TabletWorkspaceScreen` (exact macOS sidebar + capsule tabs + recursive split panes + floating panes + hardware keyboard shortcuts). | Matches macOS Retty layout on Android tablet / unfolded foldable emulator & device. |
| **M5: iOS / iPadOS App (Phone 2-Level + iPad 3-Level)** | Build `iOS/` SwiftUI + `GhosttyMetalView` (Metal + CoreText atlas) + `UITextInput` + Keychain + compact 2-level pager + iPad `>= 700pt` macOS 3-level layout + Magic Keyboard shortcuts. | 120fps smooth Metal terminal rendering on iPhone & iPad; parity with Android & macOS desktop. |
| **M6: Full Feature Parity & Hardening** | Kitty Graphics rendering, full-scrollback search (`Find`), Waiting (`Eye`) sheet, Git Worktree popover/sheet, image/file upload, background/foreground reconnect hardening, CI build pipelines. | All core Retty workflows verified on iPhone, iPad, Android phone, and Android tablet. |

---

## 9. Key Risks & Mitigations

1. **Android `libghostty-vt` Bionic / 16 KB ELF Alignment:** Pin Zig version in scripts, generate `ZIG_LIBC` dynamically from `ANDROID_NDK_HOME`, verify alignment via `llvm-readelf -l libretty_mobile_ffi.so | grep LOAD` in CI.
2. **Mobile IME Edge Cases (CJK composition, backspace on empty input, autocorrect interference):** Disable autocorrect/smart-punctuation on terminal input views; test explicitly with iOS Pinyin, Gboard swipe, and hardware keyboards early in M3/M5.
3. **Touch Gesture Collisions (Swipe vs. Scroll vs. Selection vs. Mouse-Tracking):** Centralize gesture priority rules (selection active > horizontal pan mode > vertical scrollback > horizontal pane pager) and keep a tappable tab/pane switcher pill in the header as a zero-ambiguity fallback.
4. **Desktop Split Disruption from Phone Resizes:** Debounce PTY resize after swipe settles and expose the 1-tap **Fit Width / Desktop Width** toggle in Level 2’s top bar.
