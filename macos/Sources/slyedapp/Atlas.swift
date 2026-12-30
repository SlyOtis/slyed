import CoreGraphics
import Foundation

enum Atlas {
	static let head = 0.4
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

	static func plain(_ name: String) -> String {
		(["png", "jpg", "jpeg", "webp", "html"].contains((name as NSString).pathExtension.lowercased()) ? (name as NSString).deletingPathExtension : name).lowercased()
	}

	static func stem(_ name: String) -> String {
		let whole = plain(name)
		return whole.hasSuffix("-default") ? String(whole.dropLast(8)) : whole
	}

	static func state(_ from: String, _ to: String, _ label: String) -> Bool {
		let tail = "-" + label.lowercased()
		let target = plain(to)
		guard !label.isEmpty, target.hasSuffix(tail) else { return false }
		let stem = String(target.dropLast(tail.count))
		let source = plain(from)
		return source == stem || source.hasPrefix(stem + "-")
	}

	static func lay(_ shots: [Shot], _ joins: [Join]) -> Sheet {
		var sheet = Sheet()
		let named = Dictionary(shots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		let joins = joins.filter { named[$0.from] != nil && named[$0.to] != nil }
		var up: [Int: Int] = [:]
		func root(_ id: Int) -> Int {
			var at = id
			while let next = up[at] { at = next }
			return at
		}
		var moves: [(from: Int, to: Int)] = []
		for join in joins {
			if state(named[join.from]!.name, named[join.to]!.name, join.label) {
				if up[join.to] == nil, root(join.from) != join.to {
					up[join.to] = join.from
				}
			} else {
				moves.append((join.from, join.to))
			}
		}
		var members: [Int: [Int]] = [:]
		for shot in shots { members[root(shot.id), default: []].append(shot.id) }
		var links = moves.map { (from: root($0.from), to: root($0.to)) }.filter { $0.from != $0.to }
		let busy = Set(links.flatMap { [$0.from, $0.to] })
		func weight(_ id: Int) -> (Int, Int, Int) {
			(busy.contains(id) ? 1 : 0, members[id]?.count ?? 0, plain(named[id]!.name).hasSuffix("-default") ? 1 : 0)
		}
		let stems = members.keys.map { (id: $0, stem: stem(named[$0]!.name), weight: weight($0)) }
		var into: [Int: Int] = [:]
		for one in stems where !busy.contains(one.id) {
			let hosts = stems.filter { $0.id != one.id && (one.stem.hasPrefix($0.stem + "-") || ($0.stem == one.stem && $0.weight > one.weight)) }
			into[one.id] = hosts.max { ($0.stem.count, $0.weight.0, $0.weight.1, $1.id) < ($1.stem.count, $1.weight.0, $1.weight.1, $0.id) }?.id
		}
		for id in into.keys.sorted() {
			var host = into[id]!
			while let next = into[host] { host = next }
			members[host, default: []] += members[id] ?? []
			members[id] = nil
		}
		for (host, held) in members {
			for id in held where id != host {
				let own = plain(named[id]!.name)
				let lead = stem(named[host]!.name) + "-"
				sheet.words[id] = own.hasPrefix(lead) ? String(own.dropFirst(lead.count)) : own
			}
		}
		links = links.filter { members[$0.from] != nil && members[$0.to] != nil }

		func title(_ id: Int) -> String { plain(named[id]!.name) }
		var below: [Int: [Int]] = [:]
		var above: [Int: [Int]] = [:]
		for link in links where !(below[link.from]?.contains(link.to) ?? false) {
			below[link.from, default: []].append(link.to)
			above[link.to, default: []].append(link.from)
		}
		func reach(_ id: Int) -> Int {
			var seen: Set<Int> = [id]
			var queue = [id]
			while let next = queue.popLast() {
				for child in below[next] ?? [] where seen.insert(child).inserted { queue.append(child) }
			}
			return seen.count
		}
		let joined = members.keys.filter { below[$0] != nil || above[$0] != nil }.sorted { title($0) < title($1) }
		let seeds = joined.filter { above[$0] == nil }.map { ($0, reach($0)) }.sorted { $0.1 > $1.1 }.map(\.0) + joined
		var depth: [Int: Int] = [:]
		var flow: [Int: Int] = [:]
		for (rank, seed) in seeds.enumerated() where depth[seed] == nil {
			depth[seed] = 0
			flow[seed] = rank
			var queue = [seed]
			var at = 0
			while at < queue.count {
				for child in below[queue[at]] ?? [] where depth[child] == nil {
					depth[child] = depth[queue[at], default: 0] + 1
					flow[child] = rank
					queue.append(child)
				}
				at += 1
			}
		}
		let last = (depth.values.max() ?? -1) + 1
		for id in members.keys where depth[id] == nil { depth[id] = last }

		var blocks: [Int: (size: CGSize, spots: [Int: CGRect])] = [:]
		for (host, held) in members {
			func ratio(_ id: Int) -> CGFloat { CGFloat(named[id]!.height) / CGFloat(max(named[id]!.width, 1)) }
			var spots: [Int: CGRect] = [host: CGRect(x: 0, y: head, width: 1, height: ratio(host))]
			let states = held.filter { $0 != host }.sorted { title($0) < title($1) }
			let across = max(2, (states.count + 1) / 2)
			var top = head + ratio(host) + gap + head
			var wide: CGFloat = 1
			for start in stride(from: 0, to: states.count, by: across) {
				let row = states[start..<min(start + across, states.count)]
				var tall: CGFloat = 0
				for (column, id) in row.enumerated() {
					let spot = CGRect(x: CGFloat(column) * (small + gap), y: top, width: small, height: small * ratio(id))
					spots[id] = spot
					tall = max(tall, spot.height)
					wide = max(wide, spot.maxX)
				}
				top += tall + head
			}
			blocks[host] = (CGSize(width: wide, height: spots.values.map(\.maxY).max() ?? 1), spots)
		}

		var columns: [[Int]] = []
		var order: [Int: Int] = [:]
		for level in Set(depth.filter { members[$0.key] != nil }.values).sorted() {
			func mean(_ id: Int) -> Double {
				let parents = (above[id] ?? []).compactMap { order[$0] }
				return parents.isEmpty ? Double.greatestFiniteMagnitude : Double(parents.reduce(0, +)) / Double(parents.count)
			}
			let column = members.keys.filter { depth[$0] == level }.map { (id: $0, flow: flow[$0] ?? seeds.count, mean: mean($0), title: title($0)) }.sorted { ($0.flow, $0.mean, $0.title, $0.id) < ($1.flow, $1.mean, $1.title, $1.id) }.map(\.id)
			for (at, id) in column.enumerated() { order[id] = at }
			columns.append(column)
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
		sheet.families = members.filter { $0.value.count > 1 }.sorted { $0.key < $1.key }.map { family -> [Int] in [family.key] + family.value.filter { $0 != family.key } }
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
