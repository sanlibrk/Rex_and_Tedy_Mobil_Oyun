import SpriteKit
@preconcurrency import UIKit

/// Original presentation-only feedback in game-world coordinates. No collision,
/// timers, score, character movement or input state is altered here. The same
/// small effects layer serves all SpriteKit scenes and Apple platforms.
final class GameplayFeedback {
    enum Hero: Equatable { case rex, teddy }
    enum Motion: Equatable { case idle, run, airborne, rexCharge, teddyRoll, teddyGlide }
    enum Reward: Equatable { case crystal, ability, heart, shield }

    private let root = SKNode()
    private let effects = SKNode()
    private let shieldRing = SKShapeNode(circleOfRadius: 37)
    private let maximumEffects = 48
    private var lastPoseTime: TimeInterval?
    private var lastTrailTime: TimeInterval?
    private var landingSpring: CGFloat = 0
    private var jumpSpring: CGFloat = 0
    private var currentWidth: CGFloat = 1
    private var currentHeight: CGFloat = 1
    private var currentTilt: CGFloat = 0

    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    private var attached: Bool { root.parent != nil }

    init() {
        root.name = "gameplay-feedback"
        // The world owns the coordinates, so particles travel with scenery and
        // never appear over HUD or controls when the camera moves.
        root.zPosition = 6
        effects.name = "feedback-particles"
        root.addChild(effects)
        shieldRing.name = "active-shield"
        shieldRing.strokeColor = tint(0x9FDAF5)
        shieldRing.fillColor = .clear
        shieldRing.lineWidth = 2.4
        shieldRing.alpha = 0.75
        shieldRing.zPosition = -1
        shieldRing.isHidden = true
        // Two details show the barrier even when colour differentiation is
        // difficult. They are fixed, not spinning or flashing.
        for x in [-37.0, 37.0] {
            let facet = SKShapeNode(rectOf: CGSize(width: 6, height: 6), cornerRadius: 1)
            facet.position.x = CGFloat(x)
            facet.zRotation = .pi / 4
            facet.fillColor = tint(0xDDF5FE)
            facet.strokeColor = .clear
            shieldRing.addChild(facet)
        }
        root.addChild(shieldRing)
    }

    /// Attach once per rebuilt room/scene. A room's removeAllChildren() can
    /// detach the layer, so calling this after every build is safe.
    func attach(to world: SKNode) {
        guard root.parent !== world else { return }
        root.removeFromParent()
        clear()
        world.addChild(root)
    }

    func clear() {
        effects.removeAllChildren()
        shieldRing.isHidden = true
        lastPoseTime = nil
        lastTrailTime = nil
        landingSpring = 0
        jumpSpring = 0
        currentWidth = 1
        currentHeight = 1
        currentTilt = 0
    }

    /// Mesh-free squash/stretch around the existing foot anchor. Scale and
    /// angle never affect the deterministic core or the sprite position.
    func pose(_ sprite: SKSpriteNode, hero: Hero, motion: Motion, facing: CGFloat,
              scale: CGFloat, time: TimeInterval) {
        let sign: CGFloat = facing < 0 ? -1 : 1
        let dt = CGFloat(min(0.07, max(0, lastPoseTime.map { time - $0 } ?? (1.0 / 60))))
        lastPoseTime = time
        let lowProfile = motion == .rexCharge || motion == .teddyRoll
        if reduceMotion {
            // The low stance is meaningful collision information, not
            // decorative motion. Keep it while eliminating flourish.
            sprite.xScale = scale * sign
            sprite.yScale = scale * (lowProfile ? 0.51 : 1)
            sprite.zRotation = 0
            currentWidth = 1; currentHeight = lowProfile ? 0.51 : 1; currentTilt = 0
            landingSpring = 0; jumpSpring = 0
            return
        }

        landingSpring = max(0, landingSpring - dt * 5.4)
        jumpSpring = max(0, jumpSpring - dt * 5.9)
        let stride = CGFloat(sin(time * (hero == .rex ? 15 : 18)))
        var width: CGFloat
        var height: CGFloat
        var tilt: CGFloat
        switch motion {
        case .idle: width = 1; height = 1 + 0.012 * CGFloat(sin(time * 2.2)); tilt = 0
        case .run: width = 1.025 + stride * 0.016; height = 1 - stride * 0.025; tilt = -0.055
        case .airborne: width = 0.965; height = 1.035; tilt = 0.055
        case .rexCharge: width = 1.12; height = 0.51; tilt = -0.06
        case .teddyRoll: width = 1.04; height = 0.51; tilt = -0.03 + stride * 0.035
        case .teddyGlide: width = 1.08; height = 1.025; tilt = 0.11
        }
        if !lowProfile {
            width += landingSpring * 0.13 - jumpSpring * 0.055
            height -= landingSpring * 0.12 - jumpSpring * 0.08
        }
        let easing = min(1, dt * 18)
        currentWidth += (width - currentWidth) * easing
        // Preserve the exact low-profile height immediately, including on
        // the first frame of a roll/charge. No visual lag at a low beam.
        currentHeight = lowProfile ? 0.51 : (currentHeight < 0.75 ? height : currentHeight + (height - currentHeight) * easing)
        currentTilt += (tilt - currentTilt) * easing
        sprite.xScale = scale * currentWidth * sign
        sprite.yScale = scale * currentHeight
        sprite.zRotation = currentTilt * sign
    }

    func jump(at feet: CGPoint, hero: Hero, facing: CGFloat, airJump: Bool = false) {
        jumpSpring = 1
        let color = tint(hero == .rex ? 0xDDEDA7 : 0xD7EBFD)
        let sign: CGFloat = facing < 0 ? -1 : 1
        let count = airJump ? 5 : 4
        for i in 0..<count {
            let variation = CGFloat(i)
            let velocity = CGPoint(x: (-22 - variation * 8) * sign, y: 8 + variation * 3)
            particle(at: point(feet, x: -sign * variation * 5, y: 3),
                     offset: velocity, color: color, radius: 3 + variation * 0.35,
                     duration: 0.28 + Double(i) * 0.025, star: airJump)
        }
        if airJump { pulse(at: point(feet, y: 8), color: color, radius: 14, expansion: 2.0) }
    }

    func land(at feet: CGPoint, hero: Hero, facing: CGFloat) {
        landingSpring = 1
        let color = tint(hero == .rex ? 0xE2E7B5 : 0xF3D9AF)
        for i in 0..<6 {
            let sign: CGFloat = i % 2 == 0 ? -1 : 1
            let v = CGFloat(i / 2)
            particle(at: point(feet, x: sign * 10, y: 3),
                     offset: CGPoint(x: sign * (22 + v * 16), y: 6 + v * 3),
                     color: color, radius: 3 + v, duration: 0.27 + Double(v) * 0.04)
        }
    }

    /// Role change has a distinct mint/amber starburst for Rex and a
    /// blue/peach arc for Teddy. The actual character artwork is unchanged.
    func swap(at feet: CGPoint, hero: Hero) {
        currentWidth = 1
        currentHeight = 1
        currentTilt = 0
        jumpSpring = 0.45
        let center = point(feet, y: 29)
        let primary = tint(hero == .rex ? 0xB5E5A5 : 0xF2CB91)
        let secondary = tint(hero == .rex ? 0xF7CF78 : 0xA5D9F4)
        pulse(at: center, color: primary, radius: 20, expansion: 2)
        burst(at: center, color: secondary, radius: 4, count: 7, travel: 34, star: true)
    }

    func ability(at feet: CGPoint, hero: Hero, motion: Motion, facing: CGFloat) {
        guard motion == .rexCharge || motion == .teddyRoll || motion == .teddyGlide else { return }
        let sign: CGFloat = facing < 0 ? -1 : 1
        let color = abilityColor(hero: hero, motion: motion)
        let y: CGFloat = motion == .teddyGlide ? 24 : 8
        pulse(at: point(feet, y: y + 4), color: color, radius: 15, expansion: 2.2)
        for i in 0..<5 {
            let v = CGFloat(i)
            particle(at: point(feet, x: -sign * 8, y: y + v * 4),
                     offset: CGPoint(x: -sign * (24 + v * 9), y: 8 + v),
                     color: color, radius: 3.5, duration: 0.34, star: motion == .rexCharge)
        }
    }

    /// At most one small traillet every 80–135ms, only during an actual
    /// running or skill state. Reduced Motion disables these repeated particles.
    func trail(at feet: CGPoint, hero: Hero, motion: Motion, facing: CGFloat, time: TimeInterval) {
        guard attached, !reduceMotion, motion != .idle && motion != .airborne else { return }
        let special = motion != .run
        let interval: TimeInterval = special ? 0.085 : 0.135
        if let previous = lastTrailTime, time >= previous, time - previous < interval { return }
        lastTrailTime = time
        let sign: CGFloat = facing < 0 ? -1 : 1
        let y: CGFloat = motion == .teddyGlide ? 28 : 8
        let color = special ? abilityColor(hero: hero, motion: motion) : tint(hero == .rex ? 0xD6DDB0 : 0xEFD2AB)
        let radius: CGFloat = special ? 4.5 : 2.6
        particle(at: point(feet, x: -sign * 14, y: y),
                 offset: CGPoint(x: -sign * (special ? 34 : 22), y: special ? 7 : 4),
                 color: color, radius: radius, duration: special ? 0.30 : 0.22,
                 star: motion == .rexCharge || motion == .teddyGlide)
    }

    func pickup(at location: CGPoint, reward: Reward) {
        let color: SKColor
        switch reward {
        case .crystal: color = tint(0xFCE899)
        case .ability: color = tint(0xC6ECA7)
        case .heart: color = tint(0xFFB4AD)
        case .shield: color = tint(0x9FDAF5)
        }
        burst(at: location, color: color, radius: 3.8, count: 7, travel: 28, star: true)
        pulse(at: location, color: color, radius: reward == .crystal ? 11 : 20,
              expansion: reward == .crystal ? 1.8 : 2.0)
    }

    func shield(active: Bool, at feet: CGPoint) {
        shieldRing.isHidden = !active
        guard active else { return }
        shieldRing.position = point(feet, y: 27)
    }

    func damage(at location: CGPoint, shieldAbsorbed: Bool) {
        let color = tint(shieldAbsorbed ? 0xA9E1FC : 0xF6A39A)
        pulse(at: point(location, y: 24), color: color, radius: 26, expansion: 1.6)
        burst(at: point(location, y: 24), color: color, radius: 3.5,
              count: shieldAbsorbed ? 8 : 5, travel: 25, star: shieldAbsorbed)
    }

    /// A contrasting mint/amber ring marks a safe return, never a hit.
    func respawn(at feet: CGPoint) {
        let center = point(feet, y: 22)
        let color = tint(0xBCEFC8)
        pulse(at: center, color: color, radius: 27, expansion: 1.7)
        burst(at: center, color: tint(0xFFF1B0), radius: 3.2,
              count: 6, travel: 23, star: true)
    }

    func combo(at location: CGPoint, combo: Int) {
        guard combo > 0 else { return }
        let center = point(location, y: 33)
        let milestone = combo.isMultiple(of: 3)
        let color = tint(milestone ? 0xFFE49C : 0xBDEDF4)
        burst(at: center, color: color, radius: 3, count: milestone ? 7 : 4,
              travel: milestone ? 30 : 18, star: true)
        if milestone { pulse(at: center, color: color, radius: 20, expansion: 1.8) }
    }

    /// Non-violent toy-like impact: a small star crown and ground puff.
    func stomp(at location: CGPoint) {
        let center = point(location, y: 5)
        let color = tint(0xF7D589)
        pulse(at: center, color: color, radius: 13, expansion: 2.4)
        burst(at: center, color: color, radius: 4.0, count: 8, travel: 34, star: true)
    }

    /// Follow actual core-resolved endpoint, including shortened/blocked fire.
    /// This is never a collision check and never draws beyond the true range.
    func fireTrail(from start: CGPoint, to end: CGPoint) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length >= 1 else { return }
        let count = reduceMotion ? 2 : min(7, max(2, Int(length / 16)))
        for i in 0..<count {
            let fraction = CGFloat(i + 1) / CGFloat(count + 1)
            let location = CGPoint(x: start.x + dx * fraction, y: start.y + dy * fraction)
            let direction: CGFloat = dx < 0 ? -1 : 1
            particle(at: location, offset: CGPoint(x: direction * min(8, length * (1 - fraction)), y: 5),
                     color: tint(i.isMultiple(of: 2) ? 0xFFC379 : 0xF7E6AB),
                     radius: 2.5 + CGFloat(i % 3), duration: 0.20, star: true)
        }
        pulse(at: end, color: tint(0xFFCB84), radius: 6, expansion: 1.5)
    }

    private func abilityColor(hero: Hero, motion: Motion) -> SKColor {
        if motion == .rexCharge { return tint(0xF8CE78) }
        if motion == .teddyGlide { return tint(0xB8E7F9) }
        return tint(hero == .rex ? 0xBEE6A8 : 0xF2C79C)
    }

    private func tint(_ hex: UInt32) -> SKColor {
        SKColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private func point(_ p: CGPoint, x: CGFloat = 0, y: CGFloat = 0) -> CGPoint {
        CGPoint(x: p.x + x, y: p.y + y)
    }

    private func burst(at center: CGPoint, color: SKColor, radius: CGFloat,
                       count: Int, travel: CGFloat, star: Bool) {
        let n = reduceMotion ? min(3, count) : count
        for i in 0..<n {
            let angle = CGFloat(i) * 2 * .pi / CGFloat(n) + .pi / 8
            let offset = CGPoint(x: cos(angle) * travel, y: sin(angle) * travel)
            particle(at: center, offset: offset, color: color, radius: radius,
                     duration: 0.36 + Double(i % 2) * 0.05, star: star)
        }
    }

    private func addBounded(_ node: SKNode) {
        guard attached else { return }
        while effects.children.count >= maximumEffects {
            effects.children.first?.removeFromParent()
        }
        effects.addChild(node)
    }

    private func particle(at origin: CGPoint, offset: CGPoint, color: SKColor,
                          radius: CGFloat, duration: TimeInterval, star: Bool = false) {
        guard attached else { return }
        // Under Reduce Motion keep only a short, stationary low-opacity mark.
        // No travel, scaling, spinning or flashes.
        let reduced = reduceMotion
        let shape: SKShapeNode
        if star {
            let path = CGMutablePath()
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4 + .pi / 2
                let r = i % 2 == 0 ? radius : radius * 0.42
                let vertex = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
                if i == 0 { path.move(to: vertex) } else { path.addLine(to: vertex) }
            }
            path.closeSubpath()
            shape = SKShapeNode(path: path)
        } else {
            shape = SKShapeNode(ellipseOf: CGSize(width: radius * 2.1, height: radius * 1.45))
        }
        shape.fillColor = color
        shape.strokeColor = .clear
        shape.position = origin
        shape.alpha = reduced ? 0.55 : 0.82
        addBounded(shape)
        if reduced {
            // Several marks from a single event are spread only a little
            // spatially rather than animated across the screen.
            shape.position = point(origin, x: offset.x * 0.23, y: offset.y * 0.23)
            shape.run(.sequence([.wait(forDuration: 0.12), .fadeOut(withDuration: 0.18), .removeFromParent()]))
        } else {
            let travel = SKAction.moveBy(x: offset.x, y: offset.y, duration: duration)
            travel.timingMode = .easeOut
            shape.run(.sequence([.group([travel, .fadeOut(withDuration: duration),
                                         .scale(to: 0.58, duration: duration)]), .removeFromParent()]))
        }
    }

    private func pulse(at location: CGPoint, color: SKColor, radius: CGFloat, expansion: CGFloat) {
        guard attached else { return }
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.position = location
        ring.strokeColor = color
        ring.fillColor = .clear
        ring.lineWidth = 2.1
        ring.alpha = reduceMotion ? 0.50 : 0.72
        addBounded(ring)
        if reduceMotion {
            ring.run(.sequence([.wait(forDuration: 0.14), .fadeOut(withDuration: 0.20), .removeFromParent()]))
        } else {
            let expand = SKAction.scale(to: expansion, duration: 0.38)
            expand.timingMode = .easeOut
            ring.run(.sequence([.group([expand, .fadeOut(withDuration: 0.38)]), .removeFromParent()]))
        }
    }
}
