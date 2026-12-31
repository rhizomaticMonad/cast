<img src="docs/preview/icon.png" width="92" alt="Two garnet hexagons around a red glass center">

# Hex Cast

**Blood Hex** + **Cast** in one native [Blood](https://github.com/anomalyco/blood) app: local voice dictation with a mid-word voice app/window switcher, automatic focus duration tracking, and hardened hands-free dictation lock.

Forked from [anomalyco/hex](https://github.com/anomalyco/hex/tree/blood) (`blood` branch). `blood` mirrors upstream untouched, and `cast` keeps Cast isolated in `src/cast/` with minimal hooks (see [docs/CAST.md](docs/CAST.md)). Upstream auto-updates are disabled so official Hex builds never overwrite your local install.

<img src="docs/preview/cast.png" width="760" alt="Cast tab in Hex Cast showing settings, focus timer controls, KPIs, hourly focus chart, and per-app breakdown">

## What's inside

- **Local voice dictation from Blood Hex.** Hold **Option** (or **Right Option**) to dictate with live streaming words via [transcribe.cpp](https://github.com/anomalyco/transcribe.cpp) (Metal on macOS, D3D12 on Windows, Vulkan on Linux), then release to paste locally.
- **Mid-word voice switching (Cast).** Hold your Cast shortcut (for example **Left Option**) and say an open app or window name. Cast shares Hex's 80 ms streaming speech engine and raises the target window the moment a single match remains. No Screen Recording permission required.
- **Automatic focus timer.** Track `Summoned` (default), `All Apps`, or `Off`. Sessions stop and save to local SQLite on manual app switch, lid close, screen/system sleep, screen lock, user switch, or idle (backdated to last real input), with an optional compact menu bar timer and `Today | 7d | 30d | All` stats in the **Cast** tab (`Cmd+9`).
- **Hardened hands-free lock.** Double-tap a bare modifier to lock dictation through stray modifier chords (`Option+Left`, `Option+Shift`, `Option+Cmd`), with an opt-in `Keep double-tap locked` toggle to ignore `Escape` while locked.

## Install with your AI agent

If you want an agent to handle preflight, coexistence with any existing Hex install, signing, and verification for you, paste this:

```text
Install Hex Cast from https://github.com/rhizomaticMonad/cast by following docs/AGENT_INSTALL.md.
Check for any existing /Applications/Hex.app or Blood Hex install first and never overwrite or delete it.
Inspect my current hotkey setting read-only and ask me before changing hotkeys or quitting a running Hex app.
Build and install /Applications/Hex Cast.app (com.rhizomaticmonad.hex-cast), verify ctl state and permissions, and tell me which macOS Privacy toggles to enable for Hex Cast.
```

## Manual install (macOS, Apple silicon 15+)

> **Already running Hex (Hex 4 beta)?** Quit it before opening `Hex Cast.app`. Both share `~/.blood-hex/ctl.sock`, so opening Hex Cast while Hex is running focuses the existing Hex window instead.

Cast defaults to opt-in (`cast_enabled=0`, `lock_immune_to_escape=0`) so it never hijacks stock `Option` dictation on a fresh install.

`scripts/install-cast.sh` skips the long dev test suite by default (pass `--test` to run it) and auto-detects `"Blood Hex Local Dev"`, `"Developer ID Application:"`, or `"Apple Development:"` signing identities. If you have no Apple Developer account, create a self-signed **Code Signing** certificate named `"Blood Hex Local Dev"` in Keychain Access so macOS keeps permissions across rebuilds:

```sh
git clone https://github.com/rhizomaticMonad/cast.git
cd cast
bash scripts/install-toolchain.sh
bash scripts/bootstrap.sh
./scripts/install-cast.sh
```

`scripts/install-cast.sh` installs `/Applications/Hex Cast.app` (`com.rhizomaticmonad.hex-cast`), shares `~/.blood-hex` for SQLite history/settings, reuses speech models in `~/Library/Application Support/hex/models`, and leaves `/Applications/Hex.app` untouched.

To turn on Cast in the UI, open the **Cast** tab (`Cmd+9`) and toggle **Enable Cast**. If `Option` is currently bound to dictation, click **Split Option Keys** to move dictation to `Right Option` and assign `Left Option` to Cast in one click.

Or configure the same split from the terminal (`Right Option` dictation, `Left Option` Cast, `Escape` ignored while locked):

```sh
EXE="/Applications/Hex Cast.app/Contents/MacOS/blood-hex"
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting hotkey right-option-auto
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_enabled 1
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_hotkey custom:lopt
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting lock_immune_to_escape 1
```

If no speech model is installed yet, open **General -> Speech model** and download **Parakeet 0.6B**. Grant Microphone, Accessibility, and Input Monitoring for **Hex Cast** when prompted.

For an isolated dev build (`~/.blood-hex-dev`):

```sh
BLOOD_HEX_CODESIGN_ID="<your-codesign-id>" ./scripts/build.sh --dev --fast
./scripts/run.sh
```

## Linux and Windows

`scripts/install-toolchain.sh` downloads Blood `0.0.26` and pinned packages from [anomalyco/blood](https://github.com/anomalyco/blood). See [docs/linux-and-windows.md](docs/linux-and-windows.md) for system dependencies.

- **Windows (`x86_64`, Git Bash):** full Cast support (`HWND` raising, `EnumWindows`, idle/lock/suspend mask). Run `bash scripts/install-toolchain.sh && bash scripts/bootstrap.sh && ./scripts/install-cast.sh`.
- **Linux (`x86_64` / `arm64`):** keeps the dictation lock improvement and honestly gates Cast UI behind platform capability checks. Run `bash scripts/install-toolchain.sh && bash scripts/bootstrap.sh && ./scripts/build-transcribe.sh linux-x86_64 --install && ./scripts/install-cast.sh` (use `linux-arm64` on ARM).

## Attribution and license

Built on [Blood Hex](https://github.com/anomalyco/hex/tree/blood) (`anomalyco/hex`, MIT license). Released under the [MIT License](LICENSE). Third-party and model notices are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
