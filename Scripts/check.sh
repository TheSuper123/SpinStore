#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v swiftc >/dev/null; then export PATH="/workspace/.swift-spin/usr/bin:$PATH"; fi
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
core=Packages/TVPairCore/Sources/TVPairCore
swiftc SpinTunnel/Loopback.swift -module-cache-path "$temp/cache" AltStore/Spin/SpinPolicy.swift "$core"/{Models,OPACK,TVOSExecutable}.swift Tests/Policy/main.swift -o "$temp/check"
"$temp/check"
for target in SpinTunnel AltStore AltStoreCore AltWidget AltServer Shared Packages; do
    git ls-files -z -- "$target/*.swift" | xargs -0 swiftc -frontend -parse
done
python3 Scripts/validate.py
