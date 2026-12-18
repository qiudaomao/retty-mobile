<p align="center">
  <img src="android/app/src/main/assets/retty_dino.png" width="112" height="112" alt="Retty Mobile Mascot" />
</p>

<h1 align="center">Retty Mobile</h1>

<p align="center">
  <strong>Native iOS, iPadOS &amp; Android mobile companion to <a href="https://github.com/qiudaomao/Retty">Retty</a>, powered by <code>retty-core</code>, <code>libghostty-vt</code>, and pure-Rust <code>russh</code> for <code>rex</code> and <code>herdr-core</code>.</strong>
</p>

<p align="center">
  <a href="https://testflight.apple.com/join/xPNerZht">Join iOS / iPadOS TestFlight</a> ·
  <a href="https://github.com/qiudaomao/retty-mobile/releases">Download Android APK</a> ·
  <a href="https://github.com/qiudaomao/Retty">Retty Desktop (macOS / Windows / Linux)</a>
</p>

## Download

- **iOS & iPadOS (TestFlight):** https://testflight.apple.com/join/xPNerZht
- **Android (APK with auto-updater):** [GitHub Releases](https://github.com/qiudaomao/retty-mobile/releases)

---

## Screenshots

### Tablets (Exact Desktop 3-Level Layout)

On **iPadOS** and **Android tablets**, Retty Mobile uses the same 3-level hierarchy as desktop Retty: collapsible `Hosts → Sessions` sidebar, shrinking capsule tab bar with process stacks, and tiled/floating split panes with corner icon cutouts and agent status halos.

| iPadOS | Android Tablet |
| :---: | :---: |
| ![Retty on iPad](resources/iPad.jpeg) | ![Retty on Android Tablet](resources/Android_tablet.jpeg) |

### Phones (Compact 2-Level Layout)

On **iPhone** and **Android phones**, Retty switches automatically to a native 2-level navigation flow (`Sessions Home → Swipeable Pane Pager`) with interactive session layout wireframes, translucent chrome, and a touch-first symbol & arrow-joystick keyboard accessory bar.

| Sessions Home | Terminal & Wireframe Bar | Session Panes | Appearance & iCloud Settings |
| :---: | :---: | :---: | :---: |
| ![iOS Sessions](resources/ios_sessions.png) | ![iOS Terminal](resources/ios.png) | ![iOS Session Panes](resources/ios_tabs.png) | ![iOS Settings](resources/ios_settings.png) |

---

## Key Features

- **Shared `libghostty-vt` Engine (`retty-core`)** — Hardware-rendered native terminal surfaces (CoreGraphics/CoreText on iOS/iPadOS, Canvas/Compose on Android) supporting truecolor, custom box/block glyphs, Kitty Graphics inline images, scrollback search, inertial smooth scrolling, and CJK IME input.
- **Pure-Rust `russh` Transport** — Built-in SSH client supporting password, interactive auth, multi-hop jump hosts (with per-hop passwords), Ed25519 key generation, and one-tap **Copy Key to Host & Trust** without shelling out to `ssh`.
- **Dual Backend (`rex` + `herdr-core`)** — Connect side by side over SSH, HTTPS, or Tailscale to both `rex` and `herdr-core` hosts, with working-agent pulse indicators, waiting-agent alerts, and quick resume to your last active session/tab/pane.
- **Desktop-Parity Link & Image Preview** — Tap OSC 8 hyperlinks, plain-text URLs, image URLs, inline Kitty Graphics, or remote SSH / `herdr-core` image file paths right from terminal output to open them in a pinch-zoomable full-screen viewer.
- **Touch-and-Hold Drag Layout** — Press and hold tabs or pane headers on iPad and Android tablets to reorder tabs, split left/right/top/bottom, swap panes, or move panes across tabs.
- **Mobile-First Controls** — Symbol accessory bar (`⎋`, `⇥`, `⌃`, `⌥`, 4-way drag/hold arrow joystick, `^C`, `^D`, paste, clear, hide keyboard), pinch-to-zoom font sizing, double-tap `Tab`, hardware keyboard shortcuts + Action Menu on tablets, iCloud sync (iOS/iPadOS), and 4 languages (`English`, `简体中文`, `한국어`, `日本語`).
- **Dual Android Distribution Flavors** — `github` flavor includes a built-in GitHub Releases APK auto-updater (with SHA-256 verification and private-repo token support); `play` flavor cleanly strips self-update code and `REQUEST_INSTALL_PACKAGES` for Google Play Console compliance.

---

## Project Layout

```text
Retty-mobile/
├── rust/retty-mobile-ffi/   # Shared C ABI (iOS) & JNI (Android) bridge over ../Retty-desktop/crates/retty-core
├── iOS/                     # SwiftUI + CoreGraphics/CoreText native app (iOS / iPadOS 16+)
├── android/                 # Jetpack Compose + Android View native app (`play` & `github` flavors)
├── resources/               # Showcase screenshots
└── scripts/                 # Cross-compile libghostty-vt, FFI bridges, TestFlight & Play/GitHub releases
```

---

## Building from Source

Both mobile apps share `crates/retty-core` from a sibling [`Retty`](https://github.com/qiudaomao/Retty) checkout (`../Retty-desktop`):

```sh
git clone https://github.com/qiudaomao/Retty.git Retty-desktop
git clone https://github.com/qiudaomao/retty-mobile.git Retty-mobile
cd Retty-mobile
```

### Android

```sh
# 1. Cross-compile libghostty-vt.a and libretty_mobile_ffi.so (16 KB page aligned)
./scripts/build-libghostty-android.sh
RUSTUP_TOOLCHAIN=nightly-2026-11-03 ./scripts/build-android-jni.sh

# 2. Build APK (github flavor with in-app updater) or Play AAB (play flavor)
cd android
./gradlew assembleGithubDebug       # or ./gradlew bundlePlayRelease
```

### iOS / iPadOS (macOS)

```sh
# 1. Build libghostty-vt and RettyCore.xcframework
./scripts/build-libghostty-ios.sh
RUSTUP_TOOLCHAIN=nightly-2026-11-03 ./scripts/build-ios-xcframework.sh

# 2. Open iOS/Retty.xcodeproj in Xcode (or archive via scripts/upload-ios-testflight.sh)
```

---

## License

Apache-2.0
