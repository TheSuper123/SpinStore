#!/bin/bash
# Signs the SideStore-free build with your own Apple Developer certificate so that
# iOS can install it straight from the GitHub release (itms-services).
#
# usage: sign_direct.sh <unsigned.ipa> <signed.ipa> <profile.plist> <identity> [profile.mobileprovision]
set -euo pipefail

input=$1 output=$2 profile=$3 identity=$4 mobileprovision=${5:-}
plist=/usr/libexec/PlistBuddy
work=$(mktemp -d)
unzip -q "$input" -d "$work"
app=$(echo "$work"/Payload/*.app)

team=$($plist -c 'Print :TeamIdentifier:0' "$profile")
allowed=$($plist -c 'Print :Entitlements:application-identifier' "$profile")
if [[ $allowed != "$team.*" ]]; then
  echo "::error::The provisioning profile must use the wildcard App ID (*), this one is for $allowed"
  exit 1
fi
if [[ $($plist -c 'Print :Entitlements:get-task-allow' "$profile") != true ]]; then
  echo "::error::Use an iOS App Development profile. Ad Hoc and enterprise profiles cannot run apps inside SpinStore."
  exit 1
fi

# These two need an app group, which a wildcard profile cannot grant.
rm -rf "$app"/PlugIns/ShareExtension.appex "$app"/PlugIns/LaunchAppExtension.appex
find "$work" -name _CodeSignature -type d -prune -exec rm -rf {} +

entitlements() { # <bundle id> <file>
  plutil -extract Entitlements xml1 -o "$2" "$profile"
  $plist -c "Set :application-identifier $team.$1" "$2"
  $plist -c 'Delete :keychain-access-groups' "$2" 2>/dev/null || true
  $plist -c 'Add :keychain-access-groups array' "$2"
  $plist -c "Add :keychain-access-groups: string $team.$1" "$2"
  $plist -c "Add :keychain-access-groups: string $team.com.kdt.livecontainer.shared" "$2"
  for i in $(seq 1 127); do
    $plist -c "Add :keychain-access-groups: string $team.com.kdt.livecontainer.shared.$i" "$2"
  done
}

sign_bundle() { # <app or appex>
  local id
  id=$($plist -c 'Print :CFBundleIdentifier' "$1/Info.plist")
  if [[ -n $mobileprovision ]]; then cp "$mobileprovision" "$1/embedded.mobileprovision"; fi
  entitlements "$id" "$work/entitlements.plist"
  codesign -f -s "$identity" --entitlements "$work/entitlements.plist" --generate-entitlement-der "$1"
}

# Inside out: libraries, then extensions, then the app.
find "$app" -depth \( -name '*.dylib' -o -name '*.framework' \) -print0 |
  while IFS= read -r -d '' item; do codesign -f -s "$identity" "$item"; done
for appex in "$app"/PlugIns/*.appex; do
  if [[ -d $appex ]]; then sign_bundle "$appex"; fi
done
sign_bundle "$app"
codesign --verify --deep --strict "$app"

out=$(cd "$(dirname "$output")" && pwd)/$(basename "$output")
(cd "$work" && zip -qr "$out" Payload)
rm -rf "$work"
