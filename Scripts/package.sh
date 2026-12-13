#!/usr/bin/env bash
set -euo pipefail
app=${1:?Pass built AltStore.app}
out=${2:?Pass a new output directory}
test -f "$app/Info.plist"
test -f "$app/AltStore"
test -f "$app/PlugIns/SpinTunnel.appex/SpinTunnel"
test ! -e "$app/embedded.mobileprovision"
python3 - "$app" <<'PY'
import plistlib, pathlib, sys
app = pathlib.Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
if info.get("CFBundleIdentifier") != "com.marcel.spinstore" or info.get("CFBundleShortVersionString") != "1.0.0":
    sys.exit("Unexpected app identity")
if any(p.suffix in {".p12", ".p8", ".mobileprovision", ".key"} for p in app.rglob("*")):
    sys.exit("Unexpected signing material")
PY
mkdir "$out"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
cp -R "$app" "$stage/Payload/SpinStore.app"
cp CHANGELOG.md PROGRESS.md HARDWARE-TESTS.md "$out/"
(cd "$stage" && zip -qry SpinStore.ipa Payload)
mv "$stage/SpinStore.ipa" "$out/"
cd "$out"
unzip -tq SpinStore.ipa
shasum -a 256 SpinStore.ipa CHANGELOG.md PROGRESS.md HARDWARE-TESTS.md > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
