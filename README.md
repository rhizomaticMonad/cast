<img src="docs/preview/icon.png" width="92" alt="Two garnet hexagons around a red glass center">

# Cast

A fork of [Blood Hex](https://github.com/anomalyco/hex/tree/blood) (`anomalyco/hex`, `blood` branch) that combines local voice dictation with **Cast**: a mid-word voice app/window switcher and automatic focus duration tracker sharing Hex's 80 ms streaming speech engine, HUD, and local SQLite database.

<img src="docs/preview/cast.png" width="760" alt="Cast tab in Blood Hex showing settings, focus timer controls, KPIs, hourly focus chart, and per-app breakdown">

- `blood` mirrors upstream `anomalyco/hex` (`blood`) untouched.
- `cast` carries Cast as an isolated module (`src/cast/`) with minimal upstream hooks. See [docs/CAST.md](docs/CAST.md) for the architecture and hook map.
- Upstream auto-updates are disabled so official Hex beta builds never overwrite your local Cast install.

## What Cast adds

- **Mid-word voice app and window switching.** Hold your Cast shortcut (for example `Left Option`) and say an open app or window name. Cast reuses Blood Hex's local 80 ms streaming ASR (`transcribe.cpp` Parakeet / Nemotron, with tail flush and offline fallback) and raises the window the moment only one running target matches.
- **No Screen Recording permission required.** On macOS, Cast discovers running apps and open windows via `NSWorkspace.runningApplications` and `CGWindowListCopyWindowInfo`. Window titles are enriched opportunistically only when Screen Recording is already granted.
- **Automatic focus duration tracking.** Choose `Summoned` (default, starts when you summon an app with Cast), `All Apps`, or `Off`. Sessions stop and save automatically on manual app switch, lid close (without an external display), screen sleep, system sleep, screen lock, user switch, or idle (backdated to your last real input). Active sessions checkpoint to SQLite for crash recovery, with an optional compact minute timer in the menu bar.
- **Built-in Cast tab (`Cmd+9`).** Configure Cast and inspect rolling `Today | 7d | 30d | All` analytics with period-over-period deltas, hourly/daily bar charts, per-app breakdowns, and an event timeline. Also wired into Quick Find (`Cmd+K`), Keyboard Shortcuts (`Cmd+/`), the menu bar dropdown, `ctl` CLI, and the local API.
- **Hardened hands-free dictation lock.** Double-tapping a bare modifier stays locked through stray trigger-modifier chords (`Option+Left`, `Option+Shift`, `Option+Cmd`) and unlocks on a clean standalone tap release. An opt-in `Keep double-tap locked` toggle (`lock_immune_to_escape`) lets you ignore `Escape` while locked hands-free dictation is active.
- **Cross-platform shims.** Full support on macOS (Apple silicon, macOS 15+) and Windows (`HWND` raising, `EnumWindows`, `GetLastInputInfo` + lock/suspend mask). Linux honestly gates Cast UI behind platform capability checks while keeping the dictation lock improvement.

## Quick start (macOS, Apple silicon 15+)

Cast defaults to opt-in (`cast_enabled=0`, `lock_immune_to_escape=0`) so it never hijacks stock `Option` dictation on a fresh install.

### 1. Clone, bootstrap, and install

Set `BLOOD_HEX_CODESIGN_ID` to a persistent local code-signing identity (or create a `"Blood Hex Local Dev"` certificate in Keychain) so macOS keeps your Microphone, Accessibility, and Input Monitoring permissions across rebuilds.

```sh
git clone -b cast https://github.com/rhizomaticMonad/cast.git
cd cast
bash scripts/install-toolchain.sh
bash scripts/bootstrap.sh
BLOOD_HEX_CODESIGN_ID="<your-codesign-id>" ./scripts/install.sh
```

`install.sh` installs `/Applications/Blood Hex.app` (using `~/.blood-hex` for local SQLite history and settings) and leaves any separate `/Applications/Hex.app` untouched. Existing speech models in `~/Library/Application Support/hex/models` are reused automatically.

To run an isolated dev build (`~/.blood-hex-dev`) instead:

```sh
BLOOD_HEX_CODESIGN_ID="<your-codesign-id>" ./scripts/build.sh --dev --fast
./scripts/run.sh
```

### 2. Enable Cast and split your Option keys

Open the **Cast** tab (`Cmd+9`) to turn on Cast and record a shortcut, or configure the classic split (`Right Option` for dictation, `Left Option` for Cast, `Escape` ignored during locked dictation) in one go:

```sh
EXE="/Applications/Blood Hex.app/Contents/MacOS/blood-hex"
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting hotkey right-option-auto
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_enabled 1
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_hotkey custom:lopt
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting lock_immune_to_escape 1
```

If you have not installed a speech model yet, open **General → Speech model** to download **Parakeet 0.6B** (or **Cohere Transcribe 2.0**). Grant Microphone, Accessibility, and Input Monitoring when macOS prompts you.

## Everything from Blood Hex

Hold **Option** to dictate, watch the words appear, then release to paste into the focused app. Built in [Blood](https://github.com/anomalyco/blood) with native GPU rendering (Metal on macOS, D3D12 on Windows, WebGPU/Vulkan on Linux) and [transcribe.cpp](https://github.com/anomalyco/transcribe.cpp) for local speech recognition.

- **Shortcuts, appearance, and history.** Click **General → Dictation shortcut** to record any modifier or key chord. **Appearance** (`Cmd+2`) offers Standard and Blood themes, Live Words, and custom icons. **History** searches, copies, and manages retention locally in `~/.blood-hex`.
- **Meetings.** Open **Meetings…** in the menu bar to record a call and search the transcript locally. See [docs/MEETINGS.md](docs/MEETINGS.md).
- **Live Words with dual models.** Pair Parakeet for instant streaming captions with Cohere Transcribe 2.0 for the final paste.

```mermaid
flowchart LR
    A[Microphone] -->|While you speak| P[Parakeet]
    P --> L[Live Words]
    A -->|Complete recording| C[Cohere Transcribe 2.0]
    C --> T[Final text] --> F[Paste]
```

## Build on Linux and Windows

`scripts/install-toolchain.sh` downloads and SHA-256-verifies Blood `0.0.26` and the pinned `pkg/*` packages directly from [anomalyco/blood](https://github.com/anomalyco/blood).

### Linux (`x86_64` / `arm64`)

Install Clang 19+, CMake, `git`, `curl`, `unzip`, a Vulkan driver, and the Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig dev headers (see [docs/linux-and-windows.md](docs/linux-and-windows.md)):

```sh
bash scripts/install-toolchain.sh
bash scripts/bootstrap.sh
./scripts/build-transcribe.sh linux-x86_64 --install
./scripts/test.sh
./scripts/build.sh --release --fast
```

### Windows (`x86_64`)

From Git Bash with LLVM Clang (`lld-link`), Visual Studio 2022 Build Tools (`VC.Tools.x86.x64`) + Windows 10/11 SDK, CMake, and the Vulkan SDK (`VULKAN_SDK` set):

```sh
bash scripts/install-toolchain.sh
bash scripts/bootstrap.sh
./scripts/test.sh
./scripts/build.sh --release --fast
```

PowerShell wrappers (`scripts/install-toolchain.ps1`, `scripts/build.ps1`, `scripts/ctl.ps1`) forward directly to Git Bash.

## Attribution and license

Cast is built on [Blood Hex](https://github.com/anomalyco/hex/tree/blood) (`anomalyco/hex`, MIT license). This fork is released under the [MIT License](LICENSE). Third-party notices and on-demand model licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
