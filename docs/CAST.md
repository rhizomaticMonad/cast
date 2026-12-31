# Cast (Blood Hex Fork)

`rhizomaticMonad/cast` is an upstream-tracking fork of `anomalyco/hex` (`blood` branch).

- `blood` mirrors `upstream/blood` untouched.
- `cast` carries Cast as an isolated island (`src/cast/`) plus minimal hooks into upstream Hex.
- Upstream auto-updates are disabled at runtime entrypoints (`CAST_FORK_DISABLE_UPSTREAM_UPDATER` in `src/updater.blood`) so official Hex beta builds never overwrite a local Cast build.

## Architecture

Cast shares Blood Hex's single binary, Accessibility grant, CoreAudio pipeline (isolated via `tap_16k` + pre-roll), `transcribe.cpp` 80 ms streaming ASR worker (with tail flush and offline fallback), dedicated Cast HUD notice state, menu bar icon, and SQLite database (`history.sqlite`).

- `src/cast/matcher.blood` — pure cohort-collapse app/window matcher parsing 5-column `hex_mac_cast_list_targets` TSV (`wid\tpid\tbundle_id\tapp_name\ttitle`).
- `src/cast/focus.blood` — focus duration tracker (`Summoned` default, `All Apps`, `Off`) with lid, screen sleep, system sleep, lock, session-resign, and idle backdating pause hooks (combined bitmask clamped to last input).
- `src/cast/analytics.blood` — rolling `Today | 7d | 30d | All` focus and cast analytics with period-over-period deltas (`prev_focus_ms`/`prev_casts`), start-hour live bucketing, and per-app breakdown.
- `src/cast/store.blood` — additive SQLite schema (`cast_summons`, `cast_focus_sessions`, `cast_focus_live`) and opt-in defaults (`cast_enabled = false`, `lock_immune_to_escape = false`).
- `src/cast/runtime.blood` — `ShortcutSlot.Cast` recorder + conflict detection, isolated `tap_16k` PCM buffer + pre-roll, 80 ms streaming partial consumption, stream finalize + offline fallback, dedicated HUD notice feedback, `SfxSet`/haptics/`MediaGuard`, incremental caches, 15-min DST refresh, and menu bar timer formatting.
- `src/cast/view.blood` — dedicated `Cast` sidebar tab (`WindowTab.Cast`, `Cmd+9`), capabilities-gated on non-macOS/Windows hosts, with `segmented_w()`-derived controls, 2x2 narrow KPI layout, and `clear_confirm` dismissal.
- `src/host/cast_host.blood` + `libs/hex_host/mac/cast_mac.m` — zero-Screen-Recording running-app/window target discovery (`NSWorkspace.runningApplications` + `CGWindowListCopyWindowInfo`, titles enriched only when `CGPreflightScreenCaptureAccess()` is true), off-main serial AX raise queue with 50 ms timeout and unminimize, and macOS power/clamshell/idle state. Note: `NSWorkspace` observers require a running main run loop; lock, lid, and idle are actively polled. `_AXUIElementGetWindow` is private SPI used solely to correlate AX windows with `CGWindowID`.
- `libs/hex_host/windows/{capture_win.c,hotkey_win.c}` + `libs/hex_host/win_runtime.blood` — Windows `HWND` raising, `EnumWindows` 5-column target discovery, and `GetLastInputInfo` + session lock/suspend mask.
- `libs/hex_host/linux_stubs.blood` — honest stubs gated behind `host_cast_supported()`.
- `libs/hex_host/mac/tests/cast_host_tests.m` — ASan/UBSan native host tests for `cast_mac.m`.

## SQLite Storage

Additive tables in Hex's existing `history.sqlite` (ignored cleanly by upstream Hex):

- `cast_summons`: timestamp, local day (`YYYYMMDD`), app name, bundle ID, spoken text, mid-word flag, elapsed ms.
- `cast_focus_sessions`: start/end timestamps, active duration ms, local day, app name, bundle ID, `via_cast`, end reason.
- `cast_focus_live`: single-row checkpoint for crash recovery of an active focus session.

Settings keys in `settings`: `cast_enabled` (default `false`), `cast_hotkey` (default `custom:lopt`), `cast_focus_scope` (default `0` / Summoned), `cast_idle_sec` (default `300`), `cast_show_menu_timer` (default `true`), `lock_immune_to_escape` (default `false`).

## Minimal Upstream Hook Map

- `src/hotkey/escape.blood`, `src/hotkey/matcher.blood`, `src/hotkey/extra.blood` — locked hands-free recording stays immune to stray trigger-modifier chords and optional Escape (`lock_immune_to_escape`, default `false` to preserve upstream Escape-to-cancel).
- `src/updater.blood`, `src/updater_actions.blood`, `src/host/updater_host.blood` — runtime guard disabling upstream self-updates while leaving `updater_tests.blood` untouched.
- `src/history.blood` — single call to `cast_init_schema(mut db)?`.
- `libs/hex_host/host.blood`, `libs/hex_host/mac/hex_host.h`, `libs/hex_host/linux_stubs.blood`, `libs/hex_host/win_runtime.blood` — `cast_raise_window`, `cast_power_state`, and `cast_list_targets` on `PasteHost`, plus swallow slot `c15` (`HK_SWALLOW_MAX = 16`).
- `src/live/{hotkeys,hotkey_filters,app,dispatch,actions,status,companion,ctl_cmds}.blood`, `src/model/download_actions.blood`, `src/hud/notice.blood`, `src/labs/actions.blood` — thin delegation hooks into `src/cast/runtime.blood` plus idle-swap protection and dedicated Cast HUD override.
- `src/companion/{view,input}.blood`, `src/settings/{registry,view,extra_view}.blood`, `src/ui_polish_actions.blood`, `src/find_popover.blood`, `src/shortcuts_view.blood`, `src/status_menu.blood`, `src/ctl_proto.blood`, `src/local_api.blood`, `src/main.blood` — `WindowTab.Cast` (`Cmd+9`, `--cast-view`, `"cast"`), `ShortcutSlot.Cast`, registry/CLI/Find/Shortcuts/menu bar/Local API parity.

## Syncing With `upstream/blood`

```sh
git checkout blood && git pull --ff-only upstream blood && git push origin blood
git checkout cast && git rebase upstream/blood
git log upstream/blood..HEAD --oneline
```
