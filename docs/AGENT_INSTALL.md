# Installing Hex Cast with an AI agent

This runbook is for AI coding agents installing **Hex Cast** (`https://github.com/rhizomaticMonad/cast`) on a user's machine. Follow every step in order, keep existing apps intact, and never bypass macOS privacy controls.

## 1. Read-only preflight

Inspect the environment before changing anything:

```sh
uname -s -m
sw_vers
xcode-select -p
command -v git curl
ls -d "/Applications/Hex.app" "/Applications/Blood Hex.app" "/Applications/Hex Cast.app" 2>/dev/null || true
pgrep -fl "blood-hex|Hex.app/Contents/MacOS" || true
ls -la "$HOME/.blood-hex" 2>/dev/null || true
ls -la "$HOME/Library/Application Support/hex/models" 2>/dev/null || true
```

If `$HOME/.blood-hex/history.sqlite` already exists and a `blood-hex` binary is installed, read the current hotkey without modifying it:

```sh
sqlite3 "$HOME/.blood-hex/history.sqlite" "SELECT key, value FROM settings WHERE key IN ('hotkey','cast_enabled','cast_hotkey','lock_immune_to_escape');" 2>/dev/null || true
```

On macOS, this build requires **Apple silicon (`arm64`) and macOS 15+**.

## 2. Non-destructive coexistence

- **Never overwrite, move, or delete `/Applications/Hex.app`.**
- Hex Cast installs to `/Applications/Hex Cast.app` with bundle ID `com.rhizomaticmonad.hex-cast`.
- It shares `~/.blood-hex` for SQLite history/settings and reuses speech models in `~/Library/Application Support/hex/models`.
- Only one app should hold `~/.blood-hex/ctl.sock` and the global hotkey listener at a time. Opening `/Applications/Hex Cast.app` while Hex 4 beta is already running focuses the existing Hex window and exits, so always ask the user before quitting any running `Hex` or `Blood Hex` instance first. Use `./scripts/ctl.sh --socket "$HOME/.blood-hex/ctl.sock" quit` when a control socket is active.

## 3. Code signing

Check for an existing persistent code-signing identity:

```sh
security find-identity -v -p codesigning
```

- `scripts/build.sh` auto-detects `"Blood Hex Local Dev"`, `"Developer ID Application:"`, and `"Apple Development:"` in that order. Pass `BLOOD_HEX_CODESIGN_ID="<id-or-hash>"` only if you need to override the choice.
- If none exists, guide the user to create a local self-signed **Code Signing** certificate named `"Blood Hex Local Dev"` in Keychain Access (Certificate Assistant -> Create a Certificate -> Identity Type: Self Signed Root -> Certificate Type: Code Signing) so macOS keeps Microphone, Accessibility, and Input Monitoring permissions across rebuilds. Self-signed certs work cleanly with `./scripts/install-cast.sh` (`--timestamp=none` is selected automatically for non-Apple identities).
- **Never** touch `TCC.db`, run `tccutil`, or try to bypass macOS privacy prompts.

## 4. Clone, bootstrap, build, and install

```sh
git clone https://github.com/rhizomaticMonad/cast.git
cd cast
bash scripts/install-toolchain.sh
bash scripts/bootstrap.sh
./scripts/install-cast.sh
```

`scripts/install-cast.sh` skips the long dev test suite by default (pass `--test` to run it), builds `Hex Cast.app`, verifies hardened-runtime entitlements and signature, copies it to `/Applications/Hex Cast.app`, and registers it with LaunchServices.

## 5. Ask before changing hotkeys

Fresh installs default to `cast_enabled=0` and `lock_immune_to_escape=0` so existing `Option` dictation is never hijacked unexpectedly. Users can also open the **Cast** tab (`Cmd+9`), click **Enable Cast**, and click **Split Option Keys** to apply the split in the UI.

Before running the commands below, ask the user whether they want the recommended split:
- `Right Option`: dictation (`right-option-auto`)
- `Left Option`: Cast voice app/window switcher (`custom:lopt`)
- `Keep double-tap locked`: ignore `Escape` during locked hands-free dictation (`lock_immune_to_escape=1`)

If they confirm, apply them with Hex Cast stopped (or while running via `ctl.sh`):

```sh
EXE="/Applications/Hex Cast.app/Contents/MacOS/blood-hex"
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting hotkey right-option-auto
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_enabled 1
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting cast_hotkey custom:lopt
"$EXE" --db "$HOME/.blood-hex/history.sqlite" --setting lock_immune_to_escape 1
```

## 6. Launch and verify

Launch in the background without stealing focus:

```sh
open -g -a "/Applications/Hex Cast.app"
```

After a few seconds, verify the live socket, settings, permissions, and log:

```sh
./scripts/ctl.sh --socket "$HOME/.blood-hex/ctl.sock" state --json
./scripts/ctl.sh --socket "$HOME/.blood-hex/ctl.sock" settings --json
./scripts/ctl.sh --socket "$HOME/.blood-hex/ctl.sock" permissions
tail -n 30 "$HOME/.blood-hex/stderr.log"
```

If `permissions` reports `ax=false` or `listen=false`, tell the user to grant **Accessibility** and **Input Monitoring** (and **Microphone** if prompted) for **Hex Cast** in macOS System Settings -> Privacy & Security. Because `com.rhizomaticmonad.hex-cast` is a separate bundle ID, macOS treats it separately from `Hex` and `Blood Hex`.

If no speech model is installed yet, tell the user to open **General -> Speech model** in Hex Cast and download **Parakeet 0.6B**.

## 7. Clean rollback

To return to `/Applications/Hex.app` with history and models intact:

```sh
./scripts/ctl.sh --socket "$HOME/.blood-hex/ctl.sock" quit || true
rm -rf "/Applications/Hex Cast.app"
open -a "/Applications/Hex.app"
```
