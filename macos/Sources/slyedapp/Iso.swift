import AppKit
import SwiftUI

// The isometric look of Tritone (github.com/Felix140/tritone, MIT), drawn natively: the floor at 30 degrees with a faint
// grid, a thing a solid of three faces in one tone with a light rim, ridges where its faces meet and a shadow under it,
// a group a plate on the floor, a way between things a thin curve with a tip, and a word in a pill. Everything is drawn
// in one Canvas, so a graph of many things costs one layer and no view per thing.
struct Iso {
	static let slope: CGFloat = cos(CGFloat.pi / 6)
	static let paper = NSColor(srgbRed: 0.004, green: 0.004, blue: 0.004, alpha: 1)
	static let ink = NSColor(srgbRed: 0.93, green: 0.93, blue: 0.93, alpha: 1)
	static let grid = NSColor(srgbRed: 0.102, green: 0.102, blue: 0.102, alpha: 1)
	static let sky = Sheet.tone(0x4f73ab)
	static let amber = Sheet.tone(0xa8873f)
	static let lilac = Sheet.tone(0x6f62ab)
	static let mint = Sheet.tone(0x4f8a61)
	static let coral = Sheet.tone(0xaa624c)
	static let sand = Sheet.tone(0x45453f)

	let unit: CGFloat
	let origin: CGPoint

	// A floor point (u, v) at height z on the screen.
	func at(_ u: CGFloat, _ v: CGFloat, _ z: CGFloat = 0) -> CGPoint {
		CGPoint(x: origin.x + (u - v) * Iso.slope * unit, y: origin.y + ((u + v) / 2 - z) * unit)
	}

	// The screen box of floor points, for sizing a canvas and placing it.
	static func bounds(_ points: [(CGFloat, CGFloat, CGFloat)], unit: CGFloat) -> CGRect {
		let flat = Iso(unit: unit, origin: .zero)
		let all = points.map { flat.at($0.0, $0.1, $0.2) }
		guard let first = all.first else { return .zero }
		return all.dropFirst().reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
	}

	static func mix(_ color: NSColor, _ share: CGFloat, _ with: NSColor) -> Color {
		let a = color.usingColorSpace(.sRGB) ?? color
		let b = with.usingColorSpace(.sRGB) ?? with
		return Color(.sRGB, red: a.redComponent * share + b.redComponent * (1 - share), green: a.greenComponent * share + b.greenComponent * (1 - share), blue: a.blueComponent * share + b.blueComponent * (1 - share))
	}

	func polygon(_ corners: [CGPoint]) -> Path {
		var path = Path()
		path.addLines(corners)
		path.closeSubpath()
		return path
	}

	func floor(_ context: inout GraphicsContext, _ size: CGSize) {
		var lines = Path()
		let step = unit
		let reach: CGFloat = size.width + size.height * 2
		let run: CGFloat = size.height / tan(CGFloat.pi / 6)
		let gap: CGFloat = step * 2 * Iso.slope
		var at: CGFloat = -reach
		while at < reach {
			lines.move(to: CGPoint(x: at, y: 0))
			lines.addLine(to: CGPoint(x: at + run, y: size.height))
			lines.move(to: CGPoint(x: at, y: 0))
			lines.addLine(to: CGPoint(x: at - run, y: size.height))
			at += gap
		}
		context.stroke(lines, with: .color(Color(nsColor: Iso.grid)), lineWidth: 1)
	}

	// A group on the floor: a plate from (u, v) across w and d, in the tone of the group.
	func plate(_ context: inout GraphicsContext, _ u: CGFloat, _ v: CGFloat, _ w: CGFloat, _ d: CGFloat, _ tone: NSColor, lit: Bool = false) {
		let path = polygon([at(u, v), at(u + w, v), at(u + w, v + d), at(u, v + d)])
		context.fill(path, with: .color(Iso.mix(tone, 0.22, Iso.paper)))
		context.stroke(path, with: .color(lit ? Color(nsColor: Iso.ink) : Iso.mix(tone, 0.75, Iso.ink)), lineWidth: lit ? 2 : 1.5)
	}

	// A thing: a box from (u, v) across w and d, h high, in its tone.
	func box(_ context: inout GraphicsContext, _ u: CGFloat, _ v: CGFloat, _ w: CGFloat, _ d: CGFloat, _ h: CGFloat, _ tone: NSColor, lit: Bool = false) {
		let centre = at(u + w / 2, v + d / 2)
		let spread = (w + d) * Iso.slope * unit * 0.62
		context.fill(Path(ellipseIn: CGRect(x: centre.x - spread, y: centre.y - spread * 0.45, width: spread * 2, height: spread * 0.9)),
			with: .radialGradient(Gradient(colors: [Color(nsColor: Iso.ink).opacity(0.16), .clear]), center: centre, startRadius: 0, endRadius: spread))
		let outline = polygon([at(u, v, h), at(u + w, v, h), at(u + w, v, 0), at(u + w, v + d, 0), at(u, v + d, 0), at(u, v + d, h)])
		context.stroke(outline, with: .color(Color(nsColor: Iso.ink).opacity(lit ? 1 : 0.88)), style: StrokeStyle(lineWidth: lit ? 6 : 4, lineJoin: .round))
		context.fill(polygon([at(u, v + d, 0), at(u + w, v + d, 0), at(u + w, v + d, h), at(u, v + d, h)]), with: .color(Iso.mix(tone, 0.84, Iso.ink)))
		context.fill(polygon([at(u + w, v, 0), at(u + w, v + d, 0), at(u + w, v + d, h), at(u + w, v, h)]), with: .color(Iso.mix(tone, 0.7, Iso.ink)))
		context.fill(polygon([at(u, v, h), at(u + w, v, h), at(u + w, v + d, h), at(u, v + d, h)]), with: .color(Color(nsColor: tone)))
		var ridges = Path()
		ridges.addLines([at(u + w, v, h), at(u + w, v + d, h), at(u, v + d, h)])
		ridges.move(to: at(u + w, v + d, h))
		ridges.addLine(to: at(u + w, v + d, 0))
		context.stroke(ridges, with: .color(Iso.mix(tone, 0.45, .white)), style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
	}

	// A way from one screen point to another, bowed down the floor, with a tip at its end.
	func route(_ context: inout GraphicsContext, _ from: CGPoint, _ to: CGPoint, _ tone: NSColor? = nil) {
		let bend = CGPoint(x: (from.x + to.x) / 2, y: max(from.y, to.y) + abs(to.x - from.x) * 0.18)
		var path = Path()
		path.move(to: from)
		path.addQuadCurve(to: to, control: bend)
		let shade = tone.map { Iso.mix($0, 0.55, Iso.ink) } ?? Color(nsColor: Iso.ink).opacity(0.22)
		context.stroke(path, with: .color(shade), style: StrokeStyle(lineWidth: tone == nil ? 1.5 : 2.5, lineCap: .round, lineJoin: .round))
		let angle = atan2(to.y - bend.y, to.x - bend.x)
		let size: CGFloat = 7
		var tip = Path()
		tip.move(to: to)
		tip.addLine(to: CGPoint(x: to.x - size * cos(angle - 0.45), y: to.y - size * sin(angle - 0.45)))
		tip.addLine(to: CGPoint(x: to.x - size * cos(angle + 0.45), y: to.y - size * sin(angle + 0.45)))
		tip.closeSubpath()
		context.fill(tip, with: .color(shade))
	}

	// A word in a pill centred at a screen point; `fill` nil is the paper with a faint edge.
	func pill(_ context: inout GraphicsContext, _ text: String, _ centre: CGPoint, fill: NSColor? = nil, bold: Bool = false, width most: CGFloat = 220) {
		let word = context.resolve(Text(text).font(.system(size: 11, weight: bold ? .semibold : .medium, design: .monospaced)).foregroundStyle(fill == nil ? Color(nsColor: Iso.ink) : Color(nsColor: Iso.paper)))
		let size = word.measure(in: CGSize(width: most, height: 40))
		let box = CGRect(x: centre.x - size.width / 2 - 8, y: centre.y - size.height / 2 - 3, width: size.width + 16, height: size.height + 6)
		let shape = Path(roundedRect: box, cornerRadius: box.height / 2)
		context.fill(shape, with: .color(fill.map { Color(nsColor: $0) } ?? Color(nsColor: Iso.paper).opacity(0.9)))
		if fill == nil { context.stroke(shape, with: .color(Color(nsColor: Iso.ink).opacity(0.18)), lineWidth: 1) }
		context.draw(word, in: CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height))
	}
}
