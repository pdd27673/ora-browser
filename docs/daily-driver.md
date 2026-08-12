# Running this fork as your daily browser

`scripts/xcbuild-debug.sh` builds unsigned. Entitlements are embedded by the signature, so
an unsigned build has no sandbox, no stable identity, and none of the browser entitlements —
which is why password autofill fails, sessions do not survive a rebuild, and passkeys never
prompt. `scripts/install-local.sh` signs with your own identity instead.

## Setup

```bash
cp .env.local.example .env.local
```

Fill in three values. Your identity and team come from:

```bash
security find-identity -v -p codesigning
```

The team identifier is the `OU` field of the certificate:

```bash
security find-certificate -c "Apple Development: you@example.com" -p \
  | openssl x509 -noout -subject
```

Then:

```bash
./scripts/install-local.sh
```

This builds Release, disables Sparkle, signs, installs to `/Applications/Ora.app`, and
launches it. After the first launch, quit and run:

```bash
./scripts/install-local.sh --migrate-data
```

That copies your existing profile into the sandbox container. Tabs, spaces and history come
across. Cookies and logins are keyed to the old bundle identifier and will not — expect to
sign in once.

## Why Sparkle gets disabled

`Info.plist` ships `SUFeedURL` pointing at upstream's appcast with automatic checks enabled,
and `SUPublicEDKey` is upstream's key. Left alone, Sparkle would eventually download an
upstream release and replace this fork with stock Ora. The update would validate correctly,
so nothing would look wrong until the features were gone.

The install script clears those keys in the built app before signing, so the signature
covers the edit and tracked files stay untouched.

## What does not work yet, and why

Passkeys and WebAuthn need `com.apple.developer.web-browser.public-key-credential`.
Being able to register as the system default browser needs `com.apple.developer.web-browser`.
Both are restricted: Apple grants them per Team ID on request.

Claiming either without authorisation does not fail at signing time — `codesign` accepts it.
The app fails to *launch*, with `Launchd job spawn failed` and no explanation. That is why
`ora-local.entitlements` exists and omits them.

### Requesting them

1. Enrol in the Apple Developer Program (paid). A free personal team cannot hold restricted
   entitlements.
2. Register the App ID matching your `PRODUCT_BUNDLE_IDENTIFIER` under your team.
3. File the entitlement request through Apple's developer contact form, describing the app
   as a WebKit-based browser. Approval is case by case and takes weeks; a personal fork may
   be refused.
4. If granted, the entitlements arrive attached to your App ID. Regenerate the provisioning
   profile, then point `ENTITLEMENTS` in `scripts/install-local.sh` at `ora.entitlements`
   and delete `ora-local.entitlements`.

## The security trade-off while you wait

`ora-local.entitlements` includes `com.apple.security.get-task-allow`, without which a
Development-signed app will not launch on the machine that signed it.

It also makes the app debuggable — any process running as you can attach to the browser
holding your logged-in sessions. This is the cost of an Apple Development certificate.
A Developer ID Application certificate, which comes with paid membership, does not need it;
remove the key once you have one.

## Verifying an install

```bash
codesign -d --entitlements - /Applications/Ora.app
```

Sandbox and `com.apple.security.*` entitlements should be listed, and no
`com.apple.developer.*` ones until Apple grants them.

```bash
defaults read /Applications/Ora.app/Contents/Info SUEnableAutomaticChecks
```

Should print `0`.
