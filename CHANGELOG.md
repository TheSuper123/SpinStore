# SpinStore v1.0.0-beta.2

Unsigned experimental build. No hardware validation. Network Extension profiles required for both the app and the embedded provider. Direct Safari installation is unavailable.

- Added a native packet tunnel for local device transfers, session ownership messages and provider watchdog.
- Kept Apple TV on the LAN transport.
- Added beta release detection, notifications and SHA-256 checks.
- Added bilingual web source and distribution compatibility notes.

## SpinStore v1.0.0-beta.1

Unsigned experimental iOS build. Requires valid Apple signing. Physical iPhone, iPad and Apple TV tests are pending. Read HARDWARE-TESTS.md before installation.

- Optional Refresh All handoff to a user-configured SpinTunnel shortcut. No bundled VPN or guaranteed cleanup if iOS stops Shortcuts.
- Validate RP key pairs and read back installed profiles after local renewal.
- Retry eligible renewals on network recovery. Show embedded and device-reported expiration dates.
- Optional registration of a paired TV and its App ID. Foreground discovery on other tabs for managed renewals.
- Verify IPA provenance with GitHub artifact attestations and Scripts/verify-beta.sh.

## Previous development changes

Development builds are unsigned. No stable release has been verified.

- Based on AltStore Classic with a separate application identity, widget and device-only Keychain.
- Added SpinRefresh scheduling, retry delays, signature expiry warnings and refresh history access.
- Added optional GitHub release checks, cellular download controls and limited JSON preferences.
- Added IPA customization and experimental Apple TV discovery and pairing.
- Removed AppCenter and automatic signing certificate revocation.

## Phase 2 · experimental

- Added optional RP transport through IDevice 0.1.67 for iOS installs and profile renewal, with Classic as the default.
- Added user-selected Anisette v3, per-origin provisioning cache and HTTPS redirect rejection.
- Added Shortcuts actions for interface detection and refresh after tunnel readiness. VPN control remains external.
- Added signed tvOS IPA import with peer verification and Mach-O checks. Experimental signing and foreground renewal require a registered TV, existing App ID and no extensions.
- Added authenticated encrypted P12 export, partial refresh warnings and release notes.
- No physical device testing or stable release.
