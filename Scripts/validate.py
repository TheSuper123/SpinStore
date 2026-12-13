"""Check the tracked iOS configuration without Apple SDKs."""
import json
import plistlib
import re
import subprocess
from pathlib import Path
from xml.etree import ElementTree

def require(condition, message):
    if not condition:
        raise SystemExit(message)

def plist(path):
    return plistlib.loads(Path(path).read_bytes())

root = "com.marcel.spinstore"
info = plist("AltStore/Info.plist")
require(info["CFBundleDisplayName"] == "SpinStore", "Wrong app display name")
require(info["BGTaskSchedulerPermittedIdentifiers"] == [root + ".refresh"], "Scheduler identifier")
require("fetch" in info["UIBackgroundModes"], "Missing background mode")
for entitlements in ["AltStore/AltStore.entitlements", "AltWidget/AltWidgetExtension.entitlements"]:
    require(plist(entitlements)["com.apple.security.application-groups"] == ["group." + root], entitlements)
project = Path("AltStore.xcodeproj/project.pbxproj").read_text()
for suffix in ["", ".widget"]:
    require(project.count(f"PRODUCT_BUNDLE_IDENTIFIER = {root}{suffix};") == 2, "Bundle ID mismatch")
require(project.count("MARKETING_VERSION = 1.0.0;") == 4, "Version mismatch")
for source in Path("AltStore/Spin").glob("*.swift"):
    require(project.count(f"/* {source.name} in Sources */") == 2, str(source))
require(Path("Pods/Manifest.lock").read_bytes() == Path("Podfile.lock").read_bytes(), "Pod lock mismatch")
require("AppCenter" not in Path("Pods/Pods.xcodeproj/project.pbxproj").read_text(), "Telemetry SDK")
for ref in ElementTree.parse("AltStore.xcworkspace/contents.xcworkspacedata").iter("FileRef"):
    require(Path(ref.attrib["location"].split(":", 1)[1]).exists(), "Missing workspace dependency")
for path in Path("AltStore").rglob("*.storyboard"):
    ElementTree.parse(path)
icon = Path("AltStore/Resources/Icons.xcassets/AppIcon.appiconset")
for image in json.loads((icon / "Contents.json").read_text())["images"]:
    require((icon / image["filename"]).is_file(), "Missing icon")
for name in subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0"):
    path = Path(name)
    require(path.suffix.lower() not in {".p12", ".p8", ".mobileprovision", ".key"}, "Signing material " + name)
    if path.suffix in {".swift", ".m", ".mm", ".plist", ".xcconfig"} and not name.startswith("Pods/"):
        data = path.read_bytes()
        require(not re.search(rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----", data), "Private key " + name)
        require(b"ALTAppleAPI.shared.revoke(" not in data, "Certificate revocation " + name)
print("Project configuration and security checks passed")
