import Foundation
import GameController

/// One detachable physical gamepad, with edge-triggered actions and held movement.
/// A UIKit/SwiftUI owner starts polling only while its play screen is visible.
@MainActor
final class GameControllerInput {
    enum Key: CaseIterable, Hashable {
        case left, right, jump, interact, fire, swap, pause
    }

    var onKey: ((Key, Bool) -> Void)?
    var onConnection: ((Bool) -> Void)?
    private var timer: Timer?
    private weak var controller: GCController?
    private var observed = Set<Key>()
    private var delivered = Set<Key>()
    private(set) var isConnected = false

    static var hasExtendedGamepad: Bool { GCController.controllers().contains { $0.extendedGamepad != nil } }

    func start() {
        guard timer == nil else { return }
        let next = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.poll() }
        }
        timer = next
        RunLoop.main.add(next, forMode: .common)
        poll()
    }

    /// Release every action when leaving play, pausing, or dropping a controller.
    func stop() {
        timer?.invalidate()
        timer = nil
        releaseActions()
        observed.removeAll()
        controller = nil
        isConnected = false
    }

    /// Prevent a held button from becoming a new tap after a menu or checkpoint.
    func discardHeldInput() {
        releaseActions()
        if let pad = controller?.extendedGamepad { observed = keys(pad) }
    }

    private func releaseActions() {
        let released = delivered
        delivered.removeAll()
        for key in Key.allCases where released.contains(key) { onKey?(key, false) }
    }

    private func poll() {
        guard timer != nil else { return }
        let candidates = GCController.controllers().filter { $0.extendedGamepad != nil }
        let next = candidates.first(where: { $0 === controller }) ?? candidates.first
        if next !== controller {
            releaseActions()
            observed.removeAll()
            controller = next
            if let pad = next?.extendedGamepad { observed = keys(pad) }
            isConnected = next != nil
            onConnection?(isConnected)
            return
        }
        guard let pad = controller?.extendedGamepad else {
            // A weak controller reference can disappear between ticks.
            if isConnected {
                releaseActions()
                observed.removeAll()
                isConnected = false
                onConnection?(false)
            }
            return
        }

        let now = keys(pad)
        let released = delivered.subtracting(now)
        let pressed = now.subtracting(observed)
        observed = now
        for key in Key.allCases where released.contains(key) {
            delivered.remove(key)
            onKey?(key, false)
        }
        for key in Key.allCases where pressed.contains(key) {
            // Never synthesize an action from a stale event after screen dismissal.
            guard timer != nil else { return }
            delivered.insert(key)
            onKey?(key, true)
        }
    }

    private func keys(_ pad: GCExtendedGamepad) -> Set<Key> {
        // Most intentional axis wins. Hysteresis avoids jitter around the threshold.
        let dpad = pad.dpad.xAxis.value
        let stick = pad.leftThumbstick.xAxis.value
        let x = abs(dpad) >= abs(stick) ? dpad : stick
        var result = Set<Key>()
        if x < (observed.contains(.left) ? -0.23 : -0.38) { result.insert(.left) }
        if x > (observed.contains(.right) ? 0.23 : 0.38) { result.insert(.right) }
        if pad.buttonA.isPressed { result.insert(.jump) }
        if pad.buttonB.isPressed { result.insert(.interact) }
        if pad.buttonX.isPressed { result.insert(.fire) }
        if pad.buttonY.isPressed { result.insert(.swap) }
        // A shoulder alternative works even when the OS reserves Menu/Back.
        if pad.buttonMenu.isPressed || pad.leftShoulder.isPressed { result.insert(.pause) }
        return result
    }
}
