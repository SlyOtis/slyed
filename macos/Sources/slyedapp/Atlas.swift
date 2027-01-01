import Core
import CoreGraphics
import Foundation

enum Atlas {
	static let head = 0.4
	static let crown = 0.34
	static let gap = 0.08
	static let small = 0.46
	static let shape = 1.75

	struct Sheet {
		var spots: [Int: CGRect] = [:]
		var families: [[Int]] = []
		var words: [Int: String] = [:]
	}

	struct Curve {
		let start: CGPoint
		let first: CGPoint
		let second: CGPoint
		let end: CGPoint

		func point(_ t: CGFloat) -> CGPoint {
			let u = 1 - t
			let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
			return CGPoint(x: a * start.x + b * first.x + c * second.x + d * end.x, y: a * start.y + b * first.y + c * second.y + d * end.y)
		}
	}

	enum Side {
		case left, right, top, bottom
	}

	static func lay(_ shots: [Shot], _ joins: [Join], _ groups: [Design.Group] = [], states shown: Bool = true) -> Sheet {
		var sheet = Sheet()
		let named = Dictionary(shots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		let names = named.mapValues(\.name)
		let hops = joins.map { Design.Hop(from: $0.from, to: $0.to, label: $0.label) }
		let top = groups.isEmpty ? 0 : crown
		var members: [Int: [Int]] = [:]
		for group in groups {
			let held = group.screens.filter { named[$0] != nil }
			if let host = held.first { members[host] = held }
		}
		let grouped = Set(members.values.flatMap { $0 })
		members.merge(Design.members(shots.map(\.id).filter { !grouped.contains($0) }, names.filter { !grouped.contains($0.key) }, hops)) { held, _ in held }
		for (host, held) in members {
			for id in held where id != host {
				let own = Design.plain(named[id]!.name)
				let lead = Design.base(named[host]!.name) + "-"
				sheet.words[id] = own.hasPrefix(lead) ? String(own.dropFirst(lead.count)) : own
			}
		}
		let columns = Design.columns(members, names, hops)
		func title(_ id: Int) -> String { Design.plain(named[id]!.name) }

		var blocks: [Int: (size: CGSize, spots: [Int: CGRect])] = [:]
		for (host, held) in members {
			func ratio(_ id: Int) -> CGFloat { CGFloat(named[id]!.height) / CGFloat(max(named[id]!.width, 1)) }
			var spots: [Int: CGRect] = [host: CGRect(x: 0, y: top + head, width: 1, height: ratio(host))]
			let states = shown ? held.filter { $0 != host }.sorted { title($0) < title($1) } : []
			let across = 2
			var line = top + head + ratio(host) + gap + head
			var wide: CGFloat = 1
			for start in stride(from: 0, to: states.count, by: across) {
				let row = states[start..<min(start + across, states.count)]
				var tall: CGFloat = 0
				for (column, id) in row.enumerated() {
					let spot = CGRect(x: CGFloat(column) * (small + gap), y: line, width: small, height: small * ratio(id))
					spots[id] = spot
					tall = max(tall, spot.height)
					wide = max(wide, spot.maxX)
				}
				line += tall + head
			}
			blocks[host] = (CGSize(width: wide, height: spots.values.map(\.maxY).max() ?? 1), spots)
		}

		let between: CGFloat = 0.3
		func pack(_ limit: CGFloat) -> (size: CGSize, at: [Int: CGPoint]) {
			var at: [Int: CGPoint] = [:]
			var left: CGFloat = 0
			var width: CGFloat = 0
			var height: CGFloat = 0
			for column in columns {
				var top: CGFloat = 0
				var wide: CGFloat = 0
				for id in column {
					let size = blocks[id]!.size
					if top > 0, top + size.height > limit {
						left += wide + between
						top = 0
						wide = 0
					}
					at[id] = CGPoint(x: left, y: top)
					wide = max(wide, size.width)
					height = max(height, top + size.height)
					top += size.height + between
				}
				width = left + wide
				left = width + 0.9
			}
			return (CGSize(width: width, height: height), at)
		}
		var limit = blocks.values.map(\.size.height).max() ?? 1
		let total = blocks.values.reduce(0) { $0 + $1.size.height + between }
		var best = pack(limit)
		var score = min(shape / max(best.size.width, 1), 1 / max(best.size.height, 1))
		while limit < total {
			limit *= 1.04
			let next = pack(limit)
			let found = min(shape / max(next.size.width, 1), 1 / max(next.size.height, 1))
			if found > score {
				best = next
				score = found
			}
		}

		for (host, block) in blocks {
			let origin = best.at[host] ?? .zero
			for (id, spot) in block.spots { sheet.spots[id] = spot.offsetBy(dx: origin.x, dy: origin.y) }
		}
		sheet.families = members.sorted { $0.key < $1.key }.map(\.value)
		return sheet
	}

	static func sides(_ from: CGRect, _ to: CGRect) -> (Side, Side) {
		if to.minX >= from.maxX { return (.right, .left) }
		if to.maxX <= from.minX { return (.left, .right) }
		return to.midY >= from.midY ? (.bottom, .top) : (.top, .bottom)
	}

	static func anchor(_ rect: CGRect, _ side: Side, _ part: CGFloat) -> CGPoint {
		switch side {
		case .left: return CGPoint(x: rect.minX, y: rect.minY + rect.height * part)
		case .right: return CGPoint(x: rect.maxX, y: rect.minY + rect.height * part)
		case .top: return CGPoint(x: rect.minX + rect.width * part, y: rect.minY)
		case .bottom: return CGPoint(x: rect.minX + rect.width * part, y: rect.maxY)
		}
	}

	static func curve(_ start: CGPoint, _ leave: Side, _ end: CGPoint, _ land: Side) -> Curve {
		let pull = max(12, hypot(end.x - start.x, end.y - start.y) * 0.4)
		func out(_ point: CGPoint, _ side: Side) -> CGPoint {
			switch side {
			case .left: return CGPoint(x: point.x - pull, y: point.y)
			case .right: return CGPoint(x: point.x + pull, y: point.y)
			case .top: return CGPoint(x: point.x, y: point.y - pull)
			case .bottom: return CGPoint(x: point.x, y: point.y + pull)
			}
		}
		return Curve(start: start, first: out(start, leave), second: out(end, land), end: end)
	}

	static func curves(_ joins: [Join], _ spots: [Int: CGRect]) -> [(join: Join, curve: Curve)] {
		struct End: Hashable {
			let id: Int
			let side: Side
		}
		let drawn = joins.compactMap { join -> (join: Join, from: CGRect, to: CGRect, leave: Side, land: Side)? in
			guard let from = spots[join.from], let to = spots[join.to] else { return nil }
			let pair = sides(from, to)
			return (join, from, to, pair.0, pair.1)
		}
		var ends: [End: [(at: Int, order: CGFloat)]] = [:]
		for (at, one) in drawn.enumerated() {
			ends[End(id: one.join.from, side: one.leave), default: []].append((at, one.leave == .left || one.leave == .right ? one.to.midY : one.to.midX))
			ends[End(id: one.join.to, side: one.land), default: []].append((at, one.land == .left || one.land == .right ? one.from.midY : one.from.midX))
		}
		var parts: [End: [Int: CGFloat]] = [:]
		for (end, held) in ends {
			for (n, one) in held.sorted(by: { ($0.order, $0.at) < ($1.order, $1.at) }).enumerated() {
				parts[end, default: [:]][one.at] = CGFloat(n + 1) / CGFloat(held.count + 1)
			}
		}
		return drawn.enumerated().map { at, one in
			let start = anchor(one.from, one.leave, parts[End(id: one.join.from, side: one.leave)]?[at] ?? 0.5)
			let end = anchor(one.to, one.land, parts[End(id: one.join.to, side: one.land)]?[at] ?? 0.5)
			return (one.join, curve(start, one.leave, end, one.land))
		}
	}
}
