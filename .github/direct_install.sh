#!/bin/bash
# With the signing secrets set: produces SpinStore-signed.ipa and manifest.plist.
# Without them: rehearses the signing script with an ad-hoc identity, so it stays tested.
set -euo pipefail
tag=$1
tmp=$(mktemp -d)

if [[ -z ${P12_BASE64:-} || -z ${PROFILE_BASE64:-} ]]; then
  cat > "$tmp/profile.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>TeamIdentifier</key><array><string>AAAAA11111</string></array>
  <key>Entitlements</key><dict>
    <key>application-identifier</key><string>AAAAA11111.*</string>
    <key>com.apple.developer.team-identifier</key><string>AAAAA11111</string>
    <key>get-task-allow</key><true/>
    <key>keychain-access-groups</key><array><string>AAAAA11111.*</string></array>
  </dict>
</dict></plist>
P
  bash .github/sign_direct.sh LiveContainer.ipa "$tmp/rehearsal.ipa" "$tmp/profile.plist" -
  echo "::notice::Signing secrets are not set, so no directly installable IPA was published. See README."
  exit 0
fi

echo "$P12_BASE64" | base64 -D > "$tmp/cert.p12"
echo "$PROFILE_BASE64" | base64 -D > "$tmp/app.mobileprovision"
security cms -D -i "$tmp/app.mobileprovision" > "$tmp/profile.plist"

keychain=$tmp/signing.keychain-db
password=$(uuidgen)
trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$tmp"' EXIT
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$tmp/cert.p12" -k "$keychain" -P "${P12_PASSWORD:-}" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" > /dev/null
security list-keychains -d user -s "$keychain" login.keychain-db
identity=$(security find-identity -v -p codesigning "$keychain" | awk '/[0-9A-F]{40}/ {print $2; exit}')
[[ -n $identity ]] || { echo "::error::No valid signing identity in the .p12"; exit 1; }

bash .github/sign_direct.sh LiveContainer.ipa SpinStore-signed.ipa "$tmp/profile.plist" "$identity" "$tmp/app.mobileprovision"

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' LiveContainer/Info.plist)
cat > manifest.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
  <key>assets</key><array><dict>
    <key>kind</key><string>software-package</string>
    <key>url</key><string>https://github.com/$GITHUB_REPOSITORY/releases/download/$tag/SpinStore-signed.ipa</string>
  </dict></array>
  <key>metadata</key><dict>
    <key>bundle-identifier</key><string>com.kdt.livecontainer</string>
    <key>bundle-version</key><string>$version</string>
    <key>kind</key><string>software</string>
    <key>title</key><string>SpinStore</string>
  </dict>
</dict></array></dict></plist>
P
plutil -lint manifest.plist
