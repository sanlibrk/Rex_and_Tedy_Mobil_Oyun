import UIKit
#if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
import RexGameCore
#endif

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = ModeSelectionViewController()
        #if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
        if let clip = GameCapture.clip {
            let ads = GameBreakAdHost()
            switch clip {
            case "story", "forest", "station":
                let world: StoryWorld = clip == "forest" ? .pillowForest : clip == "station" ? .nightStation : .toyRoom
                if let stage = StoryCampaign.stage(.init(world: world, number: 1)) {
                    let game = AdventureViewController(stage: stage, progressStore: StoryProgressStore(), ads: ads)
                    game.prepareCapture(room: clip == "story" ? 0 : stage.rooms.count - 1)
                    window.rootViewController = PlayModeContainer(game: game)
                }
            case "rex", "teddy":
                let character: RunCharacter = clip == "rex" ? .rex : .teddy
                window.rootViewController = PlayModeContainer(game: EndlessViewController(
                    character: character, store: EndlessRecordStore(), ads: ads
                ))
            default: break
            }
        }
        #endif
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}


#if REX_GAMEPLAY_CAPTURE && targetEnvironment(simulator)
/// Enabled only in the separate, unsigned Simulator footage build.
enum GameCapture {
    static var clip: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "--rex-capture"), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    static func mark(_ result: String) {
        guard let clip,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let path = documents.appendingPathComponent("rex-capture-\(clip).txt")
        try? result.write(to: path, atomically: true, encoding: .utf8)
    }
}
#endif
