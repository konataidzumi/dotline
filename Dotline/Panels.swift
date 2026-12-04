import SwiftUI

// MARK: - Container

struct PanelView: View {
    @ObservedObject var game: Game

    var body: some View {
        VStack(spacing: 0) {
            TabBar(game: game)
                .padding(.horizontal, 12)
            Divider_()
            switch game.tab {
            case .shop: ShopPanel(game: game)
            case .chips: ChipsPanel(game: game)
            case .tasks: TasksPanel(game: game)
            case .info: InfoPanel(game: game)
            }
        }
    }
}

struct Divider_: View {
    var opacity: Double = 0.12
    var body: some View {
        Rectangle().fill(Color.white.opacity(opacity)).frame(height: 1)
    }
}

struct TabBar: View {
    @ObservedObject var game: Game

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PanelTab.allCases, id: \.self) { t in
                Button {
                    game.tab = t
                } label: {
                    VStack(spacing: 5) {
                        Text(t.label)
                            .font(.mono(11, .bold))
                            .tracking(1)
                            .foregroundColor(game.tab == t ? .white : .white.opacity(0.35))
                        Circle()
                            .fill(dotColor(t))
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func dotColor(_ t: PanelTab) -> Color {
        if badge(t) { return .nRed }
        return game.tab == t ? .white : .clear
    }

    private func badge(_ t: PanelTab) -> Bool {
        switch t {
        case .chips: return game.pendingChips > 0 || game.anyShopAffordable
        default: return false
        }
    }
}

struct SectionTitle: View {
    let text: String
    var color: Color = .white.opacity(0.45)
    var body: some View {
        Text(text)
            .font(.mono(11, .medium))
            .tracking(1.5)
            .foregroundColor(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 6)
    }
}

struct PillButton: View {
    let enabled: Bool
    var red: Bool = false
    let action: () -> Void
    let content: AnyView

    var body: some View {
        Button(action: action) {
            content
                .frame(minWidth: 88, minHeight: 42)
                .background(enabled ? (red ? Color.nRed : Color.white) : Color.clear)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(enabled ? 0 : 0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct DotToggle: View {
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule()
                    .stroke(Color.white.opacity(0.3), lineWidth: 1)
                Circle()
                    .fill(on ? Color.nRed : Color.white.opacity(0.4))
                    .frame(width: 16, height: 16)
                    .padding(4)
            }
            .frame(width: 46, height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - ЦЕХ

struct ShopPanel: View {
    @ObservedObject var game: Game

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("ЛИНИЯ \(game.cur + 1)")
                    .font(.mono(11, .medium))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.45))
                Text("\(fmt(game.lineIncome(game.cur) * game.globalMult))/с")
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.3))
                Spacer()
                HStack(spacing: 0) {
                    ForEach(BuyMode.allCases, id: \.self) { m in
                        Button {
                            game.buyMode = m
                        } label: {
                            Text(m.label)
                                .font(.mono(11, .bold))
                                .foregroundColor(game.buyMode == m ? .black : .white.opacity(0.6))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(game.buyMode == m ? Color.white : Color.clear)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 8)

            Divider_(opacity: 0.08)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(game.rows) { row in
                        UpgradeRowView(row: row) { game.buy(row.kind) }
                        Divider_(opacity: 0.08).padding(.horizontal, 22)
                    }
                    if let c = game.nextLineCost {
                        NewLineRow(index: game.d.lines.count, cost: c, canBuy: game.d.money >= c) {
                            game.unlockLine()
                        }
                    }
                }
                .padding(.bottom, 30)
            }
        }
    }
}

struct UpgradeRowView: View {
    let row: RowModel
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(row.title)
                        .font(.mono(13, .semibold))
                        .foregroundColor(.white)
                    Text(row.level)
                        .font(.mono(11))
                        .foregroundColor(.white.opacity(0.4))
                }
                Text(row.detail)
                    .font(.mono(11))
                    .foregroundColor(row.warn ? .nRed : .white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            if row.maxed {
                Text("МАКС")
                    .font(.mono(11, .bold))
                    .foregroundColor(.white.opacity(0.3))
                    .frame(minWidth: 88, minHeight: 42)
            } else {
            PillButton(enabled: row.canBuy, action: action, content: AnyView(
                VStack(spacing: 3) {
                    DotText(fmt(row.cost), dot: 2, color: row.canBuy ? .black : .white.opacity(0.35))
                    if row.n > 1 {
                        Text("+\(row.n)")
                            .font(.mono(9, .bold))
                            .foregroundColor(row.canBuy ? .black.opacity(0.55) : .white.opacity(0.3))
                    }
                }
            ))
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
    }
}

struct NewLineRow: View {
    let index: Int
    let cost: Double
    let canBuy: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("НОВАЯ ЛИНИЯ \(index + 1)")
                    .font(.mono(13, .semibold))
                    .foregroundColor(.nRed)
                Text("точки дороже ×\(fmt(Game.lineValueMult(index))) · работает параллельно")
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            PillButton(enabled: canBuy, red: true, action: action, content: AnyView(
                DotText(fmt(cost), dot: 2, color: canBuy ? .white : .white.opacity(0.35))
            ))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }
}

// MARK: - ЧИПЫ

struct ChipsPanel: View {
    @ObservedObject var game: Game
    @State private var confirmReset = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                prestige
                Divider_(opacity: 0.08).padding(.horizontal, 22)

                if game.shopLevel(.autoShop) > 0 || game.shopLevel(.autoStations) > 0 {
                    SectionTitle(text: "АВТОМАТИКА")
                    if game.shopLevel(.autoShop) > 0 {
                        toggleRow("Лента, поток, ценность", on: game.d.autoShopOn) {
                            game.setAuto(shop: !game.d.autoShopOn)
                        }
                    }
                    if game.shopLevel(.autoStations) > 0 {
                        toggleRow("Станции", on: game.d.autoStationsOn) {
                            game.setAuto(stations: !game.d.autoStationsOn)
                        }
                    }
                    Text("тратит не больше половины денег за покупку")
                        .font(.mono(10))
                        .foregroundColor(.white.opacity(0.3))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 6)
                }

                SectionTitle(text: "МАГАЗИН ЧИПОВ · СВОБОДНО \(game.freeChips)")
                ForEach(ShopItem.allCases, id: \.self) { s in
                    shopRow(s)
                    Divider_(opacity: 0.08).padding(.horizontal, 22)
                }
            }
            .padding(.bottom, 30)
        }
        .alert("Перезапустить фабрику?", isPresented: $confirmReset) {
            Button("Отмена", role: .cancel) {}
            Button("Перезапуск", role: .destructive) { game.prestige() }
        } message: {
            Text("Деньги, линии и улучшения обнулятся. Получишь чипов: \(game.pendingChips). Задачи и магазин чипов останутся.")
        }
    }

    private var prestige: some View {
        let pending = game.pendingChips
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ПЕРЕЗАПУСК")
                    .font(.mono(13, .semibold))
                    .foregroundColor(.nRed)
                Spacer()
                Text("всего: \(game.d.chips) · ×\(fmtMult(game.chipBonus))")
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.5))
            }
            Text("Сбрось фабрику и получи чипы. Чем больше заработал за партию, тем больше чипов: 1B даёт 1, 1T даёт 16, 1AA даёт 49. Каждый чип навсегда даёт +10% к доходу, даже если потратить его в магазине.")
                .font(.mono(11))
                .foregroundColor(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            Text(pending > 0 ? "готово чипов: \(pending)" : "следующий чип через \(fmt(game.nextChipIn))")
                .font(.mono(11))
                .foregroundColor(.white.opacity(0.75))
            Button {
                confirmReset = true
            } label: {
                Text(pending > 0 ? "ПЕРЕЗАПУСТИТЬ  +\(pending)" : "ПОКА РАНО")
                    .font(.mono(12, .bold))
                    .foregroundColor(pending > 0 ? .white : .white.opacity(0.3))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(pending > 0 ? Color.nRed : Color.clear)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(pending > 0 ? 0 : 0.2), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(pending == 0)
            .padding(.top, 4)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    private func toggleRow(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.mono(12))
                .foregroundColor(.white)
            Spacer()
            DotToggle(on: on, action: action)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
    }

    private func shopRow(_ s: ShopItem) -> some View {
        let l = game.shopLevel(s)
        let maxed = l >= s.maxLevel
        let can = game.canBuyShop(s)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(s.title)
                        .font(.mono(13, .semibold))
                        .foregroundColor(.white)
                    Text("\(l)/\(s.maxLevel)")
                        .font(.mono(11))
                        .foregroundColor(.white.opacity(0.4))
                }
                Text(s.detail(level: l))
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            if maxed {
                Text("МАКС")
                    .font(.mono(11, .bold))
                    .foregroundColor(.white.opacity(0.3))
                    .frame(minWidth: 88)
            } else {
                PillButton(enabled: can, red: true, action: { game.buyShop(s) }, content: AnyView(
                    VStack(spacing: 2) {
                        DotText("\(game.shopCost(s))", dot: 2, color: can ? .white : .white.opacity(0.35))
                        Text("чип.")
                            .font(.mono(9, .bold))
                            .foregroundColor(can ? .white.opacity(0.7) : .white.opacity(0.3))
                    }
                ))
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
    }
}

// MARK: - ЗАДАЧИ

struct TasksPanel: View {
    @ObservedObject var game: Game

    var body: some View {
        let done = game.d.achieved.count
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    DotText("\(done)/\(achievements.count)", dot: 3)
                    Spacer()
                    Text("каждая задача +5% к доходу · сейчас ×\(fmtMult(game.achBonus))")
                        .font(.mono(10))
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                Divider_(opacity: 0.08).padding(.horizontal, 22)

                ForEach(sortedAchievements) { a in
                    achRow(a)
                    Divider_(opacity: 0.06).padding(.horizontal, 22)
                }
            }
            .padding(.bottom, 30)
        }
    }

    private var sortedAchievements: [Ach] {
        let open = achievements.filter { !game.isDone($0) }
        let closed = achievements.filter { game.isDone($0) }
        return open + closed
    }

    private func achRow(_ a: Ach) -> some View {
        let done = game.isDone(a)
        let v = game.achValue(a.kind)
        let p = done ? 1 : min(1, max(0, progress(v, a)))
        return HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.white.opacity(done ? 0 : 0.3), lineWidth: 1)
                if done { Circle().fill(Color.nRed) }
            }
            .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 6) {
                Text(a.title)
                    .font(.mono(12, done ? .regular : .semibold))
                    .foregroundColor(done ? .white.opacity(0.4) : .white)
                if !done {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Capsule().fill(Color.white.opacity(0.8)).frame(width: max(2, g.size.width * CGFloat(p)))
                        }
                    }
                    .frame(height: 3)
                }
            }
            Spacer(minLength: 8)
            Text(done ? "готово" : "\(fmt(v)) / \(fmt(a.target))")
                .font(.mono(10))
                .foregroundColor(.white.opacity(done ? 0.3 : 0.5))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
    }

    /// Money-like goals grow exponentially, so their bar uses a log scale.
    private func progress(_ v: Double, _ a: Ach) -> Double {
        switch a.kind {
        case .lifetime, .income:
            guard v > 1 else { return 0 }
            return log10(v) / log10(a.target)
        default:
            return v / a.target
        }
    }
}

// MARK: - ИНФО

struct InfoPanel: View {
    @ObservedObject var game: Game
    @State private var confirmWipe = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                SectionTitle(text: "СТАТИСТИКА")
                stat("В игре", fmtTime(game.d.playTime))
                stat("Заработано всего", fmt(game.d.lifetime))
                stat("За эту партию", fmt(game.d.runLifetime))
                stat("Лучший доход", fmt(game.d.bestIncome) + "/с")
                stat("Продано точек", fmt(game.d.itemsSold))
                stat("Поймано красных", "\(game.d.goldenCaught)")
                stat("Турбо включено", "\(game.d.turbosUsed)")
                stat("Перезапусков", "\(game.d.resets)")
                stat("Тапов по ленте", "\(game.d.taps)")

                SectionTitle(text: "МНОЖИТЕЛИ")
                stat("Чипы", "×" + fmtMult(game.chipBonus))
                stat("Задачи", "×" + fmtMult(game.achBonus))
                stat("Офлайн", "\(Int(game.offlineEff * 100))% до \(Int(game.offlineCap / 3600)) ч")

                SectionTitle(text: "НАСТРОЙКИ")
                HStack {
                    Text("Вибрация")
                        .font(.mono(12))
                        .foregroundColor(.white)
                    Spacer()
                    DotToggle(on: game.d.haptics) { game.setHaptics(!game.d.haptics) }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 8)
                Button {
                    confirmWipe = true
                } label: {
                    Text("Стереть весь прогресс")
                        .font(.mono(12))
                        .foregroundColor(.nRed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)

                SectionTitle(text: "КАК ИГРАТЬ")
                Text("""
                Точки едут по ленте и проходят станции, каждая умножает их цену. В конце ленты точка продаётся.

                Поток упирается в скорость ленты: если горит «ЛЕНТА НЕ УСПЕВАЕТ», качай ленту.

                Тапни по красной точке, чтобы забрать её сразу втрое дороже. Тапы и красные точки заряжают турбо.

                Свайп по ленте влево и вправо переключает линии. Все линии работают одновременно.

                Станция при постройке даёт ×2, каждый следующий уровень +0.5, максимум уровень 10.

                Когда рост замедлится, перезапускай фабрику: чипы дают постоянный бонус и покупают автоматику.
                """)
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22)

                DotText("DOTLINE 0.2", dot: 1.6, color: .white.opacity(0.25))
                    .padding(.top, 24)
            }
            .padding(.bottom, 30)
        }
        .alert("Стереть весь прогресс?", isPresented: $confirmWipe) {
            Button("Отмена", role: .cancel) {}
            Button("Стереть", role: .destructive) { game.hardReset() }
        } message: {
            Text("Пропадёт всё: деньги, чипы, задачи и статистика. Отменить нельзя.")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.mono(12))
                .foregroundColor(.white.opacity(0.6))
            Spacer()
            Text(value)
                .font(.mono(12, .semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 6)
    }
}
