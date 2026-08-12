# Daily-driver build

## Problem

The fork cannot be used as an everyday browser. Four symptoms, three causes:

| Symptom | Cause |
| --- | --- |
| Google shows "browser may not be secure" | Malformed user agent |
| Passkey / Touch ID never prompts | Missing `com.apple.developer.web-browser.public-key-credential` |
| Password autofill does not work | No stable signed identity |
| Logged out after every rebuild | Unsigned builds are unsandboxed; data path is not stable |

`scripts/xcbuild-debug.sh` builds with `CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO`.
Entitlements are embedded by the signature, so an unsigned build carries none of the ones
declared in `ora/Info/ora.entitlements`.

The user agent is set through `WKWebViewConfiguration.applicationNameForUserAgent`, which
supplies only the application-name fragment; WebKit prepends its own UA. Assigning a
complete UA string there yields a doubled, malformed value.

## Constraints

- The available signing identity is `Apple Development: pauldoho@icloud.com`. There is no
  `Developer ID Application` identity.
- `com.apple.developer.web-browser.public-key-credential` is a restricted entitlement. It
  requires paid Developer Program membership and case-by-case approval from Apple. It
  cannot be configured around, and approval is not guaranteed for a personal fork.
- The fork tracks a fast-moving upstream. Changes to tracked configuration files cause
  rebase conflicts on every sync, so local identity settings must not live in `project.yml`.

## Design

### Local settings stay untracked

`scripts/install-local.sh` reads a gitignored `.env.local` and passes build settings on the
command line, following the `load_env` pattern already used by `scripts/build.sh`:

```
PRODUCT_BUNDLE_IDENTIFIER=com.pdd27673.ora
DEVELOPMENT_TEAM=<team id>
CODE_SIGN_IDENTITY=Apple Development: pauldoho@icloud.com
```

The bundle identifier must differ from upstream's `com.orabrowser.app`: the entitlement
request needs an App ID registered to this team, and a distinct identifier lets stock Ora
remain installed alongside.

### Entitlements variant

Signing fails when the binary claims an entitlement the provisioning profile lacks.
`ora/Info/ora-local.entitlements` is `ora.entitlements` without
`com.apple.developer.web-browser.public-key-credential`. When Apple grants the entitlement,
the variant is deleted and the script points back at `ora.entitlements`.

### Sparkle

`Info.plist` ships `SUFeedURL` pointing at upstream's appcast with `SUEnableAutomaticChecks`
set to `YES`, and `SUPublicEDKey` is upstream's key. Left alone, Sparkle would eventually
replace this fork with an upstream release — validly signed, so nothing would flag it.

The install script rewrites the built app's `Info.plist` with PlistBuddy (set
`SUEnableAutomaticChecks` to `NO`, delete `SUFeedURL`) **before** codesigning, so the
signature covers the edit. Tracked files are unchanged.

### User agent

`BrowserPage` sets `webView.customUserAgent` from `BrowserPageConfiguration.userAgent`
instead of assigning it to `applicationNameForUserAgent`.

### Extensions under the sandbox

Signing enables `com.apple.security.app-sandbox`. `ExtensionManager` currently persists
extension folder paths as strings in `UserDefaults` and re-opens them at launch — which
works only because unsigned builds are unsandboxed. Under the sandbox, a stored path is not
re-openable across launches; the grant obtained from `NSOpenPanel` must be persisted as a
security-scoped bookmark and resolved with `startAccessingSecurityScopedResource()`.

Without this change, extensions stop loading the moment the app is signed.

Old path entries migrate on first launch: each path is resolved, and if it is still
reachable a bookmark replaces it.

### Install flow

`install-local.sh`: build Release → patch `Info.plist` → sign with the local identity and
`ora-local.entitlements` → replace `/Applications/Ora.app` → relaunch.

Builds are taken deliberately rather than automatically, so a bad commit does not become a
broken browser mid-morning.

### Data

Signing moves the profile into `~/Library/Containers/com.pdd27673.ora/`. The script copies —
never moves — the existing `~/Library/Application Support/Ora`. Tabs, spaces and history
carry over. Cookies and sessions are keyed to the old bundle identifier and will not; expect
to sign in once more.

## Components

| Unit | Responsibility |
| --- | --- |
| `.env.local` (untracked) | Local identity settings |
| `scripts/install-local.sh` | Build, patch, sign, install, relaunch |
| `ora/Info/ora-local.entitlements` | Entitlements minus the ungranted passkey key |
| `BrowserPage` | Applies `customUserAgent` |
| `ExtensionManager` | Bookmark-based extension persistence |

## Verification

- `codesign -d --entitlements - /Applications/Ora.app` lists sandbox and web-browser
  entitlements, and does not list the passkey entitlement.
- A UA echo page reports the Safari string with no doubled fragment.
- Google sign-in completes.
- An extension installed before a rebuild is still loaded after reinstalling.
- Relaunching after `install-local.sh` keeps the session.
- `defaults read /Applications/Ora.app/Contents/Info SUEnableAutomaticChecks` reports `NO`.

## Sequence

1. User agent fix — independent, addresses the most visible symptom.
2. Extension bookmarks — must precede signing or extensions break.
3. Entitlements variant, install script.
4. Entitlement request filed in parallel; it blocks nothing else.

## Out of scope

- Passkey support itself, pending Apple's decision.
- A self-hosted Sparkle appcast: rejected as disproportionate for a single user.
- Running a separate stable build alongside the development build: rejected in favour of
  one deliberately-updated install.
