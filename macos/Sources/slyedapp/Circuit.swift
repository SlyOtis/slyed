import AppKit
import SwiftUI

final class Circuit {
	enum Focus: Equatable {
		case node(Int)
		case wire(Int, Int)
	}

	enum Hit: Equatable {
		case chevron(Int)
		case node(Int)
		case ground
	}

	struct Link {
		let from: Int
		let to: Int
		var calls = 0
		var uses = 0
		var imports = 0

		var total: Int {
			calls + uses + imports
		}
	}

	struct Bundle {
		var sum: Link
		var parts: [Int] = []
	}

	struct Wire {
		let from: Int
		let to: Int
		var calls = 0
		var uses = 0
		var imports = 0
		var inner = false
		var lit = false
		var a = CGPoint.zero
		var b = CGPoint.zero
		var c = CGPoint.zero
		var d = CGPoint.zero

		var total: Int {
			calls + uses + imports
		}

		var style: Int {
			calls > 0 ? 0 : uses > 0 ? 1 : 2
		}

		var said: String {
			[(calls, "call", "calls"), (uses, "use", "uses"), (imports, "import", "imports")].filter { $0.0 > 0 }.map { "\($0.0) " + ($0.0 == 1 ? $0.1 : $0.2) }.joined(separator: " · ")
		}

		func point(_ t: CGFloat) -> CGPoint {
			let s = 1 - t
			let (p, q, r, u) = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
			return CGPoint(x: p * a.x + q * c.x + r * d.x + u * b.x, y: p * a.y + q * c.y + r * d.y + u * b.y)
		}
	}

	static let wide: CGFloat = 200
	static let head: CGFloat = 38
	static let row: CGFloat = 18
	static let tall = 48
	static let closest: CGFloat = 4
	static let most = 900
	static let folders: Set<String> = ["project", "package", "dir", "plan"]
	static let dashes: [[CGFloat]] = [[], [6, 4], [1, 4]]

	var nodes: [Drawing.Node] = []
	var at: [String: Int] = [:]
	var host: [Int] = []
	var kids: [[Int]] = []
	var tops: [Int] = []
	var open: [Bool] = []
	var held: [Bool] = []
	var nested: [Bool] = []
	var frames: [CGRect] = []
	var heads: [CGFloat] = []
	var holds: [Int] = []
	var ins: [Int] = []
	var outs: [Int] = []
	var links: [Link] = []
	var bundles: [Bundle] = []
	var within: [Int: [Int]] = [:]
	var size = CGSize(width: 1, height: 1)

	init() {}

	init(_ nodes: [Drawing.Node], _ ties: [Drawing.Tie], _ parents: [String: String] = [:], hand: [String: Bool] = [:], functions: Bool = false) {
		self.nodes = nodes
		at = Dictionary(nodes.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
		let count = nodes.count
		host = Array(repeating: -1, count: count)
		kids = Array(repeating: [], count: count)
		open = Array(repeating: false, count: count)
		held = Array(repeating: false, count: count)
		nested = Array(repeating: false, count: count)
		frames = Array(repeating: .null, count: count)
		heads = Array(repeating: Circuit.head, count: count)
		holds = Array(repeating: 0, count: count)
		ins = Array(repeating: 0, count: count)
		outs = Array(repeating: 0, count: count)
		for (n, node) in nodes.enumerated() {
			if let up = climb(node.parent, parents), up != n {
				host[n] = up
				kids[up].append(n)
			} else {
				tops.append(n)
			}
		}
		for n in nodes.indices where !kids[n].isEmpty {
			let file = nodes[n].kind == "file"
			open[n] = hand[nodes[n].id] ?? (file ? functions : true)
			held[n] = hand[nodes[n].id] == true
			if file {
				sort(n)
				holds[n] = kids[n].count
			}
		}
		for (n, node) in nodes.enumerated() where node.kind == "file" {
			var up = host[n]
			while up >= 0 {
				holds[up] += 1
				up = host[up]
			}
		}
		join(ties, parents)
		let among = gather()
		tops.forEach { measure($0, among) }
		let (places, all) = flow(tops, among[-1] ?? [:])
		for (n, place) in zip(tops, places) {
			settle(n, place)
		}
		size = CGSize(width: max(all.width, 1), height: max(all.height, 1))
	}

	func climb(_ id: String, _ parents: [String: String]) -> Int? {
		var up = id
		while !up.isEmpty, at[up] == nil {
			up = parents[up] ?? ""
		}
		return at[up]
	}

	func isFolder(_ n: Int) -> Bool {
		Circuit.folders.contains(nodes[n].kind)
	}

	func isRow(_ n: Int) -> Bool {
		nodes[n].kind == "symbol" && host[n] >= 0 && nodes[host[n]].kind == "file"
	}

	func card(_ n: Int) -> Int {
		isRow(n) ? host[n] : n
	}

	func chain(_ n: Int) -> [Int] {
		var out = [n]
		while host[out[0]] >= 0, out.count < 64 {
			out.insert(host[out[0]], at: 0)
		}
		return out
	}

	func inside(_ n: Int, _ outer: Int) -> Bool {
		var up = n
		while up >= 0 {
			if up == outer { return true }
			up = host[up]
		}
		return false
	}

	func short(_ n: Int) -> String {
		let node = nodes[n]
		if ["file", "dir"].contains(node.kind) { return (node.label as NSString).lastPathComponent }
		guard node.kind == "symbol", nested[n], let cut = node.label.lastIndex(of: ".") else { return node.label }
		return String(node.label[node.label.index(after: cut)...])
	}

	func facts(_ n: Int) -> String {
		let links = "\(ins[n]) in · \(outs[n]) out"
		if nodes[n].kind == "file" { return "\(holds[n]) " + (holds[n] == 1 ? "symbol · " : "symbols · ") + links }
		if isFolder(n) { return "\(holds[n]) " + (holds[n] == 1 ? "file · " : "files · ") + links }
		return Drawing.band(nodes[n]) + " · " + links
	}

	func sort(_ file: Int) {
		let order = { (a: Int, b: Int) in (self.nodes[a].line ?? 0, self.nodes[a].label) < (self.nodes[b].line ?? 0, self.nodes[b].label) }
		let all = kids[file].sorted(by: order)
		let types = all.filter { ["type", "table", "view", "component"].contains(nodes[$0].form) }
		let calls = Set(["function", "method", "sql_function"])
		var members: [String: [Int]] = [:]
		let known = Set(types.map { nodes[$0].label })
		for n in all where calls.contains(nodes[n].form) {
			guard let cut = nodes[n].label.lastIndex(of: ".") else { continue }
			let owner = String(nodes[n].label[..<cut])
			if known.contains(owner) {
				members[owner, default: []].append(n)
				nested[n] = true
			}
		}
		var out: [Int] = []
		var placed: Set<Int> = []
		for n in types {
			out.append(n)
			out += members.removeValue(forKey: nodes[n].label) ?? []
		}
		placed.formUnion(out)
		out += all.filter { !placed.contains($0) && calls.contains(nodes[$0].form) }
		placed.formUnion(out)
		out += all.filter { !placed.contains($0) }
		kids[file] = out
	}

	func join(_ ties: [Drawing.Tie], _ parents: [String: String]) {
		var joined: [UInt64: Int] = [:]
		var coded: Set<UInt64> = []
		var above: Set<String> = []
		func key(_ a: Int, _ b: Int) -> UInt64 {
			UInt64(a) << 32 | UInt64(b)
		}
		func add(_ from: Int, _ to: Int, _ tie: Drawing.Tie) {
			let spot: Int
			if let found = joined[key(from, to)] {
				spot = found
			} else {
				spot = links.count
				joined[key(from, to)] = spot
				links.append(Link(from: from, to: to))
			}
			switch tie.rel {
			case "calls": links[spot].calls += tie.weight
			case "imports": links[spot].imports += tie.weight
			default: links[spot].uses += tie.weight
			}
		}
		func folder(_ n: Int) -> Int {
			isFolder(n) ? n : host[card(n)]
		}
		func rank(_ tie: Drawing.Tie) -> Int {
			if tie.from.hasPrefix("symbol:") || tie.to.hasPrefix("symbol:") { return 0 }
			return tie.from.hasPrefix("dir:") && tie.to.hasPrefix("dir:") ? 2 : 1
		}
		let ranked = Dictionary(grouping: ties.filter { $0.rel != "contains" }, by: rank)
		for pass in 0...2 {
			for tie in ranked[pass] ?? [] {
				guard let from = climb(tie.from, parents), let to = climb(tie.to, parents), from != to else { continue }
				let code = tie.rel != "imports"
				if pass == 1, tie.rel == "calls", coded.contains(key(card(from), card(to))) { continue }
				let pair = "\(folder(from)) \(folder(to)) \(code)"
				if pass == 2, above.contains(pair) { continue }
				add(from, to, tie)
				if pass == 0 { coded.insert(key(card(from), card(to))) }
				if pass < 2 { above.insert("\(folder(from)) \(folder(to)) \(code)") }
			}
		}
		var spots: [UInt64: Int] = [:]
		for (n, link) in links.enumerated() {
			let a = card(link.from), b = card(link.to)
			guard a != b else {
				within[a, default: []].append(n)
				continue
			}
			let spot = spots[key(a, b)] ?? bundles.count
			if spot == bundles.count {
				spots[key(a, b)] = spot
				bundles.append(Bundle(sum: Link(from: a, to: b)))
			}
			bundles[spot].sum.calls += link.calls
			bundles[spot].sum.uses += link.uses
			bundles[spot].sum.imports += link.imports
			bundles[spot].parts.append(n)
		}
		bundles.sort { ($1.sum.total, $0.sum.from, $0.sum.to) < ($0.sum.total, $1.sum.from, $1.sum.to) }
		for bundle in bundles {
			let a = chain(bundle.sum.from), b = chain(bundle.sum.to)
			let both = Set(a).intersection(b)
			for n in a where !both.contains(n) { outs[n] += bundle.sum.total }
			for n in b where !both.contains(n) { ins[n] += bundle.sum.total }
		}
	}

	func gather() -> [Int: [Int: [Int: Int]]] {
		var among: [Int: [Int: [Int: Int]]] = [:]
		for bundle in bundles {
			let a = chain(bundle.sum.from), b = chain(bundle.sum.to)
			var n = 0
			while n < a.count, n < b.count, a[n] == b[n] { n += 1 }
			guard n < a.count, n < b.count else { continue }
			among[n == 0 ? -1 : a[n - 1], default: [:]][a[n], default: [:]][b[n], default: 0] += bundle.sum.total
		}
		return among
	}

	func measure(_ n: Int, _ among: [Int: [Int: [Int: Int]]]) {
		frames[n] = CGRect(x: 0, y: 0, width: Circuit.wide, height: Circuit.head)
		guard !kids[n].isEmpty, open[n] else { return }
		if nodes[n].kind == "file" {
			let count = kids[n].count
			let across = (count + Circuit.tall - 1) / Circuit.tall
			let down = (count + across - 1) / across
			for (spot, kid) in kids[n].enumerated() {
				frames[kid] = CGRect(x: CGFloat(spot / down) * Circuit.wide + 3, y: Circuit.head + CGFloat(spot % down) * Circuit.row, width: Circuit.wide - 6, height: Circuit.row)
			}
			frames[n].size = CGSize(width: CGFloat(across) * Circuit.wide, height: Circuit.head + CGFloat(down) * Circuit.row + 5)
			return
		}
		kids[n].forEach { measure($0, among) }
		let (places, content) = flow(kids[n], among[n] ?? [:])
		heads[n] = max(Circuit.head, min(280, content.height * 0.07))
		for (kid, place) in zip(kids[n], places) {
			frames[kid].origin = CGPoint(x: place.x + 12, y: place.y + heads[n])
		}
		frames[n].size = CGSize(width: max(content.width + 24, Circuit.wide), height: heads[n] + content.height + 12)
	}

	func settle(_ n: Int, _ origin: CGPoint) {
		frames[n].origin = origin
		guard open[n] else { return }
		for kid in kids[n] {
			settle(kid, CGPoint(x: origin.x + frames[kid].minX, y: origin.y + frames[kid].minY))
		}
	}

	func flow(_ list: [Int], _ ties: [Int: [Int: Int]]) -> ([CGPoint], CGSize) {
		let index = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($0.element, $0.offset) })
		var ahead = Array(repeating: [Int: Int](), count: list.count)
		var back = Array(repeating: [Int: Int](), count: list.count)
		for (from, out) in ties {
			for (to, weight) in out {
				guard let a = index[from], let b = index[to] else { continue }
				ahead[a][b] = weight
				back[b][a] = weight
			}
		}
		var give = ahead.map { $0.values.reduce(0, +) }
		var take = back.map { $0.values.reduce(0, +) }
		var left = list.indices.filter { !ahead[$0].isEmpty || !back[$0].isEmpty }.sorted { nodes[list[$0]].label < nodes[list[$1]].label }
		var first: [Int] = [], last: [Int] = []
		while !left.isEmpty {
			let spot = left.firstIndex { give[$0] == 0 } ?? left.firstIndex { take[$0] == 0 } ?? left.indices.max { give[left[$0]] - take[left[$0]] < give[left[$1]] - take[left[$1]] }!
			let n = left.remove(at: spot)
			if give[n] == 0 {
				last.insert(n, at: 0)
			} else {
				first.append(n)
			}
			for (other, weight) in ahead[n] { take[other] -= weight }
			for (other, weight) in back[n] { give[other] -= weight }
		}
		let order = first + last
		var turn = Array(repeating: -1, count: list.count)
		for (spot, n) in order.enumerated() { turn[n] = spot }
		var column = Array(repeating: 0, count: list.count)
		for n in order {
			column[n] = back[n].keys.filter { turn[$0] < turn[n] }.map { column[$0] + 1 }.max() ?? 0
		}
		let end = (order.map { column[$0] }.max() ?? -1) + 1
		for n in list.indices where turn[n] < 0 { column[n] = end }
		var rank = Array(repeating: 0.0, count: list.count)
		var next = 0.0
		var sorted: [Int] = []
		for (_, group) in Dictionary(grouping: list.indices, by: { column[$0] }).sorted(by: { $0.key < $1.key }) {
			let bary = Dictionary(uniqueKeysWithValues: group.map { n -> (Int, Double) in
				let before = back[n].keys.filter { column[$0] < column[n] }
				return (n, before.isEmpty ? .greatestFiniteMagnitude : before.reduce(0) { $0 + rank[$1] } / Double(before.count))
			})
			let set = group.sorted { a, b in
				let (x, y) = (bary[a]!, bary[b]!)
				if x != y { return x < y }
				let (p, q) = (frames[list[a]].height, frames[list[b]].height)
				return p != q ? p > q : nodes[list[a]].label < nodes[list[b]].label
			}
			for n in set {
				rank[n] = next
				next += 1
			}
			sorted += set
		}
		let gap = CGSize(width: 56, height: 14)
		let area = list.reduce(CGFloat(0)) { $0 + (frames[$1].width + gap.width) * (frames[$1].height + gap.height) }
		func fill(_ target: CGFloat) -> ([CGPoint], CGSize) {
			var places = Array(repeating: CGPoint.zero, count: list.count)
			var x: CGFloat = 0, y: CGFloat = 0, width: CGFloat = 0, low: CGFloat = 0, seen = 0
			for n in sorted {
				let box = frames[list[n]].size
				if y > 0, y + box.height > target || column[n] != seen && y > target * 0.6 {
					x += width + gap.width
					y = 0
					width = 0
				}
				places[n] = CGPoint(x: x, y: y)
				seen = column[n]
				width = max(width, box.width)
				low = max(low, y + box.height)
				y += box.height + gap.height
			}
			return (places, CGSize(width: x + width, height: low))
		}
		func spread(_ size: CGSize) -> CGFloat {
			max(size.width / 1.6, size.height)
		}
		let tallest = list.map { frames[$0].height }.max() ?? 0
		return [0.6, 0.9, 1.2, 1.7, 2.4, 3.4].map { fill(max(tallest, (area * $0).squareRoot())) }.min { spread($0.1) < spread($1.1) } ?? ([], .zero)
	}

	func unfolded(_ n: Int, _ scale: CGFloat) -> Bool {
		open[n] && !kids[n].isEmpty && isFolder(n) && (held[n] || frames[n].width * scale >= 28)
	}

	func shows(_ kid: Int, under n: Int, _ scale: CGFloat) -> Bool {
		isFolder(kid) || held[n] || held[kid] || scale >= 0.12
	}

	func rows(_ n: Int, _ scale: CGFloat) -> Bool {
		open[n] && !kids[n].isEmpty && nodes[n].kind == "file" && (scale >= 0.45 || held[n] && scale * Circuit.row >= 2)
	}

	func face(_ n: Int, _ scale: CGFloat) -> Int {
		let path = chain(n)
		var current = path[0]
		for next in path.dropFirst() {
			guard unfolded(current, scale), shows(next, under: current, scale) else { break }
			current = next
		}
		return current
	}

	func anchor(_ n: Int, _ scale: CGFloat) -> Int {
		let home = card(n)
		let seen = face(home, scale)
		return seen == home && isRow(n) && rows(home, scale) ? n : seen
	}

	func walk(_ view: CGRect, _ scale: CGFloat, _ visit: (Int) -> Void) {
		func step(_ n: Int) {
			let box = frames[n]
			guard box.intersects(view), box.width * scale >= 3 else { return }
			visit(n)
			guard unfolded(n, scale) else { return }
			for kid in kids[n] where shows(kid, under: n, scale) {
				step(kid)
			}
		}
		tops.forEach(step)
	}

	func hit(_ point: CGPoint, _ scale: CGFloat) -> Hit {
		var found: Int?
		walk(CGRect(x: point.x, y: point.y, width: 0.01, height: 0.01), scale) { n in
			if frames[n].contains(point) { found = n }
		}
		guard let n = found else { return .ground }
		let box = frames[n]
		let head = unfolded(n, scale) || rows(n, scale) ? min(heads[n], box.height) : box.height
		if point.y <= box.minY + head {
			return !kids[n].isEmpty && box.width * scale >= 54 && head * scale >= 7 && point.x <= box.minX + max(22, 14 / scale) ? .chevron(n) : .node(n)
		}
		if isFolder(n) { return .ground }
		if rows(n, scale), let row = kids[n].first(where: { frames[$0].contains(point) }) { return .node(row) }
		return .node(n)
	}

	func wire(_ point: CGPoint, _ scale: CGFloat, _ wires: [Wire]) -> Wire? {
		let reach = 5 / scale
		var best: (Wire, CGFloat)?
		for wire in wires where CGRect(x: min(wire.a.x, wire.b.x, wire.c.x, wire.d.x), y: min(wire.a.y, wire.b.y), width: max(wire.a.x, wire.b.x, wire.c.x, wire.d.x) - min(wire.a.x, wire.b.x, wire.c.x, wire.d.x), height: abs(wire.a.y - wire.b.y)).insetBy(dx: -reach, dy: -reach).contains(point) {
			var last = wire.a
			for step in 1...32 {
				let next = wire.point(CGFloat(step) / 32)
				let line = CGPoint(x: next.x - last.x, y: next.y - last.y)
				let along = max(0, min(1, ((point.x - last.x) * line.x + (point.y - last.y) * line.y) / max(line.x * line.x + line.y * line.y, 0.0001)))
				let gap = hypot(point.x - last.x - line.x * along, point.y - last.y - line.y * along)
				if gap <= reach, gap < best?.1 ?? .infinity {
					best = (wire, gap)
				}
				last = next
			}
		}
		return best?.0
	}

	func focus(_ ids: [String], _ scale: CGFloat) -> Focus? {
		let found = ids.compactMap { at[$0] }
		guard found.count == ids.count else { return nil }
		switch found.count {
		case 1: return .node(anchor(found[0], scale))
		case 2: return .wire(anchor(found[0], scale), anchor(found[1], scale))
		default: return nil
		}
	}

	func touches(_ wire: Wire, _ focus: Focus) -> Bool {
		switch focus {
		case .node(let n): return inside(wire.from, n) != inside(wire.to, n) || isRow(wire.from) && inside(wire.from, n) || wire.to == n
		case .wire(let a, let b): return inside(wire.from, a) && inside(wire.to, b)
		}
	}

	func wires(_ view: CGRect, _ scale: CGFloat, _ focus: Focus?) -> [Wire] {
		var faces: [Int: Int] = [:]
		func seen(_ n: Int) -> Int {
			if let found = faces[n] { return found }
			let made = face(n, scale)
			faces[n] = made
			return made
		}
		var out: [Wire] = []
		var spots: [UInt64: Int] = [:]
		func add(_ from: Int, _ to: Int, _ link: Link) {
			guard from != to else { return }
			let key = UInt64(from) << 32 | UInt64(to)
			let spot = spots[key] ?? out.count
			if spot == out.count {
				spots[key] = spot
				out.append(Wire(from: from, to: to, inner: isRow(from) || isRow(to)))
			}
			out[spot].calls += link.calls
			out[spot].uses += link.uses
			out[spot].imports += link.imports
		}
		func part(_ n: Int) {
			let link = links[n]
			let a = card(link.from), b = card(link.to)
			let left = seen(a), right = seen(b)
			let from = left == a && isRow(link.from) && rows(a, scale) ? link.from : left
			let to = right == b && isRow(link.to) && rows(b, scale) ? link.to : right
			guard frames[from].intersects(view) || frames[to].intersects(view) else { return }
			add(from, to, link)
		}
		for bundle in bundles {
			let a = bundle.sum.from, b = bundle.sum.to
			let from = seen(a), to = seen(b)
			guard from != to, frames[from].intersects(view) || frames[to].intersects(view) else { continue }
			if from == a && rows(a, scale) || to == b && rows(b, scale) {
				bundle.parts.forEach(part)
			} else {
				add(from, to, bundle.sum)
			}
		}
		for (home, list) in within where frames[home].intersects(view) && rows(home, scale) && seen(home) == home {
			list.forEach(part)
		}
		func order(_ a: Wire, _ b: Wire) -> Bool {
			(b.total, a.from, a.to) < (a.total, b.from, b.to)
		}
		var kept: [Wire]
		if let focus {
			var lit: [Wire] = [], rest: [Wire] = []
			for var wire in out {
				wire.lit = touches(wire, focus)
				if wire.lit {
					lit.append(wire)
				} else {
					rest.append(wire)
				}
			}
			kept = Array(rest.sorted(by: order).prefix(Circuit.most / 3)) + Array(lit.sorted(by: order).prefix(Circuit.most))
		} else {
			kept = Array(out.sorted(by: order).prefix(Circuit.most))
		}
		for n in kept.indices {
			route(&kept[n])
		}
		return kept
	}

	func route(_ wire: inout Wire) {
		let a = frames[wire.from], b = frames[wire.to]
		func middle(_ n: Int, _ box: CGRect) -> CGFloat {
			isRow(n) ? box.midY : box.minY + min(heads[n], box.height) / 2
		}
		let start = middle(wire.from, a), end = middle(wire.to, b)
		if card(wire.from) == card(wire.to) {
			let bulge = min(34, 8 + abs(end - start) * 0.12)
			wire.a = CGPoint(x: a.minX, y: start)
			wire.b = CGPoint(x: b.minX, y: end)
			wire.c = CGPoint(x: a.minX - bulge, y: start)
			wire.d = CGPoint(x: b.minX - bulge, y: end)
			return
		}
		wire.a = CGPoint(x: a.maxX, y: start)
		wire.b = CGPoint(x: b.minX, y: end)
		let bend = max(30, min(240, abs(wire.b.x - wire.a.x) * 0.5 + abs(end - start) * 0.1))
		wire.c = CGPoint(x: wire.a.x + bend, y: start)
		wire.d = CGPoint(x: wire.b.x - bend, y: end)
	}

	struct Face: View, Equatable {
		let circuit: Circuit
		let scale: CGFloat
		let shift: CGPoint
		let focus: [String]
		let chosen: [String]
		let root: String

		static func == (a: Face, b: Face) -> Bool {
			a.circuit === b.circuit && a.scale == b.scale && a.shift == b.shift && a.focus == b.focus && a.chosen == b.chosen && a.root == b.root
		}

		var body: some View {
			Canvas { context, size in
				circuit.draw(&context, size, self)
			}
		}
	}

	func draw(_ context: inout GraphicsContext, _ size: CGSize, _ face: Face) {
		let scale = face.scale, shift = face.shift
		let view = CGRect(x: -shift.x / scale, y: -shift.y / scale, width: size.width / scale, height: size.height / scale)
		var tones: [String: Color] = [:]
		var marks: [String: GraphicsContext.ResolvedImage] = [:]
		func tone(_ look: String) -> Color {
			if let held = tones[look] { return held }
			let made = Color(nsColor: Drawing.tint(look))
			tones[look] = made
			return made
		}
		func screen(_ point: CGPoint) -> CGPoint {
			CGPoint(x: point.x * scale + shift.x, y: point.y * scale + shift.y)
		}
		func rect(_ n: Int) -> CGRect {
			let box = frames[n]
			return CGRect(x: box.minX * scale + shift.x, y: box.minY * scale + shift.y, width: box.width * scale, height: box.height * scale)
		}
		func symbol(_ name: String, _ tint: Color, _ box: CGRect, _ context: inout GraphicsContext) {
			let mark = marks[name] ?? context.resolve(Image(systemName: name))
			marks[name] = mark
			var ink = mark
			ink.shading = .color(tint)
			let fit = min(box.width / max(mark.size.width, 1), box.height / max(mark.size.height, 1))
			let drawn = CGSize(width: mark.size.width * fit, height: mark.size.height * fit)
			context.draw(ink, in: CGRect(x: box.midX - drawn.width / 2, y: box.midY - drawn.height / 2, width: drawn.width, height: drawn.height))
		}
		var cards: [Int] = [], frame: [Int] = []
		walk(view, scale) { n in
			if unfolded(n, scale) {
				frame.append(n)
			} else {
				cards.append(n)
			}
		}
		let focus = self.focus(face.focus, scale)
		let chosen = self.focus(face.chosen, scale)
		let wires = wires(view, scale, focus)
		var ends: Set<Int> = []
		var homes: Set<Int> = []
		for wire in wires where wire.lit {
			ends.insert(wire.from)
			ends.insert(wire.to)
		}
		if case .node(let n) = focus { ends.insert(n) }
		if case .wire(let a, let b) = focus {
			ends.insert(a)
			ends.insert(b)
		}
		for n in ends { homes.insert(card(n)) }
		var within: Int?
		if case .node(let n) = focus, !isRow(n) { within = n }
		func dimmed(_ n: Int) -> Bool {
			guard focus != nil, !homes.contains(n) else { return false }
			guard let within else { return true }
			return !inside(n, within)
		}
		func picked(_ n: Int) -> Bool {
			switch chosen {
			case .node(let m): return m == n
			case .wire(let a, let b): return a == n || b == n
			case nil: return false
			}
		}
		func title(_ n: Int, _ head: CGRect, _ context: inout GraphicsContext) {
			guard head.height >= 7, head.width >= 24 else { return }
			let look = nodes[n].look
			let tint = tone(look)
			let font = min(13, max(7.5, 12 * scale, unfolded(n, scale) ? head.height * 0.5 : 0))
			let two = head.height >= 26 && head.width >= 100
			let line = font * 1.3
			let top = head.minY + max(0, (min(head.height, 38 * max(1, scale)) - line * (two ? 1.95 : 1)) / 2)
			var left = head.minX + max(3, 5 * scale)
			var right = head.maxX - max(3, 6 * scale)
			if !kids[n].isEmpty, head.width >= 54 {
				symbol(open[n] ? "chevron.down" : "chevron.right", Ink.dim, CGRect(x: left, y: top + line * 0.2, width: font * 0.7, height: line * 0.6), &context)
				left += font * 0.7 + 4
			}
			if head.width >= 48 {
				symbol(Drawing.glyphs[look] ?? "circle", tint, CGRect(x: left, y: top + line * 0.1, width: font, height: line * 0.8), &context)
				left += font + 4
			}
			if !two, ins[n] + outs[n] > 0, head.width >= 110 {
				context.draw(Text("\(ins[n] + outs[n])").font(.system(size: font * 0.85, weight: .semibold).monospacedDigit()).foregroundColor(tint), at: CGPoint(x: right, y: top + line / 2), anchor: .trailing)
				right -= font * 2.4
			}
			guard right - left >= 12 else { return }
			context.draw(Text(short(n)).font(.system(size: font, weight: .semibold)).foregroundColor(Ink.fg), in: CGRect(x: left, y: top, width: right - left, height: line))
			if two {
				let small = min(11, max(7.5, 10 * scale))
				context.draw(Text(facts(n)).font(.system(size: small).monospacedDigit()).foregroundColor(Ink.dim), in: CGRect(x: left, y: top + line, width: right - left, height: small * 1.3))
			}
		}
		for n in frame {
			let box = rect(n)
			let tint = tone(nodes[n].look)
			let lit = picked(n) || focus == .node(n)
			let shape = Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: Ink.card)
			let deep = Drawing.tint(nodes[n].look)
			context.fill(shape, with: .color(Iso.mix(deep, lit ? 0.2 : 0.13, Iso.paper)))
			context.stroke(shape, with: .color(picked(n) || nodes[n].id == face.root ? Ink.accent : lit ? tint : Iso.mix(deep, 0.5, Iso.paper)), lineWidth: picked(n) ? 2 : 1.5)
			title(n, CGRect(x: box.minX, y: box.minY, width: box.width, height: min(box.height, heads[n] * scale)), &context)
		}
		struct Key: Hashable {
			let style: Int
			let look: String
			let width: Int
			let own: Bool
		}
		let crowd = min(0.5, max(0.1, 60 / Double(max(1, wires.count))))
		func strokes(_ list: [Wire], _ context: inout GraphicsContext) {
			guard !list.isEmpty else { return }
			var paths: [Key: Path] = [:]
			var tips: [String: Path] = [:]
			var ports: [String: Path] = [:]
			let lit = list[0].lit
			let tip = min(7, max(3.5, 10 * scale))
			func fade(_ inner: Bool, _ own: Bool) -> Double {
				lit ? 1 : focus != nil ? 0.07 : own ? 0.14 : inner ? 0.26 : crowd
			}
			let inner = list[0].inner
			for wire in list {
				let look = wire.imports > 0 && wire.style == 2 ? "dependency" : nodes[wire.to].look
				let thick = wire.inner ? 1 : min(5, 0.8 + 0.45 * log2(CGFloat(wire.total))) * min(1.2, max(0.35, scale * 1.6))
				let own = card(wire.from) == card(wire.to)
				let key = Key(style: wire.style, look: look, width: max(1, Int((thick * 2).rounded())), own: own)
				let a = screen(wire.a), b = screen(wire.b)
				paths[key, default: Path()].move(to: a)
				paths[key, default: Path()].addCurve(to: b, control1: screen(wire.c), control2: screen(wire.d))
				var head = Path()
				head.move(to: b)
				head.addLine(to: CGPoint(x: b.x - tip, y: b.y - tip * 0.55))
				head.addLine(to: CGPoint(x: b.x - tip, y: b.y + tip * 0.55))
				head.closeSubpath()
				tips[own ? "\t" + look : look, default: Path()].addPath(head)
				if scale >= 0.3 {
					ports[look, default: Path()].addEllipse(in: CGRect(x: a.x - 2, y: a.y - 2, width: 4, height: 4))
				}
			}
			for (key, path) in paths {
				context.stroke(path, with: .color(tone(key.look).opacity(fade(inner, key.own))), style: StrokeStyle(lineWidth: CGFloat(key.width) / 2 + (lit ? 0.6 : 0), lineCap: .round, dash: Circuit.dashes[key.style]))
			}
			for (look, path) in tips {
				let own = look.hasPrefix("\t")
				context.fill(path, with: .color(tone(own ? String(look.dropFirst()) : look).opacity(min(1, fade(inner, own) * 1.6))))
			}
			for (look, path) in ports {
				context.fill(path, with: .color(tone(look).opacity(min(1, fade(inner, false) * 1.6))))
			}
		}
		strokes(wires.filter { !$0.lit && !$0.inner }, &context)
		var bars: [String: Path] = [:]
		let depth = min(5, 4 * scale)
		if depth >= 1.5 {
			var sides: [String: (Path, Path)] = [:]
			for n in cards {
				let box = rect(n).insetBy(dx: 0.5, dy: 0.5)
				guard box.height >= 6 else { continue }
				let key = nodes[n].look + (dimmed(n) ? "\t" : "")
				let rise = CGPoint(x: depth * Iso.slope, y: depth / 2)
				var (right, under) = sides[key] ?? (Path(), Path())
				right.addLines([CGPoint(x: box.maxX, y: box.minY + Ink.row), CGPoint(x: box.maxX + rise.x, y: box.minY + Ink.row + rise.y), CGPoint(x: box.maxX + rise.x, y: box.maxY + rise.y), CGPoint(x: box.maxX, y: box.maxY)])
				right.closeSubpath()
				under.addLines([CGPoint(x: box.minX + Ink.row, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.maxX + rise.x, y: box.maxY + rise.y), CGPoint(x: box.minX + Ink.row + rise.x, y: box.maxY + rise.y)])
				under.closeSubpath()
				sides[key] = (right, under)
			}
			for (key, faces) in sides {
				let faded = key.hasSuffix("\t")
				let deep = Drawing.tint(faded ? String(key.dropLast()) : key)
				var layer = context
				layer.opacity = faded ? 0.35 : 1
				layer.fill(faces.0, with: .color(Iso.mix(deep, 0.42, Iso.paper)))
				layer.fill(faces.1, with: .color(Iso.mix(deep, 0.58, Iso.paper)))
			}
		}
		for n in cards {
			let box = rect(n)
			let node = nodes[n]
			let tint = tone(node.look)
			let lit = focus == .node(n) || ends.contains(n)
			let faded = dimmed(n)
			var layer = context
			layer.opacity = faded ? 0.35 : node.state == "planned" ? 0.6 : 1
			let shape = Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(Ink.row, box.height / 4))
			layer.fill(shape, with: .color(Ink.slab))
			layer.fill(shape, with: .color(tint.opacity(focus == .node(n) ? 0.26 : 0.1)))
			layer.stroke(shape, with: .color(picked(n) || node.id == face.root ? Ink.accent : tint.opacity(lit ? 1 : 0.45)), lineWidth: picked(n) ? 2 : 1)
			let full = node.kind == "file" && open[n] && !kids[n].isEmpty
			let head = CGRect(x: box.minX, y: box.minY, width: box.width, height: full ? Circuit.head * scale : box.height)
			title(n, head, &layer)
			guard full else { continue }
			if head.height >= 6 {
				layer.stroke(Path { $0.move(to: CGPoint(x: box.minX, y: head.maxY - 1)); $0.addLine(to: CGPoint(x: box.maxX, y: head.maxY - 1)) }, with: .color(tint.opacity(0.3)), lineWidth: 1)
			}
			guard rows(n, scale) else {
				for row in kids[n] where scale * Circuit.row >= 1 {
					let line = rect(row)
					bars[faded ? "" : nodes[row].look, default: Path()].addRect(CGRect(x: line.minX + 5 * scale, y: line.minY + line.height * 0.3, width: line.width * min(0.85, 0.2 + CGFloat(short(row).count) * 0.028), height: max(0.5, line.height * 0.4)))
				}
				continue
			}
			for row in kids[n] where frames[row].intersects(view) {
				let line = rect(row)
				let look = nodes[row].look
				let marked = picked(row)
				var inked = layer
				inked.opacity = focus == nil || ends.contains(row) || focus == .node(n) || within.map({ inside(row, $0) }) == true ? 1 : 0.4
				if marked || ends.contains(row) {
					inked.fill(Path(roundedRect: line, cornerRadius: min(Ink.chip, line.height / 3)), with: .color(marked ? Ink.chosen : Ink.hover))
				}
				if marked {
					inked.stroke(Path(roundedRect: line.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(Ink.chip, line.height / 3)), with: .color(Ink.accent), lineWidth: 1)
				}
				guard line.height >= 5 else {
					inked.fill(Path(CGRect(x: line.minX + 5 * scale, y: line.midY - 0.75, width: line.width * 0.5, height: 1.5)), with: .color(tone(look).opacity(0.6)))
					continue
				}
				let font = min(11, max(7.5, line.height * 0.62))
				var left = line.minX + (nested[row] ? 18 : 5) * scale
				symbol(Drawing.glyphs[look] ?? "circle", tone(look), CGRect(x: left, y: line.midY - font / 2, width: font, height: font), &inked)
				left += font + 4
				if line.height >= 7.5, line.maxX - left >= 12 {
					inked.draw(Text(short(row)).font(.system(size: font)).foregroundColor(Ink.fg), in: CGRect(x: left, y: line.midY - font * 0.65, width: line.maxX - left - 4, height: font * 1.3))
				}
			}
		}
		for (look, path) in bars {
			context.fill(path, with: .color((look.isEmpty ? Ink.dim : tone(look)).opacity(look.isEmpty ? 0.15 : 0.45)))
		}
		strokes(wires.filter { !$0.lit && $0.inner }, &context)
		strokes(wires.filter(\.lit), &context)
	}

	struct Minimap: View, Equatable {
		let circuit: Circuit

		static func == (a: Minimap, b: Minimap) -> Bool {
			a.circuit === b.circuit
		}

		var body: some View {
			Canvas { context, size in
				let unit = size.width / circuit.size.width
				var paths: [String: Path] = [:]
				var faint: [String: Path] = [:]
				for (n, frame) in circuit.frames.enumerated() where !frame.isNull && !circuit.isRow(n) {
					let box = CGRect(x: frame.minX * unit, y: frame.minY * unit, width: max(1, frame.width * unit), height: max(1, frame.height * unit))
					if circuit.isFolder(n), circuit.open[n] {
						faint[circuit.nodes[n].look, default: Path()].addRect(box)
					} else {
						paths[circuit.nodes[n].look, default: Path()].addRect(box)
					}
				}
				for (look, path) in faint {
					context.fill(path, with: .color(Color(nsColor: Drawing.tint(look)).opacity(0.08)))
				}
				for (look, path) in paths {
					context.fill(path, with: .color(Color(nsColor: Drawing.tint(look)).opacity(0.6)))
				}
			}
		}
	}

	struct Legend: View {
		var body: some View {
			HStack(spacing: 10) {
				ForEach(Array(["calls", "uses", "imports"].enumerated()), id: \.offset) { style, name in
					HStack(spacing: 4) {
						Canvas { context, size in
							let path = Path { $0.move(to: CGPoint(x: 0, y: size.height / 2)); $0.addLine(to: CGPoint(x: size.width - 4, y: size.height / 2)) }
							context.stroke(path, with: .color(Ink.fg), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: Circuit.dashes[style]))
							context.fill(Path { $0.move(to: CGPoint(x: size.width, y: size.height / 2)); $0.addLine(to: CGPoint(x: size.width - 5, y: size.height / 2 - 3)); $0.addLine(to: CGPoint(x: size.width - 5, y: size.height / 2 + 3)) }, with: .color(Ink.fg))
						}
						.frame(width: 24, height: 8)
						Text(name).lineLimit(1).fixedSize()
					}
				}
			}
		}
	}

	struct Site: Equatable {
		let path: String
		let line: Int
		let symbol: String
		let label: String
	}

	struct Panel: View {
		struct Entry {
			let target: String
			let glyph: String
			let look: String
			let name: String
			let detail: String
		}

		struct Group {
			let title: String
			let entries: [Entry]
		}

		struct Line: Identifiable {
			let id: Int
			let title: String
			let entry: Entry?
		}

		let circuit: Circuit
		let mark: [String]
		let sites: [Site]?
		let reveal: (String) -> Void
		let open: (String) -> Void
		let scope: (Drawing.Node) -> Void
		let close: () -> Void

		func entry(_ n: Int, _ detail: String, _ name: String = "") -> Entry {
			let node = circuit.nodes[n]
			return Entry(target: node.id, glyph: Drawing.glyphs[node.look] ?? "circle", look: node.look, name: name.isEmpty ? node.label : name, detail: detail)
		}

		func site(_ node: Drawing.Node) -> String {
			node.path + (node.line.map { ":\($0)" } ?? "")
		}

		var groups: [Group] {
			let found = mark.compactMap { circuit.at[$0] }
			guard found.count == mark.count, let first = found.first else { return [] }
			if found.count == 2 {
				let between = circuit.links.filter { circuit.inside($0.from, first) && circuit.inside($0.to, found[1]) }.sorted { $0.total > $1.total }
				let entries = between.prefix(200).map { link in
					entry(link.to, Circuit.Wire(from: 0, to: 0, calls: link.calls, uses: link.uses, imports: link.imports).said, circuit.nodes[link.from].label + " → " + circuit.nodes[link.to].label)
				}
				return [Group(title: "from", entries: [entry(first, circuit.nodes[first].path)]), Group(title: "to", entries: [entry(found[1], circuit.nodes[found[1]].path)]), Group(title: "\(between.count) " + (between.count == 1 ? "link" : "links"), entries: entries)]
			}
			let node = circuit.nodes[first]
			var out = [Group(title: "defined in", entries: node.path.isEmpty ? [] : [entry(first, site(node), (node.path as NSString).lastPathComponent)])]
			func tally(_ list: [(Int, Int)]) -> [Entry] {
				list.reduce(into: [Int: Int]()) { $0[$1.0, default: 0] += $1.1 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(200).map { n, count in
					entry(n, "\(count) · " + site(circuit.nodes[n]))
				}
			}
			if node.kind == "symbol" {
				if let sites {
					let used = sites.map { site -> Entry in
						let held = circuit.at[site.symbol].map { circuit.nodes[$0] }
						let look = held?.look ?? "file"
						return Entry(target: held == nil ? "file:" + site.path : site.symbol, glyph: Drawing.glyphs[look] ?? "circle", look: look, name: site.label.isEmpty ? "top level" : site.label, detail: site.path + ":\(site.line)")
					}
					out.append(Group(title: "used in \(used.count) " + (used.count == 1 ? "place" : "places"), entries: used))
				} else {
					out.append(Group(title: "reading use sites", entries: []))
				}
				let uses = tally(circuit.links.filter { $0.from == first }.map { ($0.to, $0.total) })
				out.append(Group(title: "uses \(uses.count)", entries: uses))
				return out
			}
			var users: [(Int, Int)] = [], used: [(Int, Int)] = []
			for bundle in circuit.bundles {
				let from = circuit.inside(bundle.sum.from, first), to = circuit.inside(bundle.sum.to, first)
				if to, !from { users.append((bundle.sum.from, bundle.sum.total)) }
				if from, !to { used.append((bundle.sum.to, bundle.sum.total)) }
			}
			let above = tally(users), below = tally(used)
			out.append(Group(title: "used by \(above.count)", entries: above))
			out.append(Group(title: "uses \(below.count)", entries: below))
			return out
		}

		var body: some View {
			let found = mark.compactMap { circuit.at[$0] }.map { circuit.nodes[$0] }
			var lines: [Line] = []
			for group in groups {
				lines.append(Line(id: lines.count, title: group.title, entry: nil))
				for entry in group.entries {
					lines.append(Line(id: lines.count, title: "", entry: entry))
				}
			}
			let tall = lines.reduce(CGFloat(0)) { $0 + ($1.entry == nil ? 22 : 38) }
			return VStack(alignment: .leading, spacing: 6) {
				HStack(spacing: 7) {
					Image(systemName: Drawing.glyphs[found.first?.look ?? ""] ?? "circle").font(.system(size: 12)).foregroundStyle(Color(nsColor: Drawing.tint(found.first?.look ?? "")))
					Text(found.map(\.label).joined(separator: " → ")).font(.system(size: 12, weight: .semibold)).lineLimit(2)
					Spacer(minLength: 4)
					if found.count == 1, let node = found.first {
						if Drawing.aim(node) != nil {
							Icon(name: "scope", size: 10, tip: "Draw only this and what is around it") { scope(node) }
						}
						if !node.path.isEmpty {
							Icon(name: "arrow.up.forward.square", size: 10, tip: "Open in the editor, or double click it on the map") { open(node.id) }
						}
					}
					Icon(name: "xmark", size: 10, tip: "Deselect") { close() }
				}
				ScrollView {
					LazyVStack(alignment: .leading, spacing: 2) {
						ForEach(lines) { line in
							if let entry = line.entry {
								Hover { over in
									HStack(alignment: .firstTextBaseline, spacing: 6) {
										Image(systemName: entry.glyph).font(.system(size: 10)).foregroundStyle(Color(nsColor: Drawing.tint(entry.look))).frame(width: 12)
										VStack(alignment: .leading, spacing: 1) {
											Text(entry.name).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
											Text(entry.detail).font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.head)
										}
										Spacer(minLength: 0)
									}
									.padding(.horizontal, 6).padding(.vertical, 3)
									.background(RoundedRectangle(cornerRadius: Ink.row).fill(over ? Ink.hover : Color.clear))
									.contentShape(Rectangle())
									.cursor(.pointingHand).onTapGesture { reveal(entry.target) }
								}
								.tip("Show on the map")
							} else {
								Text(line.title.uppercased()).font(.system(size: 10, weight: .medium)).tracking(0.6).foregroundStyle(Ink.dim).padding(.top, 4)
							}
						}
					}
					.frame(maxWidth: .infinity, alignment: .leading)
				}
				.frame(maxHeight: min(420, tall + 4))
			}
			.padding(10)
			.frame(width: 320)
			.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.slab))
			.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(Ink.line, lineWidth: 1))
		}
	}
}
