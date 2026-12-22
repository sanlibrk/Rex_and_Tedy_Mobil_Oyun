"""Guard the ad-free release against accidentally packaging the dormant ad paths."""
import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
# The separated Mac Catalyst app has a macOS bundle layout.
contents = app / "Contents"
if contents.is_dir():
    metadata = contents / "Info.plist"
    manifest = contents / "Resources" / "PrivacyInfo.xcprivacy"
    binary_dir = contents / "MacOS"
else:
    metadata = app / "Info.plist"
    manifest = app / "PrivacyInfo.xcprivacy"
    binary_dir = app
with metadata.open("rb") as handle:
    info = plistlib.load(handle)
with manifest.open("rb") as handle:
    privacy = plistlib.load(handle)
binary = (binary_dir / info["CFBundleExecutable"]).read_bytes()
markers = (b"GameBreakAdHost", b"AutomaticBreakAds", b"SecondChanceProvider",
           b"SecondChancePolicy", b"GADMobileAds", b"UnityAds", b"Kidoz",
           b"REX_STOREFRONT_FIXTURES", b"RexFlowTests", b"seed-storefront-fixtures")
violations = [marker.decode("ascii") for marker in markers if marker in binary]
violations += [p.name for p in app.rglob("*.framework")
               if not p.name.startswith("Swift")]
violations += [p.name for p in app.rglob("*.xctest")]
violations += [key for key in ("GADApplicationIdentifier", "SKAdNetworkItems",
                              "NSUserTrackingUsageDescription") if key in info]
if privacy.get("NSPrivacyTracking") or privacy.get("NSPrivacyTrackingDomains"):
    violations.append("tracking in privacy manifest")
if privacy.get("NSPrivacyCollectedDataTypes"):
    violations.append("data collection in privacy manifest")
if violations:
    sys.exit("Unexpected release components: " + ", ".join(violations))
print("Offline package guard passed (known ad/reward markers and privacy manifest).")
