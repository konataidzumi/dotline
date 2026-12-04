import SwiftUI

extension Game {
    func draw(_ ctx: GraphicsContext, size: CGSize) {
        beltSize = size
        let k = cur
        guard k < rt.count, k < d.lines.count else { return }
        let r = rt[k]
        let line = d.lines[k]
        let geo = BeltGeo(size: size)
        let total = geo.total
        let turbo = turboActive
        let accent = Color.nRed
        let offs = BeltGeo.laneOffsets(line.lanes)

        // moving track, one dotted line per lane
        let spacing: CGFloat = 9
        let off = CGFloat((r.beltOffset * Double(total)).truncatingRemainder(dividingBy: Double(spacing)))
        var track = Path()
        for o in offs {
            var dd = off
            while dd < total {
                let p = geo.point(Double(dd / total), offset: o)
                track.addEllipse(in: CGRect(x: p.x - 1.1, y: p.y - 1.1, width: 2.2, height: 2.2))
                dd += spacing
            }
        }
        ctx.fill(track, with: .color(turbo ? accent.opacity(0.55) : .white.opacity(0.22)))

        // source
        let src = geo.point(0)
        let srcH: CGFloat = 8 + CGFloat(line.lanes - 1) * 5
        ctx.stroke(Path(CGRect(x: src.x - 8, y: src.y - srcH, width: 16, height: 2 * srcH)),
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
        let sw: CGFloat = 8 + CGFloat(sf) * 2.5
        let sh: CGFloat = sw + CGFloat(line.lanes - 1) * 5
        ctx.fill(Path(CGRect(x: sink.x - sw, y: sink.y - sh, width: 2 * sw, height: 2 * sh)), with: .color(.white))

        // stations: the shape tells the type
        let rad: CGFloat = 12 + CGFloat(line.lanes - 1) * 4
        for i in 0..<Game.stationCount {
            let p = geo.point(Game.stationPos[i])
            let l = line.stations[i]
            let rect = CGRect(x: p.x - rad, y: p.y - rad, width: 2 * rad, height: 2 * rad)
            let t = line.type(i)
            if l > 0 {
                let flash = max(0, 1 - (now - r.flashes[i]) / 0.3)
                let shape = stationShape(t, rect)
                ctx.fill(shape, with: .color(.black))
                if flash > 0 {
                    let gr = rad + CGFloat(flash) * 5
                    let grect = CGRect(x: p.x - gr, y: p.y - gr, width: 2 * gr, height: 2 * gr)
                    ctx.stroke(stationShape(t, grect), with: .color(accent.opacity(flash * 0.6)), lineWidth: 1)
                }
                let base: Color = t == .paint ? accent : .white
                ctx.stroke(shape, with: .color(flash > 0 ? accent : base), lineWidth: 1.5)
                if t == .clone {
                    let ir = rad - 4
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - ir, y: p.y - ir, width: 2 * ir, height: 2 * ir)),
                               with: .color(.white.opacity(0.6)), lineWidth: 1)
                }
                if t == .crate {
                    // fill level of the container
                    let frac = CGFloat(r.crateCnt[i]) / CGFloat(Game.crateSize)
                    if frac > 0 {
                        let h = (2 * rad - 6) * frac
                        ctx.fill(Path(CGRect(x: p.x - rad + 3, y: p.y + rad - 3 - h, width: 2 * rad - 6, height: h)),
                                 with: .color(.white.opacity(0.35)))
                    }
                }
                let label = stationLabel(k, i)
                let dot: CGFloat = 1.6
                let w = DotFont.width(label, dot: dot)
                ctx.fill(DotFont.path(label, at: CGPoint(x: p.x - w / 2, y: p.y - rad - 7 * dot - 5), dot: dot),
                         with: .color(.white.opacity(0.8)))
            } else if stationVisible(k, i) {
                ctx.stroke(stationShape(t, rect), with: .color(.white.opacity(0.3)),
                           style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }

        // items
        var white = Path()
        var red = Path()
        var crates = Path()
        var redCrates = Path()
        var gems = Path()
        for it in r.items {
            let p = geo.point(it.s, offset: offs[min(it.lane, offs.count - 1)])
            let pulse = CGFloat(max(0, 1 - (now - it.pulse) / 0.25))
            if it.gem {
                let gr: CGFloat = 7 + pulse * 2
                gems.addPath(Diamond().path(in: CGRect(x: p.x - gr, y: p.y - gr, width: 2 * gr, height: 2 * gr)))
            } else if it.crate {
                let cr: CGFloat = 5.5 + pulse * 2
                let rect = CGRect(x: p.x - cr, y: p.y - cr, width: 2 * cr, height: 2 * cr)
                if it.golden { redCrates.addRect(rect) } else { crates.addRect(rect) }
            } else {
                let ir: CGFloat = (it.golden ? 5.5 : 4) + pulse * 2
                let rect = CGRect(x: p.x - ir, y: p.y - ir, width: 2 * ir, height: 2 * ir)
                if it.golden { red.addEllipse(in: rect) } else { white.addEllipse(in: rect) }
            }
        }
        ctx.fill(white, with: .color(.white))
        ctx.fill(crates, with: .color(.white))
        ctx.fill(red, with: .color(accent))
        ctx.fill(redCrates, with: .color(accent))
        ctx.fill(gems, with: .color(accent))
        ctx.stroke(gems, with: .color(.white), lineWidth: 1.5)

        // halo around tappable things
        let ph = (sin(now * 6) + 1) / 2
        var halo = Path()
        var gemHalo = Path()
        for it in r.items where it.golden || it.gem {
            let p = geo.point(it.s, offset: offs[min(it.lane, offs.count - 1)])
            let gr: CGFloat = (it.gem ? 13 : 9) + CGFloat(ph) * 3
            let rect = CGRect(x: p.x - gr, y: p.y - gr, width: 2 * gr, height: 2 * gr)
            if it.gem { gemHalo.addPath(Diamond().path(in: rect)) } else { halo.addEllipse(in: rect) }
        }
        ctx.stroke(halo, with: .color(accent.opacity(0.35 + 0.3 * ph)), lineWidth: 1)
        ctx.stroke(gemHalo, with: .color(.white.opacity(0.4 + 0.4 * ph)), lineWidth: 1)

        // pops
        for pop in r.pops {
            let age = now - pop.t
            var c = ctx
            c.opacity = max(0, 1 - age / 1.2)
            let base = pop.pos ?? CGPoint(x: sink.x + 16, y: sink.y - 10)
            let o = CGPoint(x: base.x, y: base.y - CGFloat(age) * 28)
            c.fill(DotFont.path(pop.text, at: o, dot: 2), with: .color(pop.red ? accent : .white))
        }
    }

    private func stationShape(_ t: StationType, _ rect: CGRect) -> Path {
        switch t {
        case .crate: return Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: 3)
        case .paint: return Diamond().path(in: rect.insetBy(dx: -2, dy: -2))
        default: return Path(ellipseIn: rect)
        }
    }
}
