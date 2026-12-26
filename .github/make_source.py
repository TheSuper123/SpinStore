#!/usr/bin/env python3
"""Writes apps.json, the source the built-in SideStore reads SpinStore updates from."""
import datetime, json, os, plistlib, sys

ipa, tag, out = sys.argv[1:4]
repo = os.environ["GITHUB_REPOSITORY"]
with open("LiveContainer/Info.plist", "rb") as f:
    version = plistlib.load(f)["CFBundleShortVersionString"]
with open(".github/app_permissions.json") as f:
    permissions = json.load(f)
raw = f"https://raw.githubusercontent.com/{repo}/{os.environ['GITHUB_SHA']}"
icon = f"{raw}/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png"
release = {
    "version": version,
    "date": datetime.date.today().isoformat(),
    "localizedDescription": f"SpinStore {tag}",
    "downloadURL": f"https://github.com/{repo}/releases/download/{tag}/SpinStore.ipa",
    "size": os.path.getsize(ipa),
}
app = {
    "name": "SpinStore",
    "bundleIdentifier": "com.kdt.livecontainer",
    "developerName": "SpinStore (based on LiveContainer and SideStore)",
    "localizedDescription": "Run iOS apps without installing each one.",
    "iconURL": icon,
    "appPermissions": permissions,
    "versions": [release],
    "versionDate": release["date"],
    "versionDescription": release["localizedDescription"],
    **{k: release[k] for k in ("version", "downloadURL", "size")},
}
with open(out, "w") as f:
    json.dump({"name": "SpinStore", "identifier": "io.github.thesuper123.spinstore.source",
               "iconURL": icon, "apps": [app], "news": []}, f, indent=2)
