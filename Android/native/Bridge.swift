import Foundation
import Dispatch
import RexGameCore

private typealias JSON = [String: Any]
private func point(_ p: Position) -> [Double] { [p.x,p.y] }
private func plat(_ p: Platform) -> [Double] { [p.x0,p.x1,p.y] }
private func string<T>(_ value:T) -> String { String(describing:value) }
private func id(_ s:StoryStage) -> Int { (s.id.world.rawValue-1)*10+s.id.number-1 }

/// Keep at most one pending live-save snapshot; a serial writer cannot let an
/// older score overwrite a newer one. Checkpoints, deaths and lifecycle
/// transitions synchronously drain the queue before the caller continues.
private final class SaveWriter: @unchecked Sendable {
    private let url:URL
    private let queue=DispatchQueue(label:"rex.android.save",qos:.utility)
    private let lock=NSLock()
    private var pending:Data?
    private var running=false
    init(url:URL) { self.url=url }
    func submit(_ data:Data,flush:Bool) {
        lock.lock()
        pending=data
        if !running {
            running=true
            queue.async { self.drain() }
        }
        lock.unlock()
        if flush { queue.sync {} }
    }
    private func drain() {
        while true {
            lock.lock()
            guard let data=pending else { running=false;lock.unlock();return }
            pending=nil
            lock.unlock()
            try? data.write(to:url,options:.atomic)
        }
    }
}

/// All simulation, room layouts, scores, hazards, progress validation and
/// character powers are evaluated by the unmodified Build 5 Swift core.
private final class Engine {
    var store: UserDefaults
    let saveURL: URL
    private let writer:SaveWriter
    var progress: StoryProgress
    var progressStore: StoryProgressStore
    var checkpointStore: ChapterCheckpointStore
    var bestStore: EndlessRecordStore
    var stage: StoryStage?
    var room = 0
    // Compute the chapter catalog/rating once. StoryStage.rooms constructs
    // authored room values on demand; per-frame recomputation is unnecessary.
    var cachedRoomCount = 0
    var cachedRules = StoryRatingRules(totalButtons:0,threeStarTimeLimit:1,twoStarTimeLimit:1)
    var staticScene:JSON=[:]
    var bankButtons = 0
    var bankEnemies = 0
    var bankTime = 0.0
    var game = Adventure()
    var hearts = ChapterHearts()
    var reserves = StoryAbilityReserve(progress: StoryProgress())
    var power = StoryPowerState()
    var fire = StoryFireState()
    var required = Set<String>()
    var endless: EndlessRun?
    var best: EndlessBestScore?
    var arrival = 0.0
    var nextCheck: ChapterCheckpoint?
    var result: StoryStageResult?
    var resumedExhausted = false
    var resumeReason: AdventureLossReason?
    var seconds = 0.0
    var serial = 0
    var events = [String]()
    var shot: StoryCombatShot?
    var heldState = 0
    var tapState = 0
    var accumulator = 0.0
    var lastSavedScore = 0

    init(path:String) {
        saveURL = URL(fileURLWithPath:path).appendingPathComponent("RexLocal.plist")
        writer = SaveWriter(url:saveURL)
        let local = UserDefaults(suiteName:"rex.android.local") ?? .standard
        local.removePersistentDomain(forName:"rex.android.local")
        if let data = try? Data(contentsOf: saveURL),
           let dict = (try? PropertyListSerialization.propertyList(from:data,format:nil)) as? [String:Any] {
            for (key,value) in dict { local.set(value,forKey:key) }
        }
        store = local
        progressStore = StoryProgressStore(storage:local)
        checkpointStore = ChapterCheckpointStore(storage:local)
        bestStore = EndlessRecordStore(defaults:local)
        progress = progressStore.load()
    }
    func save(live:Bool=false) {
        if let data = try? PropertyListSerialization.data(fromPropertyList:store.dictionaryRepresentation().filter { $0.key.hasPrefix("RexAndTeddy.") || $0.key.hasPrefix("endless.best.") },format:.binary,options:0) {
            writer.submit(data,flush:!live)
        }
    }
    func mark(_ event:String) { events.append(event); serial += 1 }
    func list() -> JSON {
        let levels = StoryCampaign.levels.map { s -> JSON in
            let saved=checkpointStore.load(for:s.id)
            return ["id":id(s),"name":s.titleKey,"world":s.id.world.rawValue,"number":s.id.number,
             "unlocked":progress.isUnlocked(s.id),"stars":progress.bestStars(for:s.id),
             "savedRoom":saved.map{$0.roomIndex+1} ?? 0,"savedHearts":saved?.remainingHearts ?? 0,
             "rooms":s.rooms.count,"bestTime":progress.bestActiveTime(for:s.id) ?? 0,
             "bestButtons":progress.mostButtons(for:s.id) ?? 0,"totalButtons":s.ratingRules.totalButtons]
        }
        let record: [JSON] = RunCharacter.allCases.map { hero in
            ["hero":hero.rawValue,"score":bestStore.best(for:hero),"date":bestStore.bestDate(for:hero)?.timeIntervalSince1970 ?? 0]
        }
        var resume = -1
        if let c = checkpointStore.latest(),let s = StoryCampaign.stage(c.stageID) { resume = id(s) }
        return ["stages":levels,"records":record,"resume":resume,"abilities":progress.earnedAbilities.map(\.rawValue).sorted()]
    }
    func configure(_ s:StoryStage,resume:Bool) {
        stage=s; endless=nil; best=nil; result=nil; nextCheck=nil; cachedRoomCount=s.rooms.count;cachedRules=s.ratingRules
        resetTotals()
        let c = resume ? checkpointStore.load(for:s.id) : nil
        resumedExhausted = c?.remainingHearts == 0
        resumeReason = c?.lossReason
        if let c, c.remainingHearts > 0 {
            room=c.roomIndex; bankButtons=c.bankedButtons; bankEnemies=c.bankedEnemies; bankTime=c.activeTime
            hearts=ChapterHearts(remaining:c.remainingHearts)
            reserves=StoryAbilityReserve(progress:progress,spent:c.spentCampaignAbilities)
        } else { room=0 }
        configureRoom()
        if !resume { recordCheckpoint() }
    }
    func resetTotals() {
        bankButtons=0; bankEnemies=0; bankTime=0; hearts.restartChapter()
        reserves=StoryAbilityReserve(progress:progress); resumedExhausted=false;resumeReason=nil
    }
    func configureRoom() {
        guard let stage, let a=stage.adventure(roomIndex:room,progress:progress) else { return }
        game=a; arrival=0; nextCheck=nil; accumulator=0; tapState=0; heldState=0
        props()
        // Static room geometry is built a single time per room; dynamic
        // platforms, collisions, targets and power state remain authoritative
        // Swift values and are updated in every native simulation tick.
        staticScene=[
            "stage":id(stage), "stageKey":stage.titleKey,
            "world":stage.id.world.rawValue,"room":room+1,"roomCount":cachedRoomCount,
            "terrain":game.level.terrain.map(plat),"bridge":plat(game.level.bridge),
            "ferryRails":game.level.movingTerrain.map{[$0.center.x0,$0.center.x1,$0.center.y,$0.travel]},
            "spawn":point(game.level.spawn),"end":point(game.level.destination),
            "button":point(game.level.button),"plank":point(game.level.plank),
            "repair":point(game.level.repair),"targets":game.challenge.targets.map(point),
            "totalButtons":cachedRules.totalButtons,"far":game.level.farEdge,
            "minButtons":cachedRules.minimumButtonsForOneStar,
            "rescue":stage.isTeddyRescueRoom(room),"guardian":game.challenge.isGuardian,
            "ending":stage.completionStoryKey ?? "story.cleared"
        ]
    }
    func props() {
        required=[]
        let start=game.level.spawn
        let support=game.level.terrain.filter { abs($0.y-start.y)<3 && $0.x0 <= start.x && $0.x1>start.x+78 }.max { $0.x1 < $1.x1 }
        var crates=[StorySupplyCrate](); var targets=[StoryFireTarget]()
        let objective=game.challenge
        let finalRescue=stage?.isFinale == true && room+1 == stage?.rooms.count
        if let support,!objective.isRelay,!objective.isCargo {
            if case .switches = objective,(room+(stage?.id.number ?? 0)).isMultiple(of:3),!finalRescue {
                let x=min(start.x+94,support.x1-22)
                targets.append(.init(id:"signal-lamp",kind:.lamp,center:Position(x,support.y+25)))
                required.insert("signal-lamp")
            } else {
                let x=min(start.x+96,support.x1-23)
                let reward:StoryPowerReward = objective.isBridgeRepair ? .shield : (!game.level.enemies.isEmpty || (room+(stage?.id.number ?? 0)).isMultiple(of:3) ? .ember : .airJump)
                let c=StorySupplyCrate(id:"supply",center:Position(x,support.y+18),reward:reward)
                crates.append(c); targets.append(.init(id:c.id,kind:.supplyCrate,center:c.center,radius:23))
            }
        }
        if objective.isBridgeRepair {
            let repair=game.level.repair
            if game.level.terrain.contains(where:{abs($0.y-repair.y)<1 && $0.x0+16<=repair.x-62 && $0.x1-16>=repair.x-62}),!crates.contains(where:{abs($0.center.x-(repair.x-62))<58}) {
                let c=StorySupplyCrate(id:"chase-supply",center:Position(repair.x-62,repair.y+18),reward:.shield)
                crates.append(c); targets.append(.init(id:c.id,kind:.supplyCrate,center:c.center,radius:23))
            }
        }
        game.configureMandatoryFirePoint(targets.first(where:{required.contains($0.id)}).map {Position($0.center.x,$0.center.y-25)})
        fire=StoryFireState(targets:targets); power=StoryPowerState(crates:crates)
    }
    func recordCheckpoint() {
        guard let stage,game.phase != .finished else { return }
        let checkpoint:ChapterCheckpoint
        if hearts.exhausted || resumedExhausted {
            checkpoint=ChapterCheckpoint(stageID:stage.id,roomIndex:0,bankedButtons:0,activeTime:0,remainingHearts:0,lossReason:game.lossReason ?? resumeReason)
        } else {
            checkpoint=ChapterCheckpoint(stageID:stage.id,roomIndex:room,bankedButtons:bankButtons,activeTime:bankTime+game.activePlayTime,remainingHearts:hearts.remaining,spentCampaignAbilities:reserves.spent,bankedEnemies:bankEnemies,lossReason:game.lossReason ?? resumeReason)
        }
        checkpointStore.save(checkpoint); save()
    }
    func action(_ cmd:String,n:Int=0) {
        events=[]
        switch cmd {
        case "story","resume":
            guard StoryCampaign.levels.indices.contains(n) else {return}
            let s=StoryCampaign.levels[n]; guard progress.isUnlocked(s.id) else {return}
            configure(s,resume:cmd=="resume")
        case "endless":
            stage=nil; endless=EndlessRun(character:n==0 ? .rex:.teddy,seed:UInt64.random(in:UInt64.min...UInt64.max))
            best=EndlessBestScore(character:endless!.character,store:bestStore); lastSavedScore=best!.best
            tapState=0; heldState=0; accumulator=0
        case "begin":
            if endless != nil {
                if endless!.phase == .finished { save(); endless!.retry(seed:UInt64.random(in:UInt64.min...UInt64.max)); mark("respawn") }
                else { endless!.start() }
            } else if game.phase == .intro {
                game.start(); if resumedExhausted || resumeReason != nil { resumedExhausted=false; resumeReason=nil; mark("respawn") }; recordCheckpoint()
            }
        case "retry":
            if endless != nil {
                if endless!.phase == .finished { save(); endless!.retry(seed:UInt64.random(in:UInt64.min...UInt64.max)); mark("respawn") }
            } else if game.phase == .lost {
                if hearts.exhausted { resetTotals(); room=0; configureRoom() }
                else { game.retry(); fire.reset(); power.reset(); tapState=0; heldState=0; accumulator=0 }
                mark("respawn"); recordCheckpoint()
            }
        case "restart":
            if let stage { configure(stage,resume:false) }
            else if let e=endless { save(); endless=EndlessRun(character:e.character,seed:UInt64.random(in:UInt64.min...UInt64.max)); endless!.start(); mark("respawn") }
        case "leave":
            recordCheckpoint(); save(); stage=nil; endless=nil; best=nil; result=nil
        case "checkpoint": recordCheckpoint(); save()
        case "clearInput": tapState=0; heldState=0; accumulator=0
        default:break
        }
    }
    func tick(_ dt:Double,held:Int,taps:Int) {
        events=[]; shot=nil
        heldState=held; tapState |= taps
        guard dt.isFinite,dt>=0 else {return}
        if endless != nil {
            accumulator += min(dt,1.0/15)
            var recordChanged=false
            var firstRecord=false
            var runFinished=false
            while accumulator>=1.0/60 {
                let old=endless!, oldPhase=old.phase
                endless!.tick(1.0/60,jump:tapState & 4 != 0,skill:tapState & 8 != 0)
                tapState=0; accumulator -= 1.0/60
                let run=endless!
                if run.score > lastSavedScore {
                    if lastSavedScore==0 { firstRecord=true }
                    lastSavedScore=best!.observe(run.score); recordChanged=true
                }
                if oldPhase == .running {
                    if run.phase == .finished { runFinished=true }
                    if old.feedbackSerial != run.feedbackSerial { mark(run.feedback == .damage ? (run.phase == .finished ? "death":"damage") : string(run.feedback)) }
                    if old.grounded && !run.grounded && run.position.y>old.position.y { mark("jump") }
                    if !old.grounded && run.grounded { mark("land") }
                    if old.skillTime==0 && run.skillTime>0 { mark("roll") }
                    if old.glideTime==0 && run.glideTime>0 { mark("glide") }
                    if old.hearts>run.hearts && run.phase == .running { mark("respawn") }
                }
            }
            if runFinished || firstRecord { save() }
            else if recordChanged { save(live:true) }
            return
        }
        guard let stage else {return}
        if game.phase == .finished {
            arrival=max(0,arrival-min(dt,1.0/15))
            if arrival==0,let c=nextCheck {
                room=c.roomIndex; bankButtons=c.bankedButtons; bankEnemies=c.bankedEnemies; bankTime=c.activeTime
                configureRoom(); recordCheckpoint()
            }
            return
        }
        accumulator += min(dt,1.0/15)
        while accumulator>=1.0/60 {
            let step=1.0/60, before=game.position, wasGrounded=game.grounded, hero=game.activeHero
            let active=game.phase != .intro && game.phase != .lost && game.phase != .finished
            if active { fire.advance(step); power.advance(step) }
            let ammo=game.fireAmmo, oldButtons=game.collectedButtonIndices.count
            let d=Double((held & 2 != 0 ? 1:0)-(held & 1 != 0 ? 1:0))
            game.step(step,input:Controls(direction:d,jump:tapState&4 != 0,interact:tapState&8 != 0,allowExit:fire.requiredTargetsResolved(required),airJump:power.airJumpRemaining>0,shield:power.shieldRemaining>0,swapHero:tapState&32 != 0,flame:tapState&16 != 0,reserveAirJump:reserves.canUse(.moonLeap),reserveShield:reserves.canUse(.emberGuard),fireTargets:tapState&16 != 0 ? fire.targets.filter{!fire.isResolved($0.id) && !power.isBroken($0.id)}:[]))
            if let hit=game.lastFireShot {
                shot=hit; mark("fire")
                if let prop=hit.hitPropID,!power.isBroken(prop),fire.acceptResolvedProp(prop) {
                    if required.contains(prop){game.resolveMandatoryFirePoint(); mark("completed")}
                    else if power.breakCrate(prop,using:.flame) != nil {mark("stomp")}
                }
            }
            if !game.lastEnemyDisables.isEmpty { mark("stomp") }
            if active && hero != game.activeHero {mark("swap")}
            if game.fireAmmo>ammo {mark("recharge")}
            if active && game.phase == .lost { _=hearts.lose(); mark("death"); recordCheckpoint() }
            if active && game.didConsumeShield {mark("shieldSpent")}
            if game.didAirJump && !power.consumeAirJump() && reserves.consume(.moonLeap) {mark("upgrade"); recordCheckpoint()}
            if game.didConsumeShield && !power.consumeShield() && reserves.consume(.emberGuard) {mark("upgrade"); recordCheckpoint()}
            if active && game.phase != .lost {
                if power.stomp(from:before,to:game.position) != nil {mark("stomp")}
                if let item=power.collect(near:Position(game.position.x,game.position.y+24),allowEmber:game.fireAmmo<Adventure.fireAmmoCapacity) {
                    if item.reward == .ember {_=game.replenishFire(2); mark("recharge")} else {mark("upgrade")}
                }
            }
            if game.collectedButtonIndices.count>oldButtons {
                mark("pickup")
                let reward:StoryPowerReward=game.challenge.isBridgeRepair || !game.challenge.sentryLanes.isEmpty ? .shield:.airJump
                if power.chargeAfterButtons(previous:oldButtons,current:game.collectedButtonIndices.count,reward:reward){mark("upgrade")}
            }
            if active && game.phase != .lost {
                if (wasGrounded || game.didAirJump) && game.position.y>before.y && !game.grounded {mark("jump")}
                else if !wasGrounded && game.grounded {mark("land")}
            }
            tapState=0; accumulator -= step
            if game.phase == .finished {
                arrival=0.48
                if room+1<cachedRoomCount {
                    nextCheck=ChapterCheckpoint.advancing(stage:stage,roomIndex:room,bankedButtons:bankButtons,bankedEnemies:bankEnemies,bankedActiveTime:bankTime,finished:game,hearts:hearts,spent:reserves.spent)
                    if let c=nextCheck {checkpointStore.save(c);save()}
                    mark("completed")
                } else {
                    let r=cachedRules.rate(activeTime:bankTime+game.activePlayTime,buttonsCollected:bankButtons+game.collectedButtonIndices.count)
                    result=r; _=progress.record(r,for:stage.id);progressStore.save(progress)
                    checkpointStore.clear(for:stage.id);save();mark("finished")
                }
                break
            }
        }
    }
    func snapshot() -> JSON {
        let common: JSON=["events":events,"serial":serial]
        if let e=endless {
            let begin=max(0,Int(e.position.x/RunCourse.length)-2)
            let segments=(begin...(begin+7)).map { i -> JSON in
                let s=e.course.segment(at:i)
                var j:JSON=["i":i,"x0":s.start,"x1":s.end,"landing":s.landingEnd,"bonus":[s.bonusX,s.bonusY],"kind":string(s.pickupKind),"picked":e.lastPickupIndex==i,"zone":s.zone.rawValue]
                if let o=s.obstacle,e.clearedGateIndex != i {j["hazard"]=["x":o.x,"width":o.width,"height":o.clearance(at:e.distance),"kind":string(o.kind)] as JSON}
                return j
            }
            return common.merging(["mode":"endless","hero":e.character.rawValue,"phase":string(e.phase),"pos":point(e.position),"grounded":e.grounded,"points":e.score,"best":best?.best ?? 0,"date":best?.bestDate?.timeIntervalSince1970 ?? 0,"hearts":e.hearts,"shield":e.shield,"energy":e.energy,"combo":e.combo,"multiplier":e.multiplier,"bestCombo":e.bestCombo,"pickups":e.pickups,"cleared":e.clearedHazards,"distance":e.distance,"segments":segments,"zone":e.course.segment(containing:e.position.x).zone.rawValue,"skill":e.canUseSkill,"skillActive":e.skillActive,"glide":e.glideTime,"impact":e.lastImpact.map(point) ?? [],"feedback":string(e.feedback),"recover":e.recoveryTime]){_,b in b}
        }
        guard let stage else{return list().merging(common){_,b in b}}
        let l=game.level, c=game.challenge
        var j:JSON=staticScene
        j["mode"] = "story"
        j["phase"] = string(game.phase)
        j["pos"] = point(game.position)
        j["hero"] = game.activeHero.rawValue
        j["facing"] = game.facing
        j["grounded"] = game.grounded
        j["elapsed"] = game.elapsed
        j["moving"] = l.movingTerrain.map{plat($0.platform(at:game.elapsed))}
        j["bridgeOpen"] = game.crossingOpen
        j["bridgeRoom"] = c.isBridgeRepair
        j["bonus"] = game.bonusButtons.enumerated().filter{!game.collectedButtonIndices.contains($0.offset)}.map{point($0.element)}
        j["targetDone"] = game.completedTargets
        j["relay"] = c.relayGates.map{["p":point($0.position),"hero":$0.hero.rawValue,"fire":$0.requiresFlame] as JSON}
        j["cargo"] = game.cargoPositions.map(point)
        j["cargoCompleted"] = Array(game.cargoCompleted).sorted()
        j["expectedHero"] = game.expectedRelayHero?.rawValue ?? ""
        j["ferry"] = game.rodeMovingSupport
        j["sentry"] = c.sentryLanes.map{["start":$0.start,"end":$0.end,"signal":string($0.signal(at:game.elapsed)),"height":$0.bypassHeight ?? 190] as JSON}
        j["enemies"] = l.enemies.enumerated().filter{!game.disabledEnemies.contains($0.offset)}.map{["p":point($0.element.position(at:game.elapsed)),"kind":$0.element.kind.rawValue,"warning":$0.element.winding(at:game.elapsed)] as JSON}
        j["cells"] = l.firePickups.enumerated().filter{!game.collectedFirePickupIndices.contains($0.offset)}.map{point($0.element)}
        j["props"] = fire.targets.filter{!power.isBroken($0.id)}.map{["id":$0.id,"kind":string($0.kind),"p":point($0.center),"lit":fire.isResolved($0.id)] as JSON}
        j["drops"] = power.drops.map{["p":point($0.position),"kind":string($0.reward)] as JSON}
        j["hearts"] = hearts.remaining
        j["ammo"] = game.fireAmmo
        j["buttons"] = bankButtons+game.collectedButtonIndices.count
        j["time"] = bankTime+game.activePlayTime
        j["disabled"] = bankEnemies+game.disabledEnemies.count
        j["airJump"] = power.airJumpRemaining>0 || reserves.canUse(.moonLeap)
        j["shield"] = power.shieldRemaining>0 || reserves.canUse(.emberGuard)
        j["swap"] = game.canSwapHero
        j["exitReady"] = game.exitReady(allowExit:fire.requiredTargetsResolved(required))
        j["loss"] = game.lossReason?.localizationKey ?? "lost.title"
        j["resumeReason"] = resumeReason?.localizationKey ?? ""
        j["resumeExhausted"] = resumedExhausted
        j["intro"] = c.introKey ?? stage.titleKey+".intro"
        j["hint"] = c.hintKey ?? (game.phase == .findButton ? "hint.button":game.phase == .findPlank ? "hint.plank":game.phase == .repairBridge ? "hint.repair":"hint.escape")
        j["interaction"] = c.interactionTitleKey ?? stage.objective.interactionTitleKey
        j["interactVisible"] = game.phase == .repairBridge && !c.isCargo
        j["fireVisible"] = !c.isCargo
        // Same stage guidance selection order as AdventureScene.updateGuidance.
        var target=l.destination
        var glyph="→"
        if c.isBridgeRepair {
            switch game.phase {
            case .intro,.findButton: target=l.button;glyph="↓"
            case .findPlank: target=l.plank;glyph="↓"
            case .repairBridge: target=l.repair;glyph="⚒"
            default:break
            }
        } else if c.isCargo,let i=c.cargoStations.indices.first(where:{!game.cargoCompleted.contains($0)}) {
            target=game.cargoPositions[i]
            glyph=game.activeHero == .rex ? (target.x<c.cargoStations[i].plate.x ? "→":"←"):"R↔"
        } else if let gate=c.relayGates.dropFirst(game.completedTargets).first {
            target=gate.position;glyph=game.activeHero != gate.hero ? "↔":(gate.requiresFlame ? "♨":"↓")
        } else if game.targets.indices.contains(game.completedTargets) {
            target=game.targets[game.completedTargets];glyph="↓"
        } else if case .ferry = c,!game.rodeMovingSupport,let ferry=l.movingTerrain.first {
            let p=ferry.platform(at:game.elapsed);target=Position((p.x0+p.x1)/2,p.y);glyph="↑"
        }
        if !required.isEmpty && !fire.requiredTargetsResolved(required),let lamp=fire.targets.first(where:{required.contains($0.id) && !fire.isResolved($0.id)}){target=lamp.center;glyph="♨"}
        if game.fireAmmo==0,let refill=game.requiredFireRefillPoint {target=refill;glyph="♨"}
        j["guide"] = point(target);j["guideGlyph"] = glyph
        j["collapse"] = game.collapseX
        j["chase"] = game.isChaseMotorActive
        j["motor"] = game.chaseMotorFront.map(point) ?? []
        j["arrival"] = arrival
        j["refill"] = game.requiredFireRefillPoint.map(point) ?? []
        j["refillProgress"] = game.currentFireRefillProgress
        if let shot { j["shot"]=[point(shot.origin),point(shot.end)] }
        if let result {j["stars"]=result.stars}
        return common.merging(j){_,b in b}
    }
}

private var engine: Engine?
// UI-independent fixed-step simulation. Native commands are serialized by the
// Android host; snapshots are produced only when presentation can consume them.
private var bufferedEvents: [String] = []
private var bufferedShot: StoryCombatShot?
@_cdecl("rex_step_only")
public func stepOnly(_ elapsed:Double,_ held:Int32,_ taps:Int32) {
    guard let engine else { return }
    engine.tick(elapsed,held:Int(held),taps:Int(taps))
    if !engine.events.isEmpty {
        bufferedEvents.append(contentsOf:engine.events)
        if bufferedEvents.count>128 { bufferedEvents.removeFirst(bufferedEvents.count-128) }
    }
    if let shot=engine.shot { bufferedShot=shot }
}
@_cdecl("rex_snapshot")
public func consumeSnapshot() -> UnsafeMutablePointer<CChar>? {
    guard let engine else { return response(["error":"engine not initialized"]) }
    engine.events=bufferedEvents
    engine.shot=bufferedShot
    bufferedEvents.removeAll(keepingCapacity:true); bufferedShot=nil
    return response(engine.snapshot())
}
private func response(_ json:JSON) -> UnsafeMutablePointer<CChar>? {
    guard let data=try? JSONSerialization.data(withJSONObject:json),let s=String(data:data,encoding:.utf8) else{return nil}
    let b=s.utf8CString
    let pointer=UnsafeMutablePointer<CChar>.allocate(capacity:b.count)
    b.withUnsafeBufferPointer { pointer.initialize(from:$0.baseAddress!,count:b.count)}
    return pointer
}
@_cdecl("rex_request")
public func request(_ command: UnsafePointer<CChar>, _ argument: UnsafePointer<CChar>,_ n:Int32,_ elapsed:Double,_ held:Int32,_ taps:Int32) -> UnsafeMutablePointer<CChar>? {
    let cmd=String(cString:command), arg=String(cString:argument)
    bufferedEvents.removeAll(keepingCapacity:true);bufferedShot=nil
    if cmd=="init" {engine?.save();engine=Engine(path:arg)}
    guard let engine else{return response(["error":"engine not initialized"])}
    if cmd=="catalog" || cmd=="init" {return response(engine.list())}
    if cmd=="tick" {engine.tick(elapsed,held:Int(held),taps:Int(taps))}
    else {engine.action(cmd,n:Int(n))}
    return response(engine.snapshot())
}
@_cdecl("rex_release")
public func release(_ p:UnsafeMutablePointer<CChar>?) { p?.deallocate() }
