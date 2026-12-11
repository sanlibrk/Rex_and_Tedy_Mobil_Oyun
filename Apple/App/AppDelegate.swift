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
            case "tutorial", "chase", "shutter", "chapter":
                if let replay = GameCapture.replay,
                   let world = StoryWorld(rawValue: replay.world),
                   let stage = StoryCampaign.stage(.init(world: world, number: replay.chapter)),
                   stage.rooms.indices.contains(replay.roomIndex) {
                    let game = AdventureViewController(stage: stage, progressStore: StoryProgressStore(), ads: ads)
                    game.prepareCapture(replay)
                    window.rootViewController = PlayModeContainer(game: game)
                } else {
                    GameCapture.mark("invalid-fixture")
                }
            case "selection":
                window.rootViewController = StorySelectionViewController(ads: ads)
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
    struct Replay: Decodable {
        let world: Int
        let chapter: Int
        let roomIndex: Int
        let controls: [[Int]]
        let roomControls: [[[Int]]]?
    }

    struct EndlessReplay: Decodable {
        let seed: UInt64
        let jumps: [Int]
    }

    private static var payload: Data? {
        ProcessInfo.processInfo.environment["REX_CAPTURE_ROUTE"].map { Data($0.utf8) }
    }

    static let replay: Replay? = payload.flatMap { try? JSONDecoder().decode(Replay.self, from: $0) }
    static let endlessReplay: EndlessReplay? = payload.flatMap { try? JSONDecoder().decode(EndlessReplay.self, from: $0) }

    static var clip: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: "--rex-capture"), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    static func mark(_ result: String) {
        guard let clip,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let path = documents.appendingPathComponent("rex-capture-\(clip).txt")
        try? result.write(to: path, atomically: true, encoding: .utf8)
    }
}
#endif
