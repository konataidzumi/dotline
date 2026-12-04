import Foundation
import SwiftUI

// MARK: - Basic types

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

enum PanelTab: Int, CaseIterable {
    case shop, chips, tasks, info
    var label: String {
        switch self {
        case .shop: return "ЦЕХ"
        case .chips: return "ЧИПЫ"
        case .tasks: return "ЗАДАЧИ"
        case .info: return "ИНФО"
        }
    }
}

struct Item {
    var s: Double
    var value: Double
    var next: Int
    var golden: Bool
    var pulse: Double
}

struct Pop {
    var text: String
    var t: Double
    var red: Bool
    var pos: CGPoint?
}

struct LineRuntime {
    var items: [Item] = []
    var pops: [Pop] = []
    var flashes = [Double](repeating: -10, count: 8)
    var spawnAcc: Double = 0
    var beltOffset: Double = 0
    var lastPop: Double = -10
    var sellFlash: Double = -10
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
    let maxed: Bool
    var id: UpKind { kind }
}

// MARK: - Save

struct LineState: Codable {
    var speedLvl: Int = 0
    var rateLvl: Int = 0
    var valueLvl: Int = 0
    var stations: [Int] = Array(repeating: 0, count: 8)
}

struct SaveData: Codable {
    var money: Double = 0
    var lifetime: Double = 0
    var runLifetime: Double = 0  // earned since the last prestige
    var chips: Int = 0          // chips earned in total (give the passive bonus)
    var chipsSpent: Int = 0
    var lines: [LineState] = [LineState()]
    var currentLine: Int = 0
    var shop: [Int] = Array(repeating: 0, count: ShopItem.allCases.count)
    var autoShopOn: Bool = true
    var autoStationsOn: Bool = true
    var achieved: [String] = []
    var lastSeen: Double = Date().timeIntervalSince1970
    var buyMode: Int = 0
    var resets: Int = 0
    var playTime: Double = 0
    var itemsSold: Double = 0
    var goldenCaught: Int = 0
    var turbosUsed: Int = 0
    var turboCharge: Double = 0
    var bestIncome: Double = 0
    var taps: Int = 0
    var haptics: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? def
        }
        money = get(.money, 0.0)
        lifetime = get(.lifetime, 0.0)
        runLifetime = get(.runLifetime, lifetime)
        chips = get(.chips, 0)
        chipsSpent = get(.chipsSpent, 0)
        lines = get(.lines, [LineState()])
        currentLine = get(.currentLine, 0)
        shop = get(.shop, [Int]())
        autoShopOn = get(.autoShopOn, true)
        autoStationsOn = get(.autoStationsOn, true)
        achieved = get(.achieved, [String]())
        lastSeen = get(.lastSeen, Date().timeIntervalSince1970)
        buyMode = get(.buyMode, 0)
        resets = get(.resets, 0)
        playTime = get(.playTime, 0.0)
        itemsSold = get(.itemsSold, 0.0)
        goldenCaught = get(.goldenCaught, 0)
        turbosUsed = get(.turbosUsed, 0)
        turboCharge = get(.turboCharge, 0.0)
        bestIncome = get(.bestIncome, 0.0)
        taps = get(.taps, 0)
        haptics = get(.haptics, true)
    }

    /// Makes sure arrays have the expected sizes after loading an older save.
    mutating func normalize() {
        if lines.isEmpty { lines = [LineState()] }
        for i in lines.indices where lines[i].stations.count < 8 {
            lines[i].stations += Array(repeating: 0, count: 8 - lines[i].stations.count)
        }
        if shop.count < ShopItem.allCases.count {
            shop += Array(repeating: 0, count: ShopItem.allCases.count - shop.count)
        }
        currentLine = min(max(currentLine, 0), lines.count - 1)
    }
}

/// Save format of version 0.1, migrated on first launch of 0.2.
struct SaveV1: Decodable {
    var money: Double
    var lifetime: Double
    var chips: Int
    var speedLvl: Int
    var rateLvl: Int
    var valueLvl: Int
    var stations: [Int]
    var resets: Int
}

// MARK: - Chip shop

enum ShopItem: Int, CaseIterable {
    case autoShop, autoStations, offlineEff, offlineCap, startCash, golden, stationDiscount, turboPower

    var title: String {
        switch self {
        case .autoShop: return "АВТОМАТИКА"
        case .autoStations: return "АВТОСТАНЦИИ"
        case .offlineEff: return "НОЧНАЯ СМЕНА"
        case .offlineCap: return "ДЛИННАЯ СМЕНА"
        case .startCash: return "СТАРТОВЫЙ КАПИТАЛ"
        case .golden: return "КРАСНЫЕ ТОЧКИ"
        case .stationDiscount: return "ДЕШЁВЫЕ СТАНЦИИ"
        case .turboPower: return "ТУРБО+"
        }
    }

    var maxLevel: Int {
        switch self {
        case .autoShop, .autoStations: return 1
        case .offlineEff: return 5
        case .offlineCap: return 4
        case .startCash: return 10
        case .golden: return 10
        case .stationDiscount: return 5
        case .turboPower: return 5
        }
    }

    var baseCost: Int {
        switch self {
        case .autoShop: return 2
        case .autoStations: return 5
        case .offlineEff: return 1
        case .offlineCap: return 2
        case .startCash: return 1
        case .golden: return 1
        case .stationDiscount: return 3
        case .turboPower: return 2
        }
    }

    func cost(level l: Int) -> Int { baseCost * (1 << min(l, 20)) }

    func detail(level l: Int) -> String {
        let maxed = l >= maxLevel
        switch self {
        case .autoShop:
            return maxed ? "сам качает ленту, поток и ценность" : "будет сам качать ленту, поток и ценность"
        case .autoStations:
            return maxed ? "сам строит и качает станции" : "будет сам строить и качать станции"
        case .offlineEff:
            return maxed ? "офлайн \(50 + 10 * l)%" : "офлайн \(50 + 10 * l)% → \(60 + 10 * l)%"
        case .offlineCap:
            return maxed ? "офлайн до \(8 + 4 * l) ч" : "офлайн до \(8 + 4 * l) ч → \(12 + 4 * l) ч"
        case .startCash:
            return maxed ? "старт с \(fmt(ShopItem.startCash(l)))" : "старт с \(fmt(ShopItem.startCash(l))) → \(fmt(ShopItem.startCash(l + 1)))"
        case .golden:
            return maxed ? "красные ×\(7 + 3 * l), чаще" : "красные ×\(7 + 3 * l) → ×\(10 + 3 * l), чаще"
        case .stationDiscount:
            return maxed ? "рост цены станций −\(4 * l)%" : "рост цены станций −\(4 * l)% → −\(4 * l + 4)%"
        case .turboPower:
            return maxed ? "турбо ×\(3 + l) на \(30 + 6 * l) с" : "турбо ×\(3 + l) → ×\(4 + l), дольше"
        }
    }

    static func startCash(_ l: Int) -> Double { l == 0 ? 0 : 100 * pow(25, Double(l - 1)) }
}

// MARK: - Achievements

enum AchKind {
    case lifetime, stationsBuilt, stationMax, stationsMaxed, speedLvl, rateLvl, valueLvl, golden, lines, resets, turbos, income
}

struct Ach: Identifiable {
    let id: String
    let kind: AchKind
    let target: Double
    let title: String
}

let achievements: [Ach] = {
    var a: [Ach] = []
    for (i, t) in [1e3, 1e6, 1e9, 1e12, 1e15, 1e18, 1e21].enumerated() {
        a.append(Ach(id: "life\(i)", kind: .lifetime, target: t, title: "Заработать \(fmt(t))"))
    }
    for (i, t) in [1e2, 1e5, 1e8, 1e11].enumerated() {
        a.append(Ach(id: "inc\(i)", kind: .income, target: t, title: "Доход \(fmt(t))/с"))
    }
    for (i, t) in [1.0, 4, 8].enumerated() {
        a.append(Ach(id: "st\(i)", kind: .stationsBuilt, target: t, title: "Станций на линии: \(Int(t))"))
    }
    for (i, t) in [5.0, 10].enumerated() {
        a.append(Ach(id: "stm\(i)", kind: .stationMax, target: t, title: "Станция уровня \(Int(t))"))
    }
    a.append(Ach(id: "stall", kind: .stationsMaxed, target: 8, title: "Все 8 станций на максимуме"))
    for (i, t) in [25.0, 50, 100].enumerated() {
        a.append(Ach(id: "sp\(i)", kind: .speedLvl, target: t, title: "Лента уровня \(Int(t))"))
        a.append(Ach(id: "rt\(i)", kind: .rateLvl, target: t, title: "Поток уровня \(Int(t))"))
        a.append(Ach(id: "vl\(i)", kind: .valueLvl, target: t, title: "Ценность уровня \(Int(t))"))
    }
    for (i, t) in [1.0, 25, 250].enumerated() {
        a.append(Ach(id: "gd\(i)", kind: .golden, target: t, title: "Поймать красных: \(Int(t))"))
    }
    for (i, t) in [2.0, 3, 4].enumerated() {
        a.append(Ach(id: "ln\(i)", kind: .lines, target: t, title: "Открыть линию \(Int(t))"))
    }
    for (i, t) in [1.0, 5, 20].enumerated() {
        a.append(Ach(id: "rs\(i)", kind: .resets, target: t, title: "Перезапусков: \(Int(t))"))
    }
    for (i, t) in [1.0, 25].enumerated() {
        a.append(Ach(id: "tb\(i)", kind: .turbos, target: t, title: "Включить турбо: \(Int(t))"))
    }
    return a
}()

// MARK: - Belt geometry (serpentine)

struct BeltGeo {
    let size: CGSize
    let rows = 4
    let m: CGFloat = 28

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

// MARK: - Formatting & style

private let suffixes: [String] = {
    var s = ["", "K", "M", "B", "T"]
    let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    for a in letters { for b in letters { s.append(String(a) + String(b)) } }
    return s
}()

func fmt(_ v: Double) -> String {
    if v.isNaN || v.isInfinite { return "INF" }
    if v < 0 { return "-" + fmt(-v) }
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

func fmtTime(_ t: Double) -> String {
    let s = Int(t)
    if s < 60 { return "\(s) с" }
    if s < 3600 { return "\(s / 60) мин" }
    if s < 86400 { return "\(s / 3600) ч \(s % 3600 / 60) мин" }
    return "\(s / 86400) д \(s % 86400 / 3600) ч"
}

extension Color {
    static let nRed = Color(red: 0.843, green: 0.098, blue: 0.129)
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}
