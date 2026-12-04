import Foundation
import SwiftUI
import UIKit

@MainActor
final class Game: ObservableObject {
    static let stationCount = 8
    static let maxLines = 4
    static let stationMax = 10
    static let minSpacing = 0.016
    static let maxVisualSpeed = 0.12
    static let stationPos: [Double] = (0..<8).map { 0.07 + Double($0) * 0.86 / 7.0 }

    var d = SaveData()
    var rt: [LineRuntime] = [LineRuntime()]
    var now: Double = 0
    var beltSize: CGSize = .zero
    var turboUntil: Double = -1

    @Published var offlineEarned: Double? = nil
    @Published var toast: String? = nil
    @Published var tab: PanelTab = .shop

    private var toastUntil: Double = 0
    private var link: CADisplayLink?
    private let ticker = FrameTicker()
    private var lastTs: CFTimeInterval = 0
    private var uiAcc: Double = 0
    private var saveAcc: Double = 0
    private var autoAcc: Double = 0
    private var achAcc: Double = 0
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notify = UINotificationFeedbackGenerator()

    init() {
        load()
        checkOffline()
    }

    // MARK: Loop

    func start() {
        guard link == nil else { return }
        ticker.onFrame = { [weak self] l in self?.onFrame(l) }
        let l = CADisplayLink(target: ticker, selector: #selector(FrameTicker.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func onFrame(_ l: CADisplayLink) {
        let ts = l.timestamp
        let dt = lastTs == 0 ? 1.0 / 60.0 : min(ts - lastTs, 0.1)
        lastTs = ts
        step(dt)
    }

    func step(_ dt: Double) {
        now += dt
        d.playTime += dt
        if !turboActive {
            d.turboCharge = min(1, d.turboCharge + dt / 300)
        }

        let gm = globalMult
        var earned = 0.0
        for k in d.lines.indices {
            earned += stepLine(k, dt, gm)
        }
        if earned > 0 { earn(earned) }

        autoAcc += dt
        if autoAcc >= 0.5 {
            autoAcc = 0
            autoBuy()
        }
        achAcc += dt
        if achAcc >= 1 {
            achAcc = 0
            d.bestIncome = max(d.bestIncome, incomeBase)
            checkAchievements()
        }
        if toast != nil && now > toastUntil {
            toast = nil
        }
        uiAcc += dt
        if uiAcc >= 0.1 {
            uiAcc = 0
            objectWillChange.send()
        }
        saveAcc += dt
        if saveAcc >= 5 { save() }
    }

    private func stepLine(_ k: Int, _ dt: Double, _ gm: Double) -> Double {
        let vs = visualSpeed(k)
        let b = batch(k)
        rt[k].beltOffset += vs * dt
        rt[k].spawnAcc += effRate(k) / b * dt
        if rt[k].spawnAcc > 3 { rt[k].spawnAcc = 3 }
        while rt[k].spawnAcc >= 1 {
            rt[k].spawnAcc -= 1
            spawn(k, units: b)
        }

        let st = d.lines[k].stations
        for i in rt[k].items.indices {
            rt[k].items[i].s += vs * dt
            while rt[k].items[i].next < Game.stationCount
                    && rt[k].items[i].s >= Game.stationPos[rt[k].items[i].next] {
                let si = rt[k].items[i].next
                if st[si] > 0 {
                    rt[k].items[i].value *= Game.stationMult(st[si])
                    rt[k].items[i].pulse = now
                    rt[k].flashes[si] = now
                }
                rt[k].items[i].next += 1
            }
        }

        var earned = 0.0
        while let f = rt[k].items.first, f.s >= 1 {
            let v = f.value * gm
            earned += v
            d.itemsSold += b
            rt[k].sellFlash = now
            if f.golden || now - rt[k].lastPop > 0.3 {
                rt[k].pops.append(Pop(text: "+" + fmt(v), t: now, red: f.golden, pos: nil))
                rt[k].lastPop = now
            }
            rt[k].items.removeFirst()
        }
        let t = now
        rt[k].pops.removeAll { t - $0.t > 1.2 }
        return earned
    }

    private func earn(_ v: Double) {
        d.money += v
        d.lifetime += v
        d.runLifetime += v
    }

    private func spawn(_ k: Int, units: Double) {
        let golden = Double.random(in: 0..<1) < goldenChance
        let v = baseValue(k) * units * (golden ? goldenMult : 1)
        rt[k].items.append(Item(s: 0, value: v, next: 0, golden: golden, pulse: -10))
    }

    // MARK: Economy

    static func milestone(_ l: Int, every: Int) -> Double { pow(2, Double(l / every)) }
    /// Building a station gives x2, every further level adds +0.5 (max level 10 = x6.5).
    static func stationMult(_ l: Int) -> Double {
        l == 0 ? 1 : 2 + 0.5 * Double(l - 1)
    }
    static func lineValueMult(_ k: Int) -> Double { pow(80, Double(k)) }
    static func lineCostMult(_ k: Int) -> Double { pow(100, Double(k)) }
    static func lineUnlockCost(_ k: Int) -> Double { 2e5 * pow(5000, Double(k - 1)) }

    func shopLevel(_ s: ShopItem) -> Int { d.shop[s.rawValue] }

    var chipBonus: Double { 1 + 0.1 * Double(d.chips) }
    var achBonus: Double { 1 + 0.05 * Double(d.achieved.count) }
    var turboActive: Bool { now < turboUntil }
    var turboPower: Double { 3 + Double(shopLevel(.turboPower)) }
    var turboDuration: Double { 30 + 6 * Double(shopLevel(.turboPower)) }
    var turboLeft: Double { max(0, turboUntil - now) }
    var globalMultNoTurbo: Double { chipBonus * achBonus }
    var globalMult: Double { globalMultNoTurbo * (turboActive ? turboPower : 1) }
    var goldenChance: Double { (1.0 / 30.0) * (1 + 0.2 * Double(shopLevel(.golden))) }
    var goldenMult: Double { 7 + 3 * Double(shopLevel(.golden)) }
    var offlineEff: Double { 0.5 + 0.1 * Double(shopLevel(.offlineEff)) }
    var offlineCap: Double { (8 + 4 * Double(shopLevel(.offlineCap))) * 3600 }

    func speed(_ k: Int) -> Double {
        let l = d.lines[k].speedLvl
        return 0.08 * (1 + 0.2 * Double(l)) * Game.milestone(l, every: 25)
    }
    func rate(_ k: Int) -> Double {
        let l = d.lines[k].rateLvl
        return 0.8 * (1 + 0.25 * Double(l)) * Game.milestone(l, every: 25)
    }
    func cap(_ k: Int) -> Double { speed(k) / Game.minSpacing }
    func effRate(_ k: Int) -> Double { min(rate(k), cap(k)) }
    func overloaded(_ k: Int) -> Bool { rate(k) > cap(k) * 1.0001 }
    func baseValue(_ k: Int) -> Double {
        let l = d.lines[k].valueLvl
        return Double(1 + l) * Game.milestone(l, every: 25) * Game.lineValueMult(k)
    }
    func totalMult(_ k: Int) -> Double {
        d.lines[k].stations.reduce(1.0) { $0 * Game.stationMult($1) }
    }
    func batch(_ k: Int) -> Double { max(1, speed(k) / Game.maxVisualSpeed) }
    func visualSpeed(_ k: Int) -> Double { speed(k) / batch(k) }
    func lineIncome(_ k: Int) -> Double { effRate(k) * baseValue(k) * totalMult(k) }

    var incomeBase: Double { d.lines.indices.reduce(0.0) { $0 + lineIncome($1) } * globalMultNoTurbo }
    var income: Double { incomeBase * (turboActive ? turboPower : 1) }
    var anyOverloaded: Bool { d.lines.indices.contains { overloaded($0) } }

    var cur: Int { d.currentLine }

    var buyMode: BuyMode {
        get { BuyMode(rawValue: d.buyMode) ?? .one }
        set { d.buyMode = newValue.rawValue; objectWillChange.send() }
    }

    func level(_ k: Int, _ u: UpKind) -> Int {
        switch u {
        case .speed: return d.lines[k].speedLvl
        case .rate: return d.lines[k].rateLvl
        case .value: return d.lines[k].valueLvl
        case .station(let i): return d.lines[k].stations[i]
        }
    }

    private func setLevel(_ k: Int, _ u: UpKind, _ v: Int) {
        switch u {
        case .speed: d.lines[k].speedLvl = v
        case .rate: d.lines[k].rateLvl = v
        case .value: d.lines[k].valueLvl = v
        case .station(let i): d.lines[k].stations[i] = v
        }
    }

    private func costParams(_ k: Int, _ u: UpKind) -> (base: Double, g: Double) {
        let lm = Game.lineCostMult(k)
        switch u {
        case .speed: return (20 * lm, 1.27)
        case .rate: return (15 * lm, 1.25)
        case .value: return (10 * lm, 1.25)
        case .station(let i):
            let g = 1 + 2.5 * (1 - 0.04 * Double(shopLevel(.stationDiscount)))
            return (50 * pow(20, Double(i)) * lm, g)
        }
    }

    /// How many more levels an upgrade can take (stations are capped).
    func room(_ k: Int, _ u: UpKind) -> Int {
        if case .station = u { return max(0, Game.stationMax - level(k, u)) }
        return Int.max
    }

    func cost(_ k: Int, _ u: UpKind, n: Int) -> Double {
        if n > room(k, u) { return .infinity }
        let p = costParams(k, u)
        let c0 = p.base * pow(p.g, Double(level(k, u)))
        return c0 * (pow(p.g, Double(n)) - 1) / (p.g - 1)
    }

    func maxAffordable(_ k: Int, _ u: UpKind) -> Int {
        let p = costParams(k, u)
        let c0 = p.base * pow(p.g, Double(level(k, u)))
        guard d.money >= c0 else { return 0 }
        let est = Int(floor(log(d.money * (p.g - 1) / c0 + 1) / log(p.g)))
        var m = min(max(est, 1), 10_000, max(room(k, u), 1))
        while m > 1 && cost(k, u, n: m) > d.money { m -= 1 }
        return m
    }

    func buyCount(_ k: Int, _ u: UpKind) -> Int {
        switch buyMode {
        case .one: return 1
        case .ten: return max(1, min(10, room(k, u)))
        case .max: return max(1, maxAffordable(k, u))
        }
    }

    func stationAvailable(_ k: Int, _ i: Int) -> Bool {
        i == 0 || d.lines[k].stations[i - 1] > 0
    }

    func buy(_ u: UpKind) {
        let k = cur
        let n = buyCount(k, u)
        let c = cost(k, u, n: n)
        guard d.money >= c else { return }
        d.money -= c
        setLevel(k, u, level(k, u) + n)
        haptic(light)
        objectWillChange.send()
    }

    private func msHint(_ l: Int, every: Int) -> String {
        " · x2 на \((l / every + 1) * every)"
    }

    var rows: [RowModel] {
        let k = cur
        var r: [RowModel] = []
        func make(_ u: UpKind, _ title: String, _ detail: String, warn: Bool = false) -> RowModel {
            let n = buyCount(k, u)
            let c = cost(k, u, n: n)
            return RowModel(kind: u, title: title, level: "\(level(k, u))", detail: detail, warn: warn,
                            n: n, cost: c, canBuy: d.money >= c, maxed: room(k, u) == 0)
        }
        let line = d.lines[k]
        r.append(make(.speed, "ЛЕНТА", "до \(fmt(cap(k)))/с" + msHint(line.speedLvl, every: 25)))
        r.append(make(.rate, "ПОТОК",
                      overloaded(k) ? "лента не успевает: \(fmt(rate(k)))/с" : "\(fmt(rate(k)))/с" + msHint(line.rateLvl, every: 25),
                      warn: overloaded(k)))
        r.append(make(.value, "ЦЕННОСТЬ", "база \(fmt(baseValue(k) * globalMultNoTurbo))" + msHint(line.valueLvl, every: 25)))
        for i in 0..<Game.stationCount {
            guard stationAvailable(k, i) else { break }
            let l = line.stations[i]
            let n = buyCount(k, .station(i))
            let detail: String
            if l == 0 {
                detail = "построить → ×2"
            } else if l >= Game.stationMax {
                detail = "×\(fmt(Game.stationMult(l))) · максимум"
            } else {
                detail = "×\(fmt(Game.stationMult(l))) → ×\(fmt(Game.stationMult(l + n)))"
            }
            r.append(make(.station(i), "СТАНЦИЯ \(i + 1)", detail))
        }
        return r
    }

    // MARK: Lines

    var nextLineCost: Double? {
        d.lines.count < Game.maxLines ? Game.lineUnlockCost(d.lines.count) : nil
    }

    func unlockLine() {
        guard let c = nextLineCost, d.money >= c else { return }
        d.money -= c
        d.lines.append(LineState())
        rt.append(LineRuntime())
        d.currentLine = d.lines.count - 1
        notify.notificationOccurred(.success)
        objectWillChange.send()
    }

    func switchLine(_ delta: Int) {
        let n = d.currentLine + delta
        guard n >= 0 && n < d.lines.count else { return }
        d.currentLine = n
        haptic(soft)
        objectWillChange.send()
    }

    func selectLine(_ k: Int) {
        guard k >= 0 && k < d.lines.count else { return }
        d.currentLine = k
        haptic(soft)
        objectWillChange.send()
    }

    // MARK: Automation

    private func autoBuy() {
        let a = shopLevel(.autoShop) > 0 && d.autoShopOn
        let s = shopLevel(.autoStations) > 0 && d.autoStationsOn
        guard a || s else { return }
        var bought = false
        for _ in 0..<40 {
            var bestLine = -1
            var bestKind: UpKind = .speed
            var bestCost = Double.infinity
            for k in d.lines.indices {
                var kinds: [UpKind] = []
                if a {
                    kinds.append(.speed)
                    kinds.append(.value)
                    if !overloaded(k) { kinds.append(.rate) }
                }
                if s {
                    for i in 0..<Game.stationCount where stationAvailable(k, i) {
                        kinds.append(.station(i))
                    }
                }
                for u in kinds {
                    let c = cost(k, u, n: 1)
                    if c < bestCost {
                        bestCost = c
                        bestLine = k
                        bestKind = u
                    }
                }
            }
            guard bestLine >= 0, bestCost <= d.money * 0.5 else { break }
            d.money -= bestCost
            setLevel(bestLine, bestKind, level(bestLine, bestKind) + 1)
            bought = true
        }
        if bought { objectWillChange.send() }
    }

    func setAuto(shop: Bool? = nil, stations: Bool? = nil) {
        if let v = shop { d.autoShopOn = v }
        if let v = stations { d.autoStationsOn = v }
        haptic(soft)
        objectWillChange.send()
    }

    // MARK: Turbo

    var turboReady: Bool { d.turboCharge >= 1 && !turboActive }

    func activateTurbo() {
        guard turboReady else { return }
        turboUntil = now + turboDuration
        d.turboCharge = 0
        d.turbosUsed += 1
        haptic(heavy)
        objectWillChange.send()
    }

    // MARK: Prestige & chip shop

    /// Chips for one run grow with the log of what the run earned: 1B -> 1, 1T -> 16, 1AA -> 49.
    static func chipsForRun(_ x: Double) -> Int {
        x < 1e9 ? 0 : Int(pow(log10(x) - 8, 2))
    }
    var pendingChips: Int { Game.chipsForRun(d.runLifetime) }
    var freeChips: Int { d.chips - d.chipsSpent }
    var nextChipIn: Double {
        let target = pow(10, 8 + sqrt(Double(pendingChips + 1)))
        return max(0, target - d.runLifetime)
    }

    func prestige() {
        let p = pendingChips
        guard p > 0 else { return }
        d.chips += p
        d.runLifetime = 0
        d.money = ShopItem.startCash(shopLevel(.startCash))
        d.lines = [LineState()]
        d.currentLine = 0
        d.resets += 1
        rt = [LineRuntime()]
        turboUntil = -1
        notify.notificationOccurred(.success)
        save()
        objectWillChange.send()
    }

    func shopCost(_ s: ShopItem) -> Int { s.cost(level: shopLevel(s)) }
    func canBuyShop(_ s: ShopItem) -> Bool { shopLevel(s) < s.maxLevel && freeChips >= shopCost(s) }
    var anyShopAffordable: Bool { ShopItem.allCases.contains { canBuyShop($0) } }

    func buyShop(_ s: ShopItem) {
        guard canBuyShop(s) else { return }
        d.chipsSpent += shopCost(s)
        d.shop[s.rawValue] += 1
        haptic(medium)
        objectWillChange.send()
    }

    // MARK: Achievements

    func achValue(_ k: AchKind) -> Double {
        switch k {
        case .lifetime: return d.lifetime
        case .income: return d.bestIncome
        case .stationsBuilt: return Double(d.lines.map { $0.stations.filter { $0 > 0 }.count }.max() ?? 0)
        case .stationMax: return Double(d.lines.flatMap { $0.stations }.max() ?? 0)
        case .stationsMaxed:
            return Double(d.lines.map { $0.stations.filter { $0 >= Game.stationMax }.count }.max() ?? 0)
        case .speedLvl: return Double(d.lines.map { $0.speedLvl }.max() ?? 0)
        case .rateLvl: return Double(d.lines.map { $0.rateLvl }.max() ?? 0)
        case .valueLvl: return Double(d.lines.map { $0.valueLvl }.max() ?? 0)
        case .golden: return Double(d.goldenCaught)
        case .lines: return Double(d.lines.count)
        case .resets: return Double(d.resets)
        case .turbos: return Double(d.turbosUsed)
        }
    }

    func isDone(_ a: Ach) -> Bool { d.achieved.contains(a.id) }

    private func checkAchievements() {
        for a in achievements where !d.achieved.contains(a.id) {
            if achValue(a.kind) >= a.target {
                d.achieved.append(a.id)
                showToast("ЗАДАЧА · \(a.title.uppercased()) · +5%")
                notify.notificationOccurred(.success)
            }
        }
    }

    private func showToast(_ s: String) {
        toast = s
        toastUntil = now + 2.8
    }

    // MARK: Input

    func tap(at p: CGPoint) {
        guard beltSize.width > 0 else { return }
        let k = cur
        let geo = BeltGeo(size: beltSize)
        var best: Int? = nil
        var bestD: CGFloat = 30
        for (i, it) in rt[k].items.enumerated() where it.golden {
            let q = geo.point(it.s)
            let dist = hypot(q.x - p.x, q.y - p.y)
            if dist < bestD { bestD = dist; best = i }
        }
        if let i = best {
            let it = rt[k].items[i]
            var rest = 1.0
            for si in it.next..<Game.stationCount { rest *= Game.stationMult(d.lines[k].stations[si]) }
            let reward = it.value * rest * 3 * globalMult
            earn(reward)
            d.goldenCaught += 1
            if !turboActive { d.turboCharge = min(1, d.turboCharge + 0.25) }
            rt[k].pops.append(Pop(text: "+" + fmt(reward), t: now, red: true, pos: geo.point(it.s)))
            rt[k].items.remove(at: i)
            haptic(medium)
            objectWillChange.send()
            return
        }
        d.taps += 1
        if !turboActive { d.turboCharge = min(1, d.turboCharge + 0.02) }
        if (rt[k].items.last?.s ?? 1) >= Game.minSpacing {
            spawn(k, units: batch(k))
        }
        haptic(soft)
    }

    private func haptic(_ g: UIImpactFeedbackGenerator) {
        if d.haptics { g.impactOccurred() }
    }

    func setHaptics(_ on: Bool) {
        d.haptics = on
        if on { light.impactOccurred() }
        objectWillChange.send()
    }

    // MARK: Persistence

    func checkOffline() {
        let t = Date().timeIntervalSince1970
        let elapsed = min(max(0, t - d.lastSeen), offlineCap)
        d.lastSeen = t
        if elapsed > 60 {
            let e = incomeBase * elapsed * offlineEff
            if e > 0 {
                earn(e)
                offlineEarned = e
            }
        }
    }

    func save() {
        saveAcc = 0
        d.lastSeen = Date().timeIntervalSince1970
        if let data = try? JSONEncoder().encode(d) {
            UserDefaults.standard.set(data, forKey: "save.v2")
        }
    }

    private func load() {
        let ud = UserDefaults.standard
        if let data = ud.data(forKey: "save.v2"), let s = try? JSONDecoder().decode(SaveData.self, from: data) {
            d = s
        } else if let data = ud.data(forKey: "save.v1"), let old = try? JSONDecoder().decode(SaveV1.self, from: data) {
            var s = SaveData()
            s.money = old.money
            s.lifetime = old.lifetime
            s.chips = old.chips
            s.resets = old.resets
            s.lines = [LineState(speedLvl: old.speedLvl, rateLvl: old.rateLvl, valueLvl: old.valueLvl,
                                 stations: old.stations)]
            d = s
        }
        d.normalize()
        rt = d.lines.map { _ in LineRuntime() }
    }

    func hardReset() {
        d = SaveData()
        rt = [LineRuntime()]
        turboUntil = -1
        save()
        objectWillChange.send()
    }
}

// MARK: - Display link target

@MainActor
final class FrameTicker: NSObject {
    var onFrame: ((CADisplayLink) -> Void)?
    @objc func tick(_ l: CADisplayLink) { onFrame?(l) }
}
