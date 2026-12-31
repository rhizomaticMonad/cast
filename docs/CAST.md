# Cast (Blood Hex Fork)

`rhizomaticMonad/cast` is an upstream-tracking fork of `anomalyco/hex` (`blood` branch).

- `blood` mirrors `upstream/blood` untouched.
- `cast` carries Cast as an isolated island (`src/cast/`) plus minimal hooks into upstream Hex.
- Upstream auto-updates are disabled at runtime entrypoints (`CAST_FORK_DISABLE_UPSTREAM_UPDATER` in `src/updater.blood`) so official Hex beta builds never overwrite a local Cast build.

## Architecture

Cast shares Blood Hex's single binary, Accessibility grant, CoreAudio pipeline, `transcribe.cpp` 80 ms streaming ASR worker, Liquid Glass HUD notice, menu bar icon, and SQLite database (`history.sqlite`).

- `src/cast/matcher.blood` — pure cohort-collapse app/window matcher parsing `hex_mac_screen_list_windows` TSV.
- `src/cast/focus.blood` — focus duration tracker (`Summoned` default, `All Apps`, `Off`) with lid, screen sleep, system sleep, lock, session-resign, and idle backdating pause hooks.
- `src/cast/analytics.blood` — rolling `Today | 7d | 30d | All` focus and cast analytics with period-over-period deltas, hourly/daily bar buckets, and per-app breakdown.
- `src/cast/store.blood` — additive SQLite schema (`cast_summons`, `cast_focus_sessions`, `cast_focus_live`) and `cast_*` keys inside Hex's existing `settings` table.
- `src/cast/runtime.blood` — trigger handling (`Left Option` by default, PR `#4944` suppression pattern), 80 ms streaming partial consumption, HUD notice feedback, focus ticker, and menu bar timer formatting.
- `src/cast/view.blood` — dedicated `Cast` sidebar tab (`WindowTab.Cast`, `Cmd+9`).
- `src/host/cast_host.blood` + `libs/hex_host/mac/cast_mac.m` — thin `AXRaise` window-focus and macOS power/clamshell/idle shims.

## SQLite Storage

Additive tables in Hex's existing `history.sqlite` (ignored cleanly by upstream Hex):

- `cast_summons`: timestamp, local day (`YYYYMMDD`), app name, bundle ID, spoken text, mid-word flag, elapsed ms.
- `cast_focus_sessions`: start/end timestamps, active duration ms, local day, app name, bundle ID, `via_cast`, end reason.
- `cast_focus_live`: single-row checkpoint for crash recovery of an active focus session.

Settings keys in `settings`: `cast_enabled`, `cast_hotkey`, `cast_focus_scope`, `cast_idle_sec`, `cast_show_menu_timer`, `cast_lock_immune_to_escape`.

## Minimal Upstream Hook Map

- `src/hotkey/escape.blood`, `src/hotkey/matcher.blood`, `src/hotkey/extra.blood` — locked hands-free recording stays immune to stray trigger-modifier chords and optional Escape (`cast_lock_immune_to_escape`, default `true`).
- `src/updater.blood`, `src/updater_actions.blood`, `src/host/updater_host.blood` — runtime guard disabling upstream self-updates while leaving `updater_tests.blood` untouched.
- `src/history.blood` — single call to `cast_init_schema(mut db)?`.
- `libs/hex_host/host.blood`, `libs/hex_host/package.blood`, `libs/hex_host/linux_stubs.blood`, `libs/hex_host/win_runtime.blood` — `cast_raise_window` and `cast_power_state` on `PasteHost`.
- `src/live/hotkeys.blood`, `src/live/hotkey_filters.blood`, `src/live/app.blood`, `src/live/dispatch.blood`, `src/live/actions.blood`, `src/live/status.blood` — thin delegation hooks into `src/cast/runtime.blood`.
- `src/companion/view.blood`, `src/companion/input.blood`, `src/ctl_proto.blood` — `WindowTab.Cast` (`Cmd+9`, `"cast"`).

## Syncing With `upstream/blood`

```sh
git checkout blood && git pull --ff-only upstream blood && git push origin blood
git checkout cast && git rebase upstream/blood
git log upstream/blood..HEAD --oneline
```
