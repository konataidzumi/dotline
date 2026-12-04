import SwiftUI

@main
struct DotlineApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .statusBar(hidden: true)
        }
    }
}

struct RootView: View {
    @StateObject private var game = Game()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            DotGrid().ignoresSafeArea()
            GeometryReader { geo in
                VStack(spacing: 0) {
                    HeaderView(game: game)
                        .padding(.horizontal, 22)
                        .padding(.top, 10)
                    BeltView(game: game)
                        .frame(height: geo.size.height * 0.40)
                    PanelView(game: game)
                }
            }
            if let e = game.offlineEarned {
                OfflineView(amount: e) { game.offlineEarned = nil }
            }
        }
        .onAppear { game.start() }
        .onChange(of: phase) { p in
            switch p {
            case .active: game.checkOffline()
            default: game.save()
            }
        }
    }
}

struct DotGrid: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            let s: CGFloat = 16
            var y: CGFloat = 8
            while y < size.height {
                var x: CGFloat = 8
                while x < size.width {
                    p.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                    x += s
                }
                y += s
            }
            ctx.fill(p, with: .color(.white.opacity(0.07)))
        }
    }
}

struct HeaderView: View {
    @ObservedObject var game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                DotText("DOTLINE", dot: 2, color: .white.opacity(0.45))
                Spacer()
                if game.d.chips > 0 {
                    DotText("+\(game.d.chips * 10)%", dot: 2, color: .nRed)
                }
            }
            DotText(fmt(game.d.money), dot: 6)
            HStack(spacing: 10) {
                DotText("+" + fmt(game.income) + "/S", dot: 2.2, color: .white.opacity(0.6))
                if game.overloaded {
                    Text("ЛЕНТА НЕ УСПЕВАЕТ")
                        .font(.mono(10, .medium))
                        .foregroundColor(.nRed)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BeltView: View {
    let game: Game

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                _ = tl.date
                game.draw(ctx, size: size)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
            game.tap(at: v.location)
        })
    }
}

struct PanelView: View {
    @ObservedObject var game: Game
    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("УЛУЧШЕНИЯ")
                    .font(.mono(11, .medium))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.45))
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
            .padding(.vertical, 10)

            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(game.rows) { row in
                        UpgradeRowView(row: row) { game.buy(row.kind) }
                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                            .padding(.horizontal, 22)
                    }
                    prestige
                }
                .padding(.bottom, 30)
            }
        }
        .alert("Перезапустить фабрику?", isPresented: $confirmReset) {
            Button("Отмена", role: .cancel) {}
            Button("Перезапуск", role: .destructive) { game.prestige() }
        } message: {
            Text("Деньги и улучшения обнулятся. Получишь чипов: \(game.pendingChips).")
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
                Text("чипов: \(game.d.chips)")
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.5))
            }
            Text("Сбрось фабрику и получи чипы. Каждый чип навсегда даёт +10% к доходу.")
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
        .padding(.vertical, 18)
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
            Button(action: action) {
                VStack(spacing: 3) {
                    DotText(fmt(row.cost), dot: 2, color: row.canBuy ? .black : .white.opacity(0.35))
                    if row.n > 1 {
                        Text("+\(row.n)")
                            .font(.mono(9, .bold))
                            .foregroundColor(row.canBuy ? .black.opacity(0.55) : .white.opacity(0.3))
                    }
                }
                .frame(minWidth: 88, minHeight: 42)
                .background(row.canBuy ? Color.white : Color.clear)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(row.canBuy ? 0 : 0.2), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!row.canBuy)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
    }
}

struct OfflineView: View {
    let amount: Double
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("ПОКА ТЕБЯ НЕ БЫЛО")
                    .font(.mono(12, .medium))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.5))
                DotText("+" + fmt(amount), dot: 5)
                Text("фабрика работала на 50%")
                    .font(.mono(11))
                    .foregroundColor(.white.opacity(0.4))
                Button(action: close) {
                    Text("ЗАБРАТЬ")
                        .font(.mono(13, .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 12)
                        .background(Color.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .onTapGesture(perform: close)
    }
}
