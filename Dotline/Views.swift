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
                        .padding(.top, 8)
                    LineBar(game: game)
                        .padding(.horizontal, 22)
                        .padding(.top, 10)
                    BeltView(game: game)
                        .frame(height: geo.size.height * 0.34)
                    PanelView(game: game)
                }
            }
            if let e = game.offlineEarned {
                OfflineView(amount: e) { game.offlineEarned = nil }
            } else if let daily = game.daily {
                DailyView(info: daily) { game.daily = nil }
            }
        }
        .overlay(alignment: .top) {
            if let t = game.toast {
                ToastView(text: t)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: game.toast)
        .onAppear { game.start() }
        .onChange(of: phase) { p in
            switch p {
            case .active: game.onActive()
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

// MARK: - Header

struct GemCount: View {
    let count: Int
    var dot: CGFloat = 2

    var body: some View {
        HStack(spacing: 6) {
            Diamond()
                .fill(Color.nRed)
                .overlay(Diamond().stroke(Color.white, lineWidth: 1))
                .frame(width: dot * 5, height: dot * 5)
            DotText("\(count)", dot: dot)
        }
    }
}

struct HeaderView: View {
    @ObservedObject var game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 14) {
                DotText("DOTLINE", dot: 2, color: .white.opacity(0.45))
                Spacer()
                if game.globalMultNoTurbo > 1.0001 {
                    DotText("X" + fmtMult(game.globalMultNoTurbo), dot: 2, color: .nRed)
                }
                Button {
                    game.tab = .gems
                } label: {
                    GemCount(count: game.d.gems)
                }
                .buttonStyle(.plain)
            }
            DotText(fmt(game.d.money), dot: 6)
            HStack(spacing: 10) {
                DotText("+" + fmt(game.income) + "/S", dot: 2.2,
                        color: game.turboActive ? .nRed : .white.opacity(0.6))
                if game.anyOverloaded {
                    Text("ЛЕНТА НЕ УСПЕВАЕТ")
                        .font(.mono(10, .medium))
                        .foregroundColor(.nRed)
                }
            }
            TurboBar(game: game)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

func fmtMult(_ v: Double) -> String {
    if v < 10 { return String(format: "%.2f", v) }
    return fmt(v)
}

struct TurboBar: View {
    @ObservedObject var game: Game

    var body: some View {
        let ready = game.turboReady
        let active = game.turboActive
        let fill = active ? game.turboLeft / game.turboDuration : game.d.turboCharge
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<20, id: \.self) { i in
                    Circle()
                        .fill(Double(i) < fill * 20
                              ? ((active || ready) ? Color.nRed : Color.white.opacity(0.85))
                              : Color.white.opacity(0.15))
                        .frame(width: 5, height: 5)
                }
            }
            Spacer(minLength: 4)
            if active {
                Text("ТУРБО ×\(Int(game.turboPower)) · \(Int(ceil(game.turboLeft)))С")
                    .font(.mono(11, .bold))
                    .foregroundColor(.nRed)
            } else {
                Button {
                    game.activateTurbo()
                } label: {
                    Text("ТУРБО")
                        .font(.mono(11, .bold))
                        .foregroundColor(ready ? .onAccent : .white.opacity(0.3))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(ready ? Color.nRed : Color.clear)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(ready ? 0 : 0.2), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(!ready)
            }
        }
        .frame(height: 26)
    }
}

// MARK: - Line selector & belt

struct LineBar: View {
    @ObservedObject var game: Game

    var body: some View {
        HStack(spacing: 10) {
            DotText("LINE \(game.cur + 1)", dot: 2, color: .white.opacity(0.8))
            if game.cur > 0 {
                DotText("X" + fmt(Game.lineValueMult(game.cur)), dot: 2, color: .white.opacity(0.35))
            }
            if game.d.lines[game.cur].lanes > 1 {
                DotText("\(game.d.lines[game.cur].lanes) LANES", dot: 2, color: .white.opacity(0.35))
            }
            Spacer()
            HStack(spacing: 8) {
                ForEach(0..<Game.maxLines, id: \.self) { k in
                    if k < game.d.lines.count {
                        Button {
                            game.selectLine(k)
                        } label: {
                            Circle()
                                .fill(k == game.cur ? Color.white : Color.white.opacity(0.3))
                                .frame(width: 8, height: 8)
                                .padding(6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            .frame(width: 8, height: 8)
                            .padding(6)
                    }
                }
            }
        }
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
            let dx = v.translation.width
            let dy = v.translation.height
            if abs(dx) > 40 && abs(dx) > abs(dy) {
                game.switchLine(dx < 0 ? 1 : -1)
            } else if hypot(dx, dy) < 14 {
                game.tap(at: v.location)
            }
        })
    }
}

// MARK: - Overlays

struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Color.nRed).frame(width: 6, height: 6)
            Text(text)
                .font(.mono(11, .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.black)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
        .padding(.horizontal, 16)
    }
}

struct OfflineView: View {
    let amount: Double
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("ПОКА ТЕБЯ НЕ БЫЛО")
                    .font(.mono(12, .medium))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.5))
                DotText("+" + fmt(amount), dot: 5)
                Text("фабрика работала без тебя")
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

struct DailyView: View {
    let info: DailyInfo
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("ЕЖЕДНЕВНАЯ НАГРАДА")
                    .font(.mono(12, .medium))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.5))
                HStack(spacing: 10) {
                    ForEach(1...7, id: \.self) { day in
                        let pos = (info.streak - 1) % 7 + 1
                        Circle()
                            .fill(day <= pos ? Color.nRed : Color.white.opacity(0.15))
                            .frame(width: day == 7 ? 12 : 8, height: day == 7 ? 12 : 8)
                    }
                }
                GemCount(count: info.gems, dot: 5)
                Text("день \(info.streak) подряд · на 7-й день 3 гема")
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
