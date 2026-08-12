#!/bin/bash
# Builds a signed Ora and installs it to /Applications as a daily-driver browser.
#
# Why this exists: scripts/xcbuild-debug.sh builds unsigned, and entitlements are embedded
# by the signature. An unsigned build therefore has no sandbox, no stable identity, and no
# browser entitlements — which is why password autofill fails and sessions do not survive a
# rebuild. This script signs with your own identity instead.
#
# Local identity lives in .env.local (untracked), so tracked configuration stays identical
# to upstream and rebases stay clean. See .env.local.example.
#
# Usage:
#   ./scripts/install-local.sh                install a fresh build
#   ./scripts/install-local.sh --migrate-data copy an existing profile into the sandbox
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

ENV_FILE="$PROJECT_ROOT/.env.local"
DERIVED=/tmp/ora-local-build
INSTALL_PATH="/Applications/Ora.app"
# Swap to ora.entitlements once Apple grants the passkey entitlement for this Team ID.
ENTITLEMENTS="$PROJECT_ROOT/ora/Info/ora-local.entitlements"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "error: $ENV_FILE not found. Copy .env.local.example and fill it in." >&2
  exit 1
fi

# shellcheck disable=SC1090
set -a; source "$ENV_FILE"; set +a

for required in PRODUCT_BUNDLE_IDENTIFIER DEVELOPMENT_TEAM CODE_SIGN_IDENTITY; do
  if [[ -z "${!required:-}" ]]; then
    echo "error: $required is not set in .env.local" >&2
    exit 1
  fi
done

CONTAINER="$HOME/Library/Containers/$PRODUCT_BUNDLE_IDENTIFIER/Data"

# ---------------------------------------------------------------------------
# --migrate-data: copy the pre-sandbox profile into the container.
#
# The container only exists after the signed app has launched once, so this is a separate
# step rather than part of the install. Copies, never moves: if anything goes wrong the
# original profile is still there. Tabs, spaces and history carry over; cookies and logins
# are keyed to the old bundle identifier and will not.
# ---------------------------------------------------------------------------
if [[ "${1:-}" == "--migrate-data" ]]; then
  SOURCE="$HOME/Library/Application Support/Ora"
  DESTINATION="$CONTAINER/Library/Application Support/Ora"

  if [[ ! -d "$SOURCE" ]]; then
    echo "Nothing to migrate: $SOURCE does not exist."
    exit 0
  fi
  if [[ ! -d "$CONTAINER" ]]; then
    echo "error: $CONTAINER does not exist yet." >&2
    echo "Launch the installed app once so macOS creates it, quit, then re-run this." >&2
    exit 1
  fi
  if [[ -d "$DESTINATION" ]]; then
    echo "error: $DESTINATION already exists; refusing to overwrite an existing profile." >&2
    exit 1
  fi

  mkdir -p "$(dirname "$DESTINATION")"
  cp -R "$SOURCE" "$DESTINATION"
  echo "Copied profile into the sandbox container."
  echo "The original is untouched at: $SOURCE"
  exit 0
fi

echo "==> Generating project"
xcodegen >/dev/null

echo "==> Building Release as $PRODUCT_BUNDLE_IDENTIFIER"
# Automatic signing, not manual: Xcode resolves the Apple Development identity for the
# team and supplies what a locally-run development build needs. project.yml pins
# "Developer ID Application", which this team does not have, so it is overridden here.
xcodebuild build \
  -scheme ora \
  -configuration Release \
  -destination "platform=macOS" \
  -derivedDataPath "$DERIVED" \
  -allowProvisioningUpdates \
  PRODUCT_BUNDLE_IDENTIFIER="$PRODUCT_BUNDLE_IDENTIFIER" \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  CODE_SIGN_IDENTITY="Apple Development" \
  CODE_SIGN_STYLE=Automatic \
  PROVISIONING_PROFILE_SPECIFIER="" \
  CODE_SIGN_ENTITLEMENTS="$ENTITLEMENTS" \
  | xcbeautify

APP="$DERIVED/Build/Products/Release/Ora.app"
[[ -d "$APP" ]] || { echo "error: build produced no app at $APP" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Defuse Sparkle before signing, so the signature covers the edit.
#
# Info.plist ships SUFeedURL pointing at upstream's appcast with automatic checks on, and
# SUPublicEDKey is upstream's key. Left alone, Sparkle would eventually download an
# upstream release and replace this fork with stock Ora — validly signed, so nothing would
# look wrong until the features were gone.
# ---------------------------------------------------------------------------
echo "==> Disabling Sparkle auto-update"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :SUEnableAutomaticChecks NO" "$PLIST" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Add :SUEnableAutomaticChecks bool NO" "$PLIST"
/usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$PLIST" 2>/dev/null || true

# Re-seal the outer bundle only. Xcode already signed the nested Sparkle XPC services
# correctly; re-signing just the app recomputes the seal over the edited Info.plist and
# leaves those inner signatures intact.
#
# codesign does not expand $(PRODUCT_BUNDLE_IDENTIFIER), so the entitlements need
# substituting first — otherwise Sparkle's mach-lookup exception names a service that does
# not exist and its updater cannot be reached.
#
# No --options runtime here. The hardened runtime is incompatible with
# get-task-allow, which a Development-signed app needs in order to launch at all.
echo "==> Re-signing"
EXPANDED_ENTITLEMENTS="$(mktemp -t ora-entitlements).plist"
sed "s|\$(PRODUCT_BUNDLE_IDENTIFIER)|$PRODUCT_BUNDLE_IDENTIFIER|g" \
  "$ENTITLEMENTS" > "$EXPANDED_ENTITLEMENTS"
trap 'rm -f "$EXPANDED_ENTITLEMENTS"' EXIT

codesign --force \
  --entitlements "$EXPANDED_ENTITLEMENTS" \
  --sign "$CODE_SIGN_IDENTITY" \
  "$APP"

codesign --verify --deep --strict "$APP"
echo "==> Signature verified"

if pgrep -x Ora >/dev/null; then
  echo "==> Quitting the running Ora"
  osascript -e 'quit app "Ora"' 2>/dev/null || true
  # Give it a moment to write out state before the bundle is replaced.
  for _ in $(seq 1 20); do
    pgrep -x Ora >/dev/null || break
    sleep 0.5
  done
fi

echo "==> Installing to $INSTALL_PATH"
rm -rf "$INSTALL_PATH"
cp -R "$APP" "$INSTALL_PATH"

echo "==> Entitlements on the installed app:"
codesign -d --entitlements - --xml "$INSTALL_PATH" 2>/dev/null \
  | plutil -convert xml1 -o - - \
  | grep -E "com\.apple\.(developer|security\.app-sandbox)" \
  | sed 's/^/    /' || true

open "$INSTALL_PATH"
echo
echo "Installed and launched."
echo "First signed launch? Quit, then run: $0 --migrate-data"
