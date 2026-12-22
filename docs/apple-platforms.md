# Apple platform compatibility
## Targets
- Existing RexAndTeddy iPhone/iPad target also declares Mac Catalyst, Apple Silicon arm64, Mac category, app sandbox, dedicated icon. macOS 12+ target. Not a separate fake screenshot-only port.
- RexAndTeddyTV is an independent tvOS 16+ target and focus-based SwiftUI menu. It reuses the actual story and endless SpriteKit scenes, offline gameplay state, localization, privacy resource and game core. Siri Remote navigates menus; gameplay requires an extended gamepad.
- Apple Vision Pro: compatible iPad version, not a native visionOS app; SpriteKit does not advertise native visionOS support. Controller required on Vision Pro due simultaneous movement/action needs. The compatible-iPad availability setting, paired controller and actual gameplay still require verification. No Apple Watch port.
- Existing eight supported languages retained; the controller instructions use their own Platform.strings table. No third-party assets; deterministic icons/shelf generated from existing in-project art.
## Manual preflight
Run `platform-preflight.yml` only when authorized. It does not use signing credentials, store upload, paid services, or automatic build triggers. The jobs independently validate Catalyst compile, tvOS compile+launch smoke, and compatible iPad compile/metadata. The tvOS launch smoke is not a full play test; inspect actual screenshot. Catalyst needs separate local or signed test launch, gamepad/keyboard and window-sizing checks. Vision needs actual compatible app launch and controller play. No platform should be advertised as verified on this basis alone.
Commands (macOS/Xcode required):
```sh
xcodebuild -project RexAndTeddy.xcodeproj -scheme RexAndTeddy -destination 'platform=macOS,arch=arm64,variant=Mac Catalyst' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project RexAndTeddy.xcodeproj -scheme RexAndTeddyTV -destination 'generic/platform=tvOS Simulator' CODE_SIGNING_ALLOWED=NO build
```
## UIKit integration required
The shared input class is polling GameController's extended profile with analog hysteresis and button edge detection, maintaining one controller through hot plugs. It sends directions as held states; actions are A jump, B interact, X fire, Y swap, Menu/L1 pause. No packet/sensor/network dependency. Add one instance to AdventureViewController and EndlessViewController, start in viewDidAppear, stop before background/disappear and clear held input on all overlay/phase transitions. Make pause call the existing PlayModeContainer's pause entry; disconnect should pause active gameplay. Story actions map to AdventureScene.Action: left/right/jump/interact/fire/swapHero; endless A jumps while running or invokes primary when ready/finished. Do not route through on-screen buttons or generate touches. Add a separate controller-held input set to AdventureScene so keyboard/touch/controller releases cannot cancel one another; union in movement calculation and preserve edge actions. Ensure modal/focus UI receives gamepad presses when not in gameplay. Localized mapping `PL("platform.controller.mapping")` is available. Until this is wired, iPad/Catalyst physical gamepad and Vision compatibility are not gameplay-ready.
## Release safety
No user data, signing material, private credentials or device UDIDs in this change. Distribution records require correct platform, separate screens and review. Preserve application bundle identifier if using universal purchase. Only the existing two iPhones are authorized for a later ad hoc candidate; no automatic Apple upload before the user's approval.
## Official references
- SpriteKit: https://developer.apple.com/documentation/spritekit
- Game controller interaction requirement: https://developer.apple.com/documentation/bundleresources/information-property-list/gcrequirescontrolleruserinteraction
- GameController discovery: https://developer.apple.com/documentation/gamecontroller/discovering-game-controllers
- App Store Connect platforms: https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms
- Mac categories: https://developer.apple.com/documentation/bundleresources/information-property-list/lsapplicationcategorytype
- tvOS brand assets: https://developer.apple.com/library/archive/documentation/Xcode/Reference/xcode_ref-Asset_Catalog_Format/BrandAssetsType.html
