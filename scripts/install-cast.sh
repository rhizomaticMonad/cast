#!/usr/bin/env bash
# Build, persistently sign, and install Hex Cast.app into /Applications (macOS),
# or stage the release binary on Linux/Windows.
# Defaults to --fast so end-user installs skip the long dev sanitizer suite; pass --test to run it.
# Hex Cast uses bundle ID com.rhizomaticmonad.hex-cast and shares ~/.blood-hex with Blood Hex,
# while leaving any existing /Applications/Hex.app untouched.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

source "$ROOT/scripts/lib.sh"

FAST_FLAG=(--fast)
UNSIGNED=0
UNSIGNED_FLAG=()
while [ $# -gt 0 ]; do
  case "$1" in
    --fast|--skip-tests) FAST_FLAG=(--fast); shift ;;
    --test)              FAST_FLAG=(); shift ;;
    --unsigned)          UNSIGNED=1; UNSIGNED_FLAG=(--unsigned); shift ;;
    *)
      echo "usage: scripts/install-cast.sh [--fast|--skip-tests|--test] [--unsigned]" >&2
      exit 2
      ;;
  esac
done

if hex_is_windows; then
  ./scripts/build.sh --release --name "Hex Cast" --id "com.rhizomaticmonad.hex-cast" ${FAST_FLAG[@]+"${FAST_FLAG[@]}"} ${UNSIGNED_FLAG[@]+"${UNSIGNED_FLAG[@]}"}
  echo "install-cast.sh: built Hex Cast release under $ROOT/.build/"
  exit 0
fi

if [ "$(uname -s)" = "Linux" ]; then
  ./scripts/build.sh --release ${FAST_FLAG[@]+"${FAST_FLAG[@]}"}
  exec ./scripts/install.sh
fi

./scripts/build.sh --release --name "Hex Cast" --id "com.rhizomaticmonad.hex-cast" ${FAST_FLAG[@]+"${FAST_FLAG[@]}"} ${UNSIGNED_FLAG[@]+"${UNSIGNED_FLAG[@]}"}

if [ "$UNSIGNED" = "1" ]; then
  SRC_APP="$ROOT/.build/unsigned/Hex Cast.app"
else
  SRC_APP="$ROOT/.build/Hex Cast.app"
fi
DST_APP="/Applications/Hex Cast.app"

if [ ! -d "$SRC_APP" ]; then
  echo "install-cast.sh: expected release bundle at $SRC_APP" >&2
  exit 1
fi
if [ "$UNSIGNED" != "1" ]; then
  verify_entitlements "$SRC_APP"
fi

rm -rf "$DST_APP"
ditto "$SRC_APP" "$DST_APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DST_APP"
if [ "$UNSIGNED" != "1" ]; then
  codesign --verify --deep --strict "$DST_APP"
  verify_entitlements "$DST_APP"
fi
echo "install-cast.sh: installed & verified $DST_APP (bundle id: com.rhizomaticmonad.hex-cast, state: ~/.blood-hex)"
