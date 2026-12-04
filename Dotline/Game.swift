import Foundation
import SwiftUI
import UIKit

// MARK: - Data

enum BuyMode: Int, CaseIterable {
    case one, ten, max
    var label: String {
        switch self {
        case .one: return "x1"
        case .ten: return "x10"
        case .max: return "MAX"
        }
    }
}

enum UpKind: Hashable {
    case speed, rate, value
    case station(Int)
}

struct Item {
    var s: Double
    var value: Double
    var next: Int
    var golden: Bool
}

struct Pop {
    var text: String
    var t: Double
    var red: Bool
    var pos: CGPoint?
}

struct RowModel: Identifiable {
    let kind: UpKind
    let title: String
    let level: String
    let detail: String
    let warn: Bool
    let n: Int
    let cost: Double
    let canBuy: Bool
    var id: UpKind { kind }
}

struct SaveData: Codable {
    var money: Double = 0
    var lifetime: Double = 0
    var chips: Int = 0
    var speedLvl: Int = 0
    var rateLvl: Int = 0
    var valueLvl: Int = 0
    var stations: [Int] = Array(repeating: 0, count: 8)
    var lastSeen: Double = Date().timeIntervalSince1970
    var buyMode: Int = 0
    var resets: Int = 0
}

// MARK: - Game

@MainActor
final class Game: ObservableObject {
    static let stationCount = 8
    static let minSpacing = 0.016
    static let maxVisualSpeed = 0.12
    static let stationPos: [Double] = (0..<8).map { 0.07 + Double($0) * 0.86 / 7.0 }
    static let offlineCap = 8.0 * 3600
    static let offlineRate = 0.5

    var d = SaveData()
    var items: [Item] = []
    var pops: [Pop] = []
    var flashes = [Double](repeating: -10, count: 8)
    var beltOffset: Double = 0
    var now: Double = 0
    var beltSize: CGSize = .zero

    @Published var offlineEarned: Double? = nil

    private var spawnAcc: Double = 0
    private var lastPopTime: Double = -10
    private var link: CADisplayLink?
    private let ticker = FrameTicker()
    private var lastTs: CFTimeInterval = 0
    private var uiAcc: Double = 0
    private var saveAcc: Double = 0
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let soft = UIImpactFeedbackGenerator(style: .soft)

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
        let vs = visualSpeed
        beltOffset += vs * dt

        spawnAcc += effRate / batch * dt
        if spawnAcc > 3 { spawnAcc = 3 }
        while spawnAcc >= 1 {
            spawnAcc -= 1
            spawn(units: batch)
        }

        for i in items.indices {
            items[i].s += vs * dt
            while items[i].next < Game.stationCount && items[i].s >= Game.stationPos[items[i].next] {
                let k = items[i].next
                let lvl = d.stations[k]
                if lvl > 0 {
                    items[i].value *= Game.stationMult(lvl)
                    flashes[k] = now
                }
                items[i].next += 1
            }
        }

        var earned = 0.0
        while let f = items.first, f.s >= 1 {
            earned += f.value
            if f.golden || now - lastPopTime > 0.3 {
                pops.append(Pop(text: "+" + fmt(f.value), t: now, red: f.golden, pos: nil))
                lastPopTime = now
            }
            items.removeFirst()
        }
        if earned > 0 {
            d.money += earned
            d.lifetime += earned
        }
        pops.removeAll { now - $0.t > 1.2 }

        uiAcc += dt
        if uiAcc >= 0.1 {
            uiAcc = 0
            objectWillChange.send()
        }
        saveAcc += dt
        if saveAcc >= 5 { save() }
    }

    private func spawn(units: Double) {
        let golden = Double.random(in: 0..<1) < 1.0 / 30.0
        items.append(Item(s: 0, value: itemValue * units * (golden ? 7 : 1), next: 0, golden: golden))
    }

    // MARK: Economy

    static func milestone(_ l: Int, every: Int) -> Double { pow(2, Double(l / every)) }
    static func stationMult(_ l: Int) -> Double {
        l == 0 ? 1 : Double(l + 1) * pow(2, Double(l / 10))
    }

    var bonus: Double { 1 + 0.1 * Double(d.chips) }
    var speed: Double { 0.08 * (1 + 0.2 * Double(d.speedLvl)) * Game.milestone(d.speedLvl, every: 25) }
    var rate: Double { 0.8 * (1 + 0.25 * Double(d.rateLvl)) * Game.milestone(d.rateLvl, every: 25) }
    var cap: Double { speed / Game.minSpacing }
    var effRate: Double { min(rate, cap) }
    var overloaded: Bool { rate > cap * 1.0001 }
    var itemValue: Double { Double(1 + d.valueLvl) * Game.milestone(d.valueLvl, every: 25) * bonus }
    var totalMult: Double { d.stations.reduce(1.0) { $0 * Game.stationMult($1) } }
    var income: Double { effRate * itemValue * totalMult }
    var batch: Double { max(1, speed / Game.maxVisualSpeed) }
    var visualSpeed: Double { speed / batch }

    var buyMode: BuyMode {
        get { BuyMode(rawValue: d.buyMode) ?? .one }
        set { d.buyMode = newValue.rawValue; objectWillChange.send() }
    }

    func level(_ k: UpKind) -> Int {
        switch k {
        case .speed: return d.speedLvl
        case .rate: return d.rateLvl
        case .value: return d.valueLvl
        case .station(let i): return d.stations[i]
        }
    }

    private func setLevel(_ k: UpKind, _ v: Int) {
        switch k {
        case .speed: d.speedLvl = v
        case .rate: d.rateLvl = v
        case .value: d.valueLvl = v
        case .station(let i): d.stations[i] = v
        }
    }

    private func costParams(_ k: UpKind) -> (base: Double, g: Double) {
        switch k {
        case .speed: return (20, 1.17)
        case .rate: return (15, 1.15)
        case .value: return (10, 1.14)
        case .station(let i): return (50 * pow(20, Double(i)), 1.75)
        }
    }

    func cost(_ k: UpKind, n: Int) -> Double {
        let p = costParams(k)
        let c0 = p.base * pow(p.g, Double(level(k)))
        return c0 * (pow(p.g, Double(n)) - 1) / (p.g - 1)
    }

    func maxAffordable(_ k: UpKind) -> Int {
        let p = costParams(k)
        let c0 = p.base * pow(p.g, Double(level(k)))
        guard d.money >= c0 else { return 0 }
        let est = Int(floor(log(d.money * (p.g - 1) / c0 + 1) / log(p.g)))
        var m = max(est, 1)
        while m > 1 && cost(k, n: m) > d.money { m -= 1 }
        return m
    }

    func buyCount(_ k: UpKind) -> Int {
        switch buyMode {
        case .one: return 1
        case .ten: return 10
        case .max: return max(1, maxAffordable(k))
        }
    }

    func buy(_ k: UpKind) {
        let n = buyCount(k)
        let c = cost(k, n: n)
        guard d.money >= c else { return }
        d.money -= c
        setLevel(k, level(k) + n)
        light.impactOccurred()
        objectWillChange.send()
    }

    private func msHint(_ l: Int, every: Int) -> String {
        " · x2 на \((l / every + 1) * every)"
    }

    var rows: [RowModel] {
        var r: [RowModel] = []
        func make(_ k: UpKind, _ title: String, _ detail: String, warn: Bool = false) -> RowModel {
            let n = buyCount(k)
            let c = cost(k, n: n)
            return RowModel(kind: k, title: title, level: "\(level(k))", detail: detail, warn: warn,
                            n: n, cost: c, canBuy: d.money >= c)
        }
        r.append(make(.speed, "ЛЕНТА", "до \(fmt(cap))/с" + msHint(d.speedLvl, every: 25)))
        r.append(make(.rate, "ПОТОК",
                      overloaded ? "лента не успевает: \(fmt(rate))/с" : "\(fmt(rate))/с" + msHint(d.rateLvl, every: 25),
                      warn: overloaded))
        r.append(make(.value, "ЦЕННОСТЬ", "база \(fmt(itemValue))" + msHint(d.valueLvl, every: 25)))
        for i in 0..<Game.stationCount {
            guard i == 0 || d.stations[i - 1] > 0 else { break }
            let l = d.stations[i]
            let n = buyCount(.station(i))
            let detail = l == 0
                ? "построить → ×2"
                : "×\(fmt(Game.stationMult(l))) → ×\(fmt(Game.stationMult(l + n)))"
            r.append(make(.station(i), "СТАНЦИЯ \(i + 1)", detail))
        }
        return r
    }

    // MARK: Prestige

    var chipsPotential: Int { Int(floor(sqrt(d.lifetime / 1e6))) }
    var pendingChips: Int { max(0, chipsPotential - d.chips) }
    var nextChipIn: Double {
        max(0, pow(Double(max(chipsPotential, d.chips) + 1), 2) * 1e6 - d.lifetime)
    }

    func prestige() {
        let p = pendingChips
        guard p > 0 else { return }
        d.chips += p
        d.money = 0
        d.speedLvl = 0
        d.rateLvl = 0
        d.valueLvl = 0
        d.stations = Array(repeating: 0, count: Game.stationCount)
        d.resets += 1
        items.removeAll()
        pops.removeAll()
        spawnAcc = 0
        medium.impactOccurred()
        save()
        objectWillChange.send()
    }

    // MARK: Input

    func tap(at p: CGPoint) {
        guard beltSize.width > 0 else { return }
        let geo = BeltGeo(size: beltSize)
        var best: Int? = nil
        var bestD: CGFloat = 30
        for (i, it) in items.enumerated() where it.golden {
            let q = geo.point(it.s)
            let dist = hypot(q.x - p.x, q.y - p.y)
            if dist < bestD { bestD = dist; best = i }
        }
        if let i = best {
            let it = items[i]
            var rest = 1.0
            for k in it.next..<Game.stationCount { rest *= Game.stationMult(d.stations[k]) }
            let reward = it.value * rest * 3
            d.money += reward
            d.lifetime += reward
            pops.append(Pop(text: "+" + fmt(reward), t: now, red: true, pos: geo.point(it.s)))
            items.remove(at: i)
            medium.impactOccurred()
            objectWillChange.send()
            return
        }
        if (items.last?.s ?? 1) >= Game.minSpacing {
            spawn(units: batch)
            soft.impactOccurred()
        }
    }

    // MARK: Persistence

    func checkOffline() {
        let t = Date().timeIntervalSince1970
        let elapsed = min(max(0, t - d.lastSeen), Game.offlineCap)
        d.lastSeen = t
        if elapsed > 60 {
            let e = income * elapsed * Game.offlineRate
            if e > 0 {
                d.money += e
                d.lifetime += e
                offlineEarned = e
            }
        }
    }

    func save() {
        saveAcc = 0
        d.lastSeen = Date().timeIntervalSince1970
        if let data = try? JSONEncoder().encode(d) {
            UserDefaults.standard.set(data, forKey: "save.v1")
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: "save.v1"),
              var s = try? JSONDecoder().decode(SaveData.self, from: data) else { return }
        if s.stations.count < Game.stationCount {
            s.stations += Array(repeating: 0, count: Game.stationCount - s.stations.count)
        }
        d = s
    }

    // MARK: Drawing

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        beltSize = size
        let geo = BeltGeo(size: size)
        let total = geo.total

        // moving track
        let spacing: CGFloat = 9
        let off = CGFloat((beltOffset * Double(total)).truncatingRemainder(dividingBy: Double(spacing)))
        var track = Path()
        var dd = off
        while dd < total {
            let p = geo.point(Double(dd / total))
            track.addEllipse(in: CGRect(x: p.x - 1.2, y: p.y - 1.2, width: 2.4, height: 2.4))
            dd += spacing
        }
        ctx.fill(track, with: .color(.white.opacity(0.22)))

        // source & sink
        let src = geo.point(0)
        ctx.stroke(Path(CGRect(x: src.x - 8, y: src.y - 8, width: 16, height: 16)),
                   with: .color(.white), lineWidth: 1.5)
        let sink = geo.point(1)
        ctx.fill(Path(CGRect(x: sink.x - 8, y: sink.y - 8, width: 16, height: 16)), with: .color(.white))

        // stations
        for k in 0..<Game.stationCount {
            let p = geo.point(Game.stationPos[k])
            let l = d.stations[k]
            let r: CGFloat = 12
            let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            if l > 0 {
                let flash = max(0, 1 - (now - flashes[k]) / 0.3)
                ctx.fill(Path(ellipseIn: rect), with: .color(.black))
                let c: Color = flash > 0 ? Color.nRed : .white
                ctx.stroke(Path(ellipseIn: rect), with: .color(c), lineWidth: 1.5)
                let label = "X" + fmt(Game.stationMult(l))
                let dot: CGFloat = 1.6
                let w = DotFont.width(label, dot: dot)
                ctx.fill(DotFont.path(label, at: CGPoint(x: p.x - w / 2, y: p.y - r - 7 * dot - 5), dot: dot),
                         with: .color(.white.opacity(0.8)))
            } else if k == 0 || d.stations[k - 1] > 0 {
                ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.3)),
                           style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }

        // items
        var white = Path()
        var red = Path()
        for it in items {
            let p = geo.point(it.s)
            let r: CGFloat = it.golden ? 5.5 : 4
            let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            if it.golden { red.addEllipse(in: rect) } else { white.addEllipse(in: rect) }
        }
        ctx.fill(white, with: .color(.white))
        ctx.fill(red, with: .color(Color.nRed))

        // pops
        for pop in pops {
            let age = now - pop.t
            var c = ctx
            c.opacity = max(0, 1 - age / 1.2)
            let base = pop.pos ?? CGPoint(x: sink.x + 16, y: sink.y - 10)
            let o = CGPoint(x: base.x, y: base.y - CGFloat(age) * 28)
            c.fill(DotFont.path(pop.text, at: o, dot: 2), with: .color(pop.red ? Color.nRed : .white))
        }
    }
}

// MARK: - Display link target

@MainActor
final class FrameTicker: NSObject {
    var onFrame: ((CADisplayLink) -> Void)?
    @objc func tick(_ l: CADisplayLink) { onFrame?(l) }
}

// MARK: - Belt geometry (serpentine)

struct BeltGeo {
    let size: CGSize
    let rows = 4
    let m: CGFloat = 30

    var R: CGFloat { max((size.height - 2 * m) / CGFloat(rows - 1) / 2, 1) }
    var xL: CGFloat { m + R }
    var xR: CGFloat { size.width - m - R }
    var S: CGFloat { max(xR - xL, 1) }
    var arc: CGFloat { .pi * R }
    var total: CGFloat { CGFloat(rows) * S + CGFloat(rows - 1) * arc }
    func y(_ r: Int) -> CGFloat { m + CGFloat(r) * 2 * R }

    func point(_ s: Double) -> CGPoint {
        var d = CGFloat(min(max(s, 0), 1)) * total
        for r in 0..<rows {
            let ltr = r % 2 == 0
            if d <= S || r == rows - 1 {
                let dx = min(d, S)
                return CGPoint(x: ltr ? xL + dx : xR - dx, y: y(r))
            }
            d -= S
            if d <= arc {
                let a = d / R
                let cy = y(r) + R
                if ltr {
                    return CGPoint(x: xR + R * sin(a), y: cy - R * cos(a))
                } else {
                    return CGPoint(x: xL - R * sin(a), y: cy - R * cos(a))
                }
            }
            d -= arc
        }
        return .zero
    }
}

// MARK: - Formatting

private let suffixes: [String] = {
    var s = ["", "K", "M", "B", "T"]
    let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    for a in letters { for b in letters { s.append(String(a) + String(b)) } }
    return s
}()

func fmt(_ v: Double) -> String {
    if v.isNaN || v.isInfinite { return "INF" }
    if v < 1000 {
        if v < 10 && v != v.rounded(.down) { return String(format: "%.1f", v) }
        return String(format: "%.0f", v.rounded(.down))
    }
    var e = 0
    var x = v
    while x >= 1000 && e < suffixes.count - 1 { x /= 1000; e += 1 }
    let num: String
    if x < 10 { num = String(format: "%.2f", x) }
    else if x < 100 { num = String(format: "%.1f", x) }
    else { num = String(format: "%.0f", x.rounded(.down)) }
    return num + suffixes[e]
}

extension Color {
    static let nRed = Color(red: 0.843, green: 0.098, blue: 0.129)
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}
