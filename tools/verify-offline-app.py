"""Guard the ad-free release against accidentally packaging the dormant ad paths."""
import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
with (app / "Info.plist").open("rb") as handle:
    info = plistlib.load(handle)
with (app / "PrivacyInfo.xcprivacy").open("rb") as handle:
    privacy = plistlib.load(handle)
binary = (app / info["CFBundleExecutable"]).read_bytes()
markers = (b"GameBreakAdHost", b"AutomaticBreakAds", b"SecondChanceProvider",
           b"SecondChancePolicy", b"GADMobileAds", b"UnityAds", b"Kidoz")
violations = [marker.decode("ascii") for marker in markers if marker in binary]
violations += [p.name for p in app.rglob("*.framework")
               if not p.name.startswith("Swift")]
violations += [key for key in ("GADApplicationIdentifier", "SKAdNetworkItems",
                              "NSUserTrackingUsageDescription") if key in info]
if privacy.get("NSPrivacyTracking") or privacy.get("NSPrivacyTrackingDomains"):
    violations.append("tracking in privacy manifest")
if privacy.get("NSPrivacyCollectedDataTypes"):
    violations.append("data collection in privacy manifest")
if violations:
    sys.exit("Unexpected release components: " + ", ".join(violations))
print("Offline package guard passed (known ad/reward markers and privacy manifest).")
