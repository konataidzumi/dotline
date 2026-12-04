import SwiftUI

extension Game {
    func draw(_ ctx: GraphicsContext, size: CGSize) {
        beltSize = size
        let k = cur
        guard k < rt.count else { return }
        let r = rt[k]
        let geo = BeltGeo(size: size)
        let total = geo.total
        let turbo = turboActive

        // moving track
        let spacing: CGFloat = 9
        let off = CGFloat((r.beltOffset * Double(total)).truncatingRemainder(dividingBy: Double(spacing)))
        var track = Path()
        var dd = off
        while dd < total {
            let p = geo.point(Double(dd / total))
            track.addEllipse(in: CGRect(x: p.x - 1.2, y: p.y - 1.2, width: 2.4, height: 2.4))
            dd += spacing
        }
        ctx.fill(track, with: .color(turbo ? Color.nRed.opacity(0.55) : .white.opacity(0.22)))

        // source
        let src = geo.point(0)
        ctx.stroke(Path(CGRect(x: src.x - 8, y: src.y - 8, width: 16, height: 16)),
                   with: .color(.white), lineWidth: 1.5)

        // first-launch hint
        if d.lifetime < 30 && d.resets == 0 {
            var hint = ctx
            hint.opacity = 0.35 + 0.35 * (sin(now * 3) + 1) / 2
            let text = "TAP"
            let dot: CGFloat = 2.5
            let w = DotFont.width(text, dot: dot)
            hint.fill(DotFont.path(text, at: CGPoint(x: size.width / 2 - w / 2, y: geo.y(1) + geo.R - 7 * dot / 2),
                                   dot: dot),
                      with: .color(.white))
        }

        // sink with a short pulse on every sale
        let sink = geo.point(1)
        let sf = max(0, 1 - (now - r.sellFlash) / 0.18)
        let sh: CGFloat = 8 + CGFloat(sf) * 2.5
        ctx.fill(Path(CGRect(x: sink.x - sh, y: sink.y - sh, width: 2 * sh, height: 2 * sh)), with: .color(.white))

        // stations
        let st = d.lines[k].stations
        for i in 0..<Game.stationCount {
            let p = geo.point(Game.stationPos[i])
            let l = st[i]
            let rad: CGFloat = 12
            let rect = CGRect(x: p.x - rad, y: p.y - rad, width: 2 * rad, height: 2 * rad)
            if l > 0 {
                let flash = max(0, 1 - (now - r.flashes[i]) / 0.3)
                ctx.fill(Path(ellipseIn: rect), with: .color(.black))
                if flash > 0 {
                    let gr = rad + CGFloat(flash) * 5
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - gr, y: p.y - gr, width: 2 * gr, height: 2 * gr)),
                               with: .color(Color.nRed.opacity(flash * 0.6)), lineWidth: 1)
                }
                ctx.stroke(Path(ellipseIn: rect), with: .color(flash > 0 ? Color.nRed : .white), lineWidth: 1.5)
                let label = "X" + fmt(Game.stationMult(l))
                let dot: CGFloat = 1.6
                let w = DotFont.width(label, dot: dot)
                ctx.fill(DotFont.path(label, at: CGPoint(x: p.x - w / 2, y: p.y - rad - 7 * dot - 5), dot: dot),
                         with: .color(.white.opacity(0.8)))
            } else if stationAvailable(k, i) {
                ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.3)),
                           style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }

        // items
        var white = Path()
        var red = Path()
        for it in r.items {
            let p = geo.point(it.s)
            let pulse = max(0, 1 - (now - it.pulse) / 0.25)
            let rad: CGFloat = (it.golden ? 5.5 : 4) + CGFloat(pulse) * 2
            let rect = CGRect(x: p.x - rad, y: p.y - rad, width: 2 * rad, height: 2 * rad)
            if it.golden { red.addEllipse(in: rect) } else { white.addEllipse(in: rect) }
        }
        ctx.fill(white, with: .color(.white))
        ctx.fill(red, with: .color(Color.nRed))

        // golden halo, so red dots are easy to spot
        for it in r.items where it.golden {
            let p = geo.point(it.s)
            let ph = (sin(now * 6) + 1) / 2
            let gr: CGFloat = 9 + CGFloat(ph) * 3
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - gr, y: p.y - gr, width: 2 * gr, height: 2 * gr)),
                       with: .color(Color.nRed.opacity(0.35 + 0.3 * ph)), lineWidth: 1)
        }

        // pops
        for pop in r.pops {
            let age = now - pop.t
            var c = ctx
            c.opacity = max(0, 1 - age / 1.2)
            let base = pop.pos ?? CGPoint(x: sink.x + 16, y: sink.y - 10)
            let o = CGPoint(x: base.x, y: base.y - CGFloat(age) * 28)
            c.fill(DotFont.path(pop.text, at: o, dot: 2), with: .color(pop.red ? Color.nRed : .white))
        }
    }
}
