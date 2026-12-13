# SpinStore 1.0.0 (unreleased)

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
