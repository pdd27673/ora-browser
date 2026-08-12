#!/bin/bash
# Drives the real app through the Arc-parity surface (⌘T launcher, split chords,
# sidebar layout), then exports one screenshot per step to /tmp/ora-shots so the
# result can be looked at rather than inferred.
#
# Ad-hoc signing is used because the app's Developer ID provisioning profile is
# not available on every machine; the UI-test runner refuses to launch unsigned.
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

RESULT_BUNDLE=/tmp/ora-xcresult
SHOTS_DIR=/tmp/ora-shots

rm -rf "$RESULT_BUNDLE" "$SHOTS_DIR"
mkdir -p "$SHOTS_DIR"

echo "Running walkthrough (the app will take over the screen for ~30s)..."
xcodebuild test \
  -scheme ora-uitests \
  -destination "platform=macOS" \
  -only-testing:oraUITests/SmokeWalkthroughUITests \
  -resultBundlePath "$RESULT_BUNDLE" \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGN_STYLE=Manual \
  PROVISIONING_PROFILE_SPECIFIER="" \
  DEVELOPMENT_TEAM="" \
  CODE_SIGN_ENTITLEMENTS="" \
  ENABLE_HARDENED_RUNTIME=NO \
  "$@" | xcbeautify

echo "Exporting screenshots..."
xcrun xcresulttool export attachments \
  --path "$RESULT_BUNDLE" \
  --output-path "$SHOTS_DIR" \
  --test-id "SmokeWalkthroughUITests/testWalkthroughLauncherSplitAndSidebar()" >/dev/null

# Attachments export under UUID filenames; rename them back to the step names.
python3 - "$SHOTS_DIR" <<'PY'
import json, os, shutil, sys
shots = sys.argv[1]
manifest = os.path.join(shots, "manifest.json")
for entry in json.load(open(manifest)):
    for attachment in entry.get("attachments", []):
        readable = (attachment.get("suggestedHumanReadableName") or "").split("_")[0]
        source = attachment.get("exportedFileName")
        if readable and source:
            path = os.path.join(shots, source)
            if os.path.exists(path):
                shutil.copy(path, os.path.join(shots, readable + ".png"))
PY

echo "Screenshots in $SHOTS_DIR:"
ls "$SHOTS_DIR"/[0-9]*.png | sort
