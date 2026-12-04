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
    case shop, chips, gems, tasks, info
    var label: String {
        switch self {
        case .shop: return "ЦЕХ"
        case .chips: return "ЧИПЫ"
        case .gems: return "ГЕМЫ"
        case .tasks: return "ЗАДАЧИ"
        case .info: return "ИНФО"
        }
    }
}

/// What a station does to the dots passing through it.
enum StationType: Int, CaseIterable {
    case mult, paint, clone, crate

    var title: String {
        switch self {
        case .mult: return "МНОЖИТЕЛЬ"
        case .paint: return "КРАСКА"
        case .clone: return "КЛОН"
        case .crate: return "КОНТЕЙНЕР"
        }
    }

    var chip: String {
        switch self {
        case .mult: return "×"
        case .paint: return "КРАСКА"
        case .clone: return "КЛОН"
        case .crate: return "ЯЩИК"
        }
    }

    var blurb: String {
        switch self {
        case .mult: return "умножает цену каждой точки"
        case .paint: return "красит точки: красные дороже и ловятся тапом"
        case .clone: return "делает копии точек, копии идут дальше"
        case .crate: return "пакует 5 точек в ящик и умножает его"
        }
    }

    /// Relative price compared with a plain multiplier.
    var costMult: Double {
        switch self {
        case .mult: return 1
        case .paint: return 1.5
        case .clone: return 0.6
        case .crate: return 3
        }
    }
}

struct Item {
    var s: Double
    var value: Double
    var next: Int = 0
    var golden: Bool = false
    var gem: Bool = false
    var crate: Bool = false
    var lane: Int = 0
    var pulse: Double = -10
    var dead: Bool = false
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
    var spawnCount: Int = 0
    var beltOffset: Double = 0
    var lastPop: Double = -10
    var sellFlash: Double = -10
    var crateBuf = [Double](repeating: 0, count: 8)
    var crateCnt = [Int](repeating: 0, count: 8)
    var crateGold = [Bool](repeating: false, count: 8)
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
    var stationType: StationType? = nil
    var built: Bool = true
    var id: UpKind { kind }
}

enum OrderKind: Int, CaseIterable {
    case red, earn, taps
}

struct Order {
    let kind: OrderKind
    let target: Double
    var progress: Double
    let deadline: Double
    let reward: Double

    var title: String {
        switch kind {
        case .red: return "Поймай красных: \(Int(target))"
        case .earn: return "Заработай \(fmt(target))"
        case .taps: return "Тапни по ленте \(Int(target)) раз"
        }
    }
}

struct DailyInfo: Equatable {
    let streak: Int
    let gems: Int
}

// MARK: - Save

struct LineState: Codable {
    var speedLvl: Int = 0
    var rateLvl: Int = 0
    var valueLvl: Int = 0
    var stations: [Int] = Array(repeating: 0, count: 8)
    var types: [Int] = Array(repeating: 0, count: 8)
    var lanes: Int = 1
}

extension LineState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? def
        }
        self.init()
        speedLvl = get(.speedLvl, 0)
        rateLvl = get(.rateLvl, 0)
        valueLvl = get(.valueLvl, 0)
        stations = get(.stations, Array(repeating: 0, count: 8))
        types = get(.types, Array(repeating: 0, count: 8))
        lanes = get(.lanes, 1)
    }

    func type(_ i: Int) -> StationType { StationType(rawValue: types[i]) ?? .mult }
}

struct SaveData: Codable {
    var money: Double = 0
    var lifetime: Double = 0
    var runLifetime: Double = 0  // earned since the last prestige
    var chips: Int = 0          // chips earned in total (give the passive bonus)
    var chipsSpent: Int = 0
    var gems: Int = 0
    var gemsTotal: Int = 0
    var gemShop: [Int] = Array(repeating: 0, count: GemItem.allCases.count)
    var themesOwned: [Int] = [0]
    var theme: Int = 0
    var lines: [LineState] = [LineState()]
    var currentLine: Int = 0
    var shop: [Int] = Array(repeating: 0, count: ShopItem.allCases.count)
    var autoShopOn: Bool = true
    var autoStationsOn: Bool = true
    var autoTurboOn: Bool = true
    var achieved: [String] = []
    var lastSeen: Double = Date().timeIntervalSince1970
    var lastDaily: Int = 0
    var dailyStreak: Int = 0
    var buyMode: Int = 0
    var resets: Int = 0
    var playTime: Double = 0
    var itemsSold: Double = 0
    var goldenCaught: Int = 0
    var turbosUsed: Int = 0
    var turboCharge: Double = 0
    var ordersDone: Int = 0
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
        gems = get(.gems, 0)
        gemsTotal = get(.gemsTotal, 0)
        gemShop = get(.gemShop, [Int]())
        themesOwned = get(.themesOwned, [0])
        theme = get(.theme, 0)
        lines = get(.lines, [LineState()])
        currentLine = get(.currentLine, 0)
        shop = get(.shop, [Int]())
        autoShopOn = get(.autoShopOn, true)
        autoStationsOn = get(.autoStationsOn, true)
        autoTurboOn = get(.autoTurboOn, true)
        achieved = get(.achieved, [String]())
        lastSeen = get(.lastSeen, Date().timeIntervalSince1970)
        lastDaily = get(.lastDaily, 0)
        dailyStreak = get(.dailyStreak, 0)
        buyMode = get(.buyMode, 0)
        resets = get(.resets, 0)
        playTime = get(.playTime, 0.0)
        itemsSold = get(.itemsSold, 0.0)
        goldenCaught = get(.goldenCaught, 0)
        turbosUsed = get(.turbosUsed, 0)
        turboCharge = get(.turboCharge, 0.0)
        ordersDone = get(.ordersDone, 0)
        bestIncome = get(.bestIncome, 0.0)
        taps = get(.taps, 0)
        haptics = get(.haptics, true)
    }

    /// Makes sure arrays have the expected sizes after loading an older save.
    mutating func normalize() {
        if lines.isEmpty { lines = [LineState()] }
        for i in lines.indices {
            if lines[i].stations.count < 8 {
                lines[i].stations += Array(repeating: 0, count: 8 - lines[i].stations.count)
            }
            if lines[i].types.count < 8 {
                lines[i].types += Array(repeating: 0, count: 8 - lines[i].types.count)
            }
            lines[i].lanes = min(max(lines[i].lanes, 1), 3)
        }
        if shop.count < ShopItem.allCases.count {
            shop += Array(repeating: 0, count: ShopItem.allCases.count - shop.count)
        }
        if gemShop.count < GemItem.allCases.count {
            gemShop += Array(repeating: 0, count: GemItem.allCases.count - gemShop.count)
        }
        if !themesOwned.contains(0) { themesOwned.insert(0, at: 0) }
        if !themesOwned.contains(theme) { theme = 0 }
        currentLine = min(max(currentLine, 0), lines.count - 1)
    }
}

/// Save format of version 0.1, migrated on first launch of a newer version.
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

// MARK: - Gem shop (gems are only earned, never sold)

enum GemItem: Int, CaseIterable {
    case premium, autoTurbo, magnet, lane3, keepLine, warp, instantTurbo

    var title: String {
        switch self {
        case .premium: return "ДВОЙНОЙ ДОХОД"
        case .autoTurbo: return "АВТОТУРБО"
        case .magnet: return "МАГНИТ ГЕМОВ"
        case .lane3: return "ТРЕТЬЯ ЛЕНТА"
        case .keepLine: return "ВТОРАЯ ЛИНИЯ НАВСЕГДА"
        case .warp: return "СКАЧОК ВРЕМЕНИ"
        case .instantTurbo: return "ЗАРЯД ТУРБО"
        }
    }

    /// 0 means it can be bought any number of times.
    var maxLevel: Int {
        switch self {
        case .premium: return 3
        case .autoTurbo, .lane3, .keepLine: return 1
        case .magnet: return 3
        case .warp, .instantTurbo: return 0
        }
    }

    func cost(level l: Int) -> Int {
        switch self {
        case .premium: return 15 * (1 << min(l, 10))
        case .autoTurbo: return 10
        case .magnet: return 6 * (1 << min(l, 10))
        case .lane3: return 12
        case .keepLine: return 20
        case .warp: return 3
        case .instantTurbo: return 1
        }
    }

    func detail(level l: Int) -> String {
        switch self {
        case .premium:
            return l >= maxLevel ? "весь доход ×\(1 << l)" : "весь доход ×\(1 << l) → ×\(1 << (l + 1)), навсегда"
        case .autoTurbo: return "турбо включается само, как только зарядится"
        case .magnet: return l >= maxLevel ? "ромбы появляются в \(l + 1) раза чаще" : "ромбы в \(l + 1) → \(l + 2) раза чаще"
        case .lane3: return "открывает третью параллельную ленту на линиях"
        case .keepLine: return "после перезапуска линия 2 уже открыта"
        case .warp: return "сразу получить доход за 2 часа"
        case .instantTurbo: return "мгновенно заполнить шкалу турбо"
        }
    }
}

struct ThemeDef {
    let name: String
    let color: Color
    let darkText: Bool
}

let themes: [ThemeDef] = [
    ThemeDef(name: "КРАСНЫЙ", color: Color(red: 0.843, green: 0.098, blue: 0.129), darkText: false),
    ThemeDef(name: "БЕЛЫЙ", color: Color(white: 0.93), darkText: true),
    ThemeDef(name: "ОРАНЖЕВЫЙ", color: Color(red: 1.0, green: 0.42, blue: 0.08), darkText: false),
    ThemeDef(name: "ЗЕЛЁНЫЙ", color: Color(red: 0.16, green: 0.82, blue: 0.42), darkText: true),
    ThemeDef(name: "СИНИЙ", color: Color(red: 0.22, green: 0.48, blue: 1.0), darkText: false),
    ThemeDef(name: "ФИОЛЕТОВЫЙ", color: Color(red: 0.62, green: 0.36, blue: 1.0), darkText: false),
]
let themeCost = 5

/// Index of the active accent theme; set by the game.
var accentIndex = 0

// MARK: - Achievements

enum AchKind {
    case lifetime, stationsBuilt, stationMax, stationsMaxed, speedLvl, rateLvl, valueLvl, golden, lines, resets,
         turbos, income, gems, orders, lanes, typesUsed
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
    a.append(Ach(id: "types4", kind: .typesUsed, target: 4, title: "Построить все 4 типа станций"))
    for (i, t) in [25.0, 50, 100].enumerated() {
        a.append(Ach(id: "sp\(i)", kind: .speedLvl, target: t, title: "Лента уровня \(Int(t))"))
        a.append(Ach(id: "rt\(i)", kind: .rateLvl, target: t, title: "Поток уровня \(Int(t))"))
        a.append(Ach(id: "vl\(i)", kind: .valueLvl, target: t, title: "Ценность уровня \(Int(t))"))
    }
    for (i, t) in [1.0, 25, 250].enumerated() {
        a.append(Ach(id: "gd\(i)", kind: .golden, target: t, title: "Поймать красных: \(Int(t))"))
    }
    for (i, t) in [2.0, 3].enumerated() {
        a.append(Ach(id: "lane\(i)", kind: .lanes, target: t, title: "Лент на одной линии: \(Int(t))"))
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
    for (i, t) in [1.0, 10, 50].enumerated() {
        a.append(Ach(id: "or\(i)", kind: .orders, target: t, title: "Выполнить заказов: \(Int(t))"))
    }
    for (i, t) in [5.0, 25, 100].enumerated() {
        a.append(Ach(id: "gm\(i)", kind: .gems, target: t, title: "Собрать гемов: \(Int(t))"))
    }
    return a
}()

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

    /// Point shifted sideways from the belt centre line (for parallel lanes).
    func point(_ s: Double, offset o: CGFloat) -> CGPoint {
        let p = point(s)
        if o == 0 { return p }
        let a = point(max(0, s - 0.0015))
        let b = point(min(1, s + 0.0015))
        var tx = b.x - a.x
        var ty = b.y - a.y
        let len = max(hypot(tx, ty), 0.0001)
        tx /= len
        ty /= len
        return CGPoint(x: p.x - ty * o, y: p.y + tx * o)
    }

    static func laneOffsets(_ n: Int) -> [CGFloat] {
        switch n {
        case 2: return [-6, 6]
        case 3: return [-10, 0, 10]
        default: return [0]
        }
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
    /// The accent colour of the current theme (red by default).
    static var nRed: Color { themes[min(max(accentIndex, 0), themes.count - 1)].color }
    /// Text colour that reads well on top of the accent colour.
    static var onAccent: Color { themes[min(max(accentIndex, 0), themes.count - 1)].darkText ? .black : .white }
}

extension Font {
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

struct Diamond: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }
}
