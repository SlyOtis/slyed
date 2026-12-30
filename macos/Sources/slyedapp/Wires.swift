import AppKit
import SwiftUI

struct Wires: View {
	@ObservedObject private var governor = Governor.shared
	let pins: [String: CGRect]
	let cords: [(String, String)]
	let flying: [Signal]
	var across = false

	static let drop: CGFloat = 10

	func path(_ from: String, _ to: String) -> Path? {
		guard let a = pins[from], let b = pins[to] else { return nil }
		if across {
			let start = CGPoint(x: a.maxX, y: a.midY)
			let end = CGPoint(x: b.minX, y: b.midY)
			let bus = b.minX - Wires.drop
			let radius = min(Wires.drop / 2, abs(end.y - start.y) / 2)
			return Path {
				$0.move(to: start)
				$0.addArc(tangent1End: CGPoint(x: bus, y: start.y), tangent2End: CGPoint(x: bus, y: end.y), radius: radius)
				$0.addArc(tangent1End: CGPoint(x: bus, y: end.y), tangent2End: end, radius: radius)
				$0.addLine(to: end)
			}
		}
		let level = a.minY < b.maxY && b.minY < a.maxY
		let start = CGPoint(x: a.midX, y: level || a.minY < b.minY ? a.maxY : a.minY)
		let end = CGPoint(x: b.midX, y: level || b.minY < a.minY ? b.maxY : b.minY)
		let bus = level ? max(a.maxY, b.maxY) + Wires.drop : max(a.minY, b.minY) - Wires.drop
		let radius = min(Wires.drop / 2, abs(end.x - start.x) / 2)
		return Path {
			$0.move(to: start)
			$0.addArc(tangent1End: CGPoint(x: start.x, y: bus), tangent2End: CGPoint(x: end.x, y: bus), radius: radius)
			$0.addArc(tangent1End: CGPoint(x: end.x, y: bus), tangent2End: end, radius: radius)
			$0.addLine(to: end)
		}
	}

	func drawing(_ now: Date?) -> some View {
		Canvas { context, _ in
			for cord in cords {
				if let wire = path(cord.0, cord.1) {
					context.stroke(wire, with: .color(Ink.well), lineWidth: 4)
					context.stroke(wire, with: .color(Ink.line), lineWidth: 1)
				}
			}
			guard let now else { return }
			for signal in flying {
				let along = now.timeIntervalSince(signal.born) / Signals.travel
				guard along >= 0, along <= 1, let wire = path(signal.from, signal.to), let at = wire.trimmedPath(from: 0, to: max(along, 0.001)).currentPoint else { continue }
				context.stroke(wire, with: .color(signal.tint.opacity(0.16)), lineWidth: 5)
				context.stroke(wire, with: .color(signal.tint.opacity(0.6)), lineWidth: 1)
				for ring in [(9.0, 0.16), (6.0, 0.32), (3.0, 1.0)] {
					context.fill(Path(ellipseIn: CGRect(x: at.x - ring.0, y: at.y - ring.0, width: ring.0 * 2, height: ring.0 * 2)), with: .color(signal.tint.opacity(ring.1)))
				}
			}
		}
	}

	var body: some View {
		if governor.still || flying.isEmpty {
			drawing(nil)
		} else {
			TimelineView(.animation(minimumInterval: governor.frame)) { time in
				drawing(time.date)
			}
		}
	}
}
