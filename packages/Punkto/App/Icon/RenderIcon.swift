//
//  RenderIcon.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

// Draws Punkto's icon: a machined isometric P lying on the floor, leaning left, in the style of
// Anatomy's figures. Not part of the app. Regenerate the layers in ../Punkto/AppIcon.icon/Assets:
//
//   swiftc -O -o /tmp/render-icon RenderIcon.swift
//   /tmp/render-icon ../Punkto/AppIcon.icon/Assets/P-dark.png dark --layer --outline
//   /tmp/render-icon ../Punkto/AppIcon.icon/Assets/P-light.png light --layer --outline
//   /tmp/render-icon preview-dark.png dark --outline && /tmp/render-icon preview-light.png light --outline
//
// Without --outline it draws the shaded, solid P instead.

import AppKit
import CoreGraphics

// MARK: Shapes on the floor, in floor units (x, y on the ground).

typealias Poly = [CGPoint]

func arc(_ cx: Double, _ cy: Double, _ r: Double, _ a0: Double, _ a1: Double, _ n: Int = 120) -> Poly {
    (0 ... n).map { i in let a = a0 + (a1 - a0) * Double(i) / Double(n); return CGPoint(x: cx + r * cos(a), y: cy + r * sin(a)) }
}

/// Rounds every sharp corner by `r`, like a machined edge.
func fillet(_ poly: Poly, _ r: Double) -> Poly {
    var out: Poly = []
    let n = poly.count
    for i in 0 ..< n {
        let p = poly[i], a = poly[(i + n - 1) % n], b = poly[(i + 1) % n]
        func unit(_ v: CGPoint) -> CGPoint { let l = (v.x * v.x + v.y * v.y).squareRoot(); return CGPoint(x: v.x / l, y: v.y / l) }
        let din = unit(CGPoint(x: p.x - a.x, y: p.y - a.y)), dout = unit(CGPoint(x: b.x - p.x, y: b.y - p.y))
        let turn = acos(max(-1, min(1, din.x * dout.x + din.y * dout.y)))
        let lin = ((p.x - a.x) * (p.x - a.x) + (p.y - a.y) * (p.y - a.y)).squareRoot()
        let lout = ((b.x - p.x) * (b.x - p.x) + (b.y - p.y) * (b.y - p.y)).squareRoot()
        guard turn > 0.35 else { out.append(p); continue }
        let cut = min(r, lin / 2.2, lout / 2.2)
        let s = CGPoint(x: p.x - din.x * cut, y: p.y - din.y * cut), e = CGPoint(x: p.x + dout.x * cut, y: p.y + dout.y * cut)
        for k in 0 ... 10 {
            let t = Double(k) / 10
            out.append(CGPoint(x: (1 - t) * (1 - t) * s.x + 2 * (1 - t) * t * p.x + t * t * e.x,
                               y: (1 - t) * (1 - t) * s.y + 2 * (1 - t) * t * p.y + t * t * e.y))
        }
    }
    return out
}

// The P: a bold geometric letter, cap height 100.
let stem = 27.0, bowlBottom = 40.0, cap = 100.0
let R = (cap - bowlBottom) / 2, cx = stem + 15.0, cy = bowlBottom + R, weight = 21.0, ri = R - weight
let letterOuter = fillet([CGPoint(x: 0, y: 0), CGPoint(x: stem, y: 0), CGPoint(x: stem, y: bowlBottom), CGPoint(x: cx, y: bowlBottom)]
    + arc(cx, cy, R, -.pi / 2, .pi / 2).dropFirst() + [CGPoint(x: 0, y: cap)], 3.2)
let letterCounter = fillet([CGPoint(x: stem, y: cy - ri), CGPoint(x: cx, y: cy - ri)]
    + arc(cx, cy, ri, -.pi / 2, .pi / 2).dropFirst() + [CGPoint(x: stem, y: cy + ri)], 2.4)
let letterWidth = cx + R

// The plate under it.
let margin = 16.0
let plate = fillet([CGPoint(x: -margin, y: -margin), CGPoint(x: letterWidth + margin, y: -margin),
                    CGPoint(x: letterWidth + margin, y: cap + margin), CGPoint(x: -margin, y: cap + margin)], 9)
let screws = [CGPoint(x: -margin + 6, y: -margin + 6), CGPoint(x: letterWidth + margin - 6, y: -margin + 6),
              CGPoint(x: letterWidth + margin - 6, y: cap + margin - 6), CGPoint(x: -margin + 6, y: cap + margin - 6)]

// MARK: The camera: glyph x runs up-right, glyph y up-left, so the letter leans to the left.

let args = CommandLine.arguments
let dark = args.count < 3 || args[2] != "light"
let layerOnly = args.contains("--layer")
/// Only the letter's edges, as line art: the faces take the background's colour.
let outline = args.contains("--outline")
let c30 = cos(Double.pi / 6), s30 = sin(Double.pi / 6)
// As a layer the P fills the same share of Icon Composer's full canvas as it did of the 824-point tile.
let scale = layerOnly ? 4.05 * 1024 / 824 : 4.05
let plateHeight = 0.0, letterHeight = 15.0
var origin = CGPoint.zero
func screen(_ p: CGPoint, _ z: Double) -> CGPoint {
    CGPoint(x: origin.x + (p.x - p.y) * c30 * scale, y: origin.y - (p.x + p.y) * s30 * scale - z * scale)
}

// The viewer looks from glyph (−1, −1): a wall shows when its outside faces that way.
let toViewer = CGPoint(x: -1 / 2.squareRoot(), y: -1 / 2.squareRoot())

/// The dot after the P's foot: "P.", since Punkto means dot.
let dot = arc(stem + 18, 7, 6, 0, 2 * .pi, 72).dropLast().map(\.self)
/// How far the dimension lines stand off the letter.
let dimensionOffset = 12.0

// Centre everything on the tile: the letter, the dot and the dimension lines.
let extent = letterOuter + dot + [CGPoint(x: -dimensionOffset - 2, y: 0), CGPoint(x: -dimensionOffset - 2, y: cap),
                                  CGPoint(x: 0, y: -dimensionOffset - 2), CGPoint(x: stem, y: -dimensionOffset - 2)]
let corners = extent.map { screen($0, 0) } + letterOuter.map { screen($0, letterHeight) }
let W = 1024.0
origin = CGPoint(x: W / 2 - (corners.map(\.x).min()! + corners.map(\.x).max()!) / 2,
                 y: W / 2 - (corners.map(\.y).min()! + corners.map(\.y).max()!) / 2 + 8)

// MARK: Drawing (y down).

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let ns = NSGraphicsContext(bitmapImageRep: rep)!
let cg = ns.cgContext
cg.translateBy(x: 0, y: W); cg.scaleBy(x: 1, y: -1)
cg.setLineJoin(.round); cg.setLineCap(.round)
let space = CGColorSpaceCreateDeviceRGB()
func ink(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, a])! }
func warm(_ v: Double, _ a: Double = 1) -> CGColor { ink(v, v, v * 0.97, a) }

func hex(_ value: UInt32, _ alpha: Double = 1) -> CGColor {
    ink(Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255, alpha)
}

/// The line-art palette. Dark follows Linear's "instruments after midnight": a near-black canvas
/// and cool white lines. Light follows Cursor's warm stationery: paper and brown-black ink.
enum Palette {
    static let darkTop = hex(0x0F1011), darkBottom = hex(0x08090A), darkInk: UInt32 = 0xF7F8F8
    static let lightTop = hex(0xF7F7F4), lightBottom = hex(0xEBEAE5), lightInk: UInt32 = 0x26251E

    static var inkValue: UInt32 {
        dark ? darkInk : lightInk
    }

    /// Details: white at 25% on dark, as Linear's drawings; Cursor's 60% ink on light.
    static var detail: CGColor {
        hex(inkValue, dark ? 0.25 : 0.6)
    }

    /// The grid: Linear's white-at-8% edge on dark; Cursor's 10% ink rule on light.
    static var grid: CGColor {
        hex(inkValue, dark ? 0.08 : 0.1)
    }
}

func path(_ polys: [Poly], _ z: Double) -> CGPath {
    let p = CGMutablePath()
    for poly in polys { p.addLines(between: poly.map { screen($0, z) }); p.closeSubpath() }
    return p
}

func inside(_ p: CGPoint, _ polys: [Poly]) -> Bool {
    var hits = 0
    for poly in polys {
        var j = poly.count - 1
        for i in 0 ..< poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { hits += 1 }
            j = i
        }
    }
    return hits % 2 == 1
}

/// An extruded solid in the anatomy style: shaded walls far to near, a face, thin outlines.
/// Paints the background into `area`, so line art hides the edges behind a face without filling it.
func paintBackground(_ area: CGPath) {
    cg.saveGState()
    cg.addPath(area); cg.clip(using: .evenOdd)
    drawBackgroundGradient()
    cg.restoreGState()
}

func drawBackgroundGradient() {
    let colors = outline
        ? (dark ? [Palette.darkTop, Palette.darkBottom] : [Palette.lightTop, Palette.lightBottom])
        : (dark ? [warm(0.135), warm(0.045)] : [warm(0.97), warm(0.86)])
    let bg = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1])!
    let span = layerOnly ? (0.0, W) : (100.0, 924.0)
    cg.drawLinearGradient(bg, start: CGPoint(x: 0, y: span.0), end: CGPoint(x: 0, y: span.1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func solid(_ polys: [Poly], z0: Double, z1: Double, face: CGColor, wallLight: Double, wallDark: Double,
           tint: (Double) -> CGColor, line: CGColor, lineWidth: Double)
{
    struct Wall { let a: CGPoint, b: CGPoint, n: CGPoint, depth: Double, shows: Bool }
    var walls: [[Wall]] = []
    for poly in polys {
        var ring: [Wall] = []
        for i in 0 ..< poly.count {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let dx = b.x - a.x, dy = b.y - a.y, l = (dx * dx + dy * dy).squareRoot()
            guard l > 1e-6 else { continue }
            var n = CGPoint(x: dy / l, y: -dx / l)
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            if inside(CGPoint(x: mid.x + n.x * 0.01, y: mid.y + n.y * 0.01), polys) { n = CGPoint(x: -n.x, y: -n.y) }
            let facing = n.x * toViewer.x + n.y * toViewer.y
            ring.append(Wall(a: a, b: b, n: n, depth: -(mid.x + mid.y), shows: facing > 0.0005))
        }
        walls.append(ring)
    }
    // Walls, far to near, shaded by the way they face: lit from the upper right, so glyph −y walls are darker.
    for w in walls.flatMap(\.self).filter(\.shows).sorted(by: { $0.depth < $1.depth }) {
        let light = 0.5 + 0.5 * (-w.n.x * 0.75 + -w.n.y * -0.66)
        let shade = wallDark + (wallLight - wallDark) * max(0, min(1, light))
        let quad = CGMutablePath()
        quad.addLines(between: [screen(w.a, z0), screen(w.b, z0), screen(w.b, z1), screen(w.a, z1)]); quad.closeSubpath()
        if outline {
            paintBackground(quad.copy(strokingWithWidth: 0.9, lineCap: .round, lineJoin: .round, miterLimit: 1).union(quad))
            continue
        }
        cg.addPath(quad)
        cg.setFillColor(tint(shade)); cg.setStrokeColor(tint(shade)); cg.setLineWidth(0.9)
        cg.drawPath(using: .fillStroke)
    }
    // Outlines: the visible bottom edges, and the verticals where a wall turns away.
    cg.setStrokeColor(line); cg.setLineWidth(lineWidth)
    for ring in walls {
        for (i, w) in ring.enumerated() where w.shows {
            cg.move(to: screen(w.a, z0)); cg.addLine(to: screen(w.b, z0))
            let next = ring[(i + 1) % ring.count], prev = ring[(i + ring.count - 1) % ring.count]
            if !next.shows { cg.move(to: screen(w.b, z0)); cg.addLine(to: screen(w.b, z1)) }
            if !prev.shows { cg.move(to: screen(w.a, z0)); cg.addLine(to: screen(w.a, z1)) }
        }
    }
    cg.strokePath()
    // The face, then its outline.
    let top = path(polys, z1)
    if outline {
        paintBackground(top)
    } else {
        cg.addPath(top); cg.setFillColor(face); cg.fillPath(using: .evenOdd)
    }
    cg.addPath(top); cg.setStrokeColor(line); cg.setLineWidth(lineWidth); cg.strokePath()
}

// The tile.
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
cg.saveGState()
if !layerOnly {
    cg.addPath(tile); cg.clip()
    drawBackgroundGradient()
} else if outline {
    // Line art hides edges by painting the background, so its layer carries the background too.
    drawBackgroundGradient()
}

// The letter's shadow on the floor: soft, and a tighter contact shadow at its foot.
for (offset, blur, alpha) in outline ? [] : dark ? [(26.0, 52.0, 0.85), (6.0, 12.0, 0.6)] : [(24.0, 44.0, 0.28), (5.0, 10.0, 0.3)] {
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: offset), blur: blur, color: warm(0, alpha))
    cg.addPath(path([letterOuter, letterCounter], 0)); cg.addPath(path([dot], 0))
    cg.setFillColor(warm(dark ? 0.05 : 0.5, dark ? 1 : 0.4)); cg.fillPath(using: .evenOdd)
    cg.restoreGState()
}

// MARK: Decoration, as Anatomy frames its figures: a floor grid, dimension lines, registration marks.

let ink = outline ? (dark ? 0.94 : 0.12) : (dark ? 0.6 : 0.35)
let detailInk = outline ? Palette.detail : warm(ink, 0.34)
let gridInk = outline ? Palette.grid : warm(ink, 0.075)
let fineLine = layerOnly ? 2.0 : 1.6

func floorLine(_ a: CGPoint, _ b: CGPoint) {
    cg.move(to: screen(a, 0)); cg.addLine(to: screen(b, 0))
}

func plus(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
func times(_ a: CGPoint, _ k: Double) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }

// A grid every 10 units, on the floor the letter lies on.
cg.setStrokeColor(gridInk); cg.setLineWidth(fineLine * 0.8)
for k in stride(from: -200.0, through: 300.0, by: 10) {
    floorLine(CGPoint(x: k, y: -200), CGPoint(x: k, y: 300))
    floorLine(CGPoint(x: -200, y: k), CGPoint(x: 300, y: k))
}

cg.strokePath()

/// A dimension from a to b, standing off by `offset`: extension lines, the line itself with slashed
/// ends, and a ruler tick every 10 units.
func dimension(from a: CGPoint, to b: CGPoint, offset: CGPoint) {
    let length = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
    let along = times(CGPoint(x: b.x - a.x, y: b.y - a.y), 1 / length)
    let out = times(offset, 1 / dimensionOffset)
    for end in [a, b] {
        floorLine(plus(end, times(out, 2.5)), plus(end, times(out, dimensionOffset + 2.5)))
        let at = plus(end, offset)
        floorLine(plus(at, times(plus(along, out), -1.8)), plus(at, times(plus(along, out), 1.8)))
    }
    floorLine(plus(a, offset), plus(b, offset))
    for k in stride(from: 10.0, to: length - 1, by: 10) {
        let at = plus(plus(a, offset), times(along, k))
        floorLine(at, plus(at, times(out, k.truncatingRemainder(dividingBy: 50) == 0 ? -2.6 : -1.4)))
    }
}

cg.setStrokeColor(detailInk); cg.setLineWidth(fineLine)
dimension(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: cap), offset: CGPoint(x: -dimensionOffset, y: 0))
// The stem's width, at its foot, on the side facing the viewer.
dimension(from: CGPoint(x: 0, y: 0), to: CGPoint(x: stem, y: 0), offset: CGPoint(x: 0, y: -dimensionOffset))

// Registration marks: a cross in a ring, on the floor.
for centre in [CGPoint(x: letterWidth + 14, y: 20), CGPoint(x: -dimensionOffset - 10, y: cap + dimensionOffset + 4)] {
    floorLine(plus(centre, CGPoint(x: -4, y: 0)), plus(centre, CGPoint(x: 4, y: 0)))
    floorLine(plus(centre, CGPoint(x: 0, y: -4)), plus(centre, CGPoint(x: 0, y: 4)))
    let ring = arc(centre.x, centre.y, 2.4, 0, 2 * .pi, 48)
    cg.addLines(between: ring.map { screen($0, 0) })
}

cg.strokePath()

// The letter: machined white, grey outlines, as Anatomy draws its parts.
let letterLine = outline ? hex(Palette.inkValue) : (dark ? warm(0.42) : warm(0.5))
let letterLineWidth = outline ? (layerOnly ? 4.2 : 3.4) : 1.7
solid([letterOuter, letterCounter], z0: plateHeight, z1: plateHeight + letterHeight, face: dark ? warm(0.97) : warm(0.15),
      wallLight: dark ? 0.86 : 0.3, wallDark: dark ? 0.62 : 0.07, tint: { warm($0) }, line: letterLine, lineWidth: letterLineWidth)
// A thin highlight just inside the face's edge, for the rounded top edge.
let face = path([letterOuter, letterCounter], plateHeight + letterHeight)
if !outline {
    cg.saveGState()
    cg.addPath(face); cg.clip(using: .evenOdd)
    cg.addPath(face); cg.setStrokeColor(dark ? warm(1, 0.9) : warm(0.32, 0.9)); cg.setLineWidth(5); cg.strokePath()
    cg.restoreGState()
}

cg.addPath(face); cg.setStrokeColor(letterLine); cg.setLineWidth(letterLineWidth); cg.strokePath()

// The dot stands nearer than the bowl's walls behind it, so it draws after the letter.
solid([dot], z0: plateHeight, z1: plateHeight + letterHeight, face: dark ? warm(0.97) : warm(0.15),
      wallLight: dark ? 0.86 : 0.3, wallDark: dark ? 0.62 : 0.07, tint: { warm($0) }, line: letterLine, lineWidth: letterLineWidth)

cg.restoreGState() // tile clip
if !layerOnly {
    cg.addPath(CGPath(roundedRect: CGRect(x: 100.5, y: 100.5, width: 823, height: 823), cornerWidth: 184.5, cornerHeight: 184.5, transform: nil))
    cg.setStrokeColor(dark ? warm(1, 0.08) : warm(0, 0.08)); cg.setLineWidth(1); cg.strokePath()
}

ns.flushGraphics()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("rendered", CommandLine.arguments[1])
