import AppKit
import SwiftUI
import Chrome
import SceneKit

struct Drawing: View {
	struct Node {
		let id: String
		let kind: String
		let label: String
		let parent: String
		let layer: Int
		let form: String
		let note: String
		let path: String
		let line: Int?
		let state: String

		var look: String {
			Drawing.look(kind, form)
		}
	}

	struct Tier {
		var slots: [String: CGFloat] = [:]
		static let stack = 10
		var rows: [String: Int] = [:]
		var drops: [String: Int] = [:]
		var deep: [Int] = []
		var bands: [String] = []
		var width: CGFloat = 0
	}

	final class Camera {
		var far: CGFloat = 0
		var aim = SCNVector3(0, 0, 0)
		var zoomed = 1.0
		var fit: CGFloat = 1
		var size = CGSize.zero
		var key = ""
	}

	final class Nest {
		static let steps: [CGFloat] = [0.2, 0.45, 0.9]
		static let closest: CGFloat = 4
		static let most = 900
		static let card = CGSize(width: 150, height: 24)
		var nodes: [Node] = []
		var at: [String: Int] = [:]
		var near: [String: [Tie]] = [:]
		var kids: [[Int]] = []
		var tops: [Int] = []
		var ranks: [Int] = []
		var heads: [CGFloat] = []
		var frames: [CGRect] = []
		var size = CGSize(width: 1, height: 1)

		init() {}

		init(_ nodes: [Node], _ ties: [Tie], _ parents: [String: String] = [:]) {
			self.nodes = nodes
			at = Dictionary(nodes.enumerated().map { ($0.element.id, $0.offset) }) { first, _ in first }
			for tie in ties where tie.rel != "contains" {
				near[tie.from, default: []].append(tie)
				near[tie.to, default: []].append(tie)
			}
			kids = Array(repeating: [], count: nodes.count)
			ranks = nodes.map(Nest.rank)
			heads = Array(repeating: 0, count: nodes.count)
			frames = Array(repeating: .zero, count: nodes.count)
			for (n, node) in nodes.enumerated() {
				var held = node.parent
				while !held.isEmpty, at[held] == nil {
					held = parents[held] ?? ""
				}
				if let up = at[held], up != n {
					kids[up].append(n)
				} else {
					tops.append(n)
				}
			}
			tops.forEach(measure)
			let (places, all) = pack(tops)
			for (n, place) in zip(tops, places) {
				settle(n, place)
			}
			size = CGSize(width: max(all.width, 1), height: max(all.height, 1))
		}

		static func rank(_ node: Node) -> Int {
			switch node.kind {
			case "project", "package", "dir", "plan": return 0
			case "symbol": return ["const", "variable"].contains(node.form) ? 3 : 2
			default: return 1
			}
		}

		static func level(_ scale: CGFloat) -> Int {
			steps.filter { scale >= $0 }.count
		}

		func pack(_ list: [Int]) -> ([CGPoint], CGSize) {
			let gap: CGFloat = 8
			let area = list.reduce(CGFloat(0)) { $0 + (frames[$1].width + gap) * (frames[$1].height + gap) }
			let widest = list.map { frames[$0].width }.max() ?? 0
			let order = list.indices.sorted { a, b in
				let (x, y) = (list[a], list[b])
				if ranks[x] != ranks[y] { return ranks[x] < ranks[y] }
				if frames[x].height != frames[y].height { return frames[x].height > frames[y].height }
				return nodes[x].label < nodes[y].label
			}
			func shelve(_ target: CGFloat) -> ([CGPoint], CGSize) {
				var places = Array(repeating: CGPoint.zero, count: list.count)
				var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, wide: CGFloat = 0
				for n in order {
					let box = frames[list[n]].size
					if x > 0, x + box.width > target {
						y += row + gap
						x = 0
						row = 0
					}
					places[n] = CGPoint(x: x, y: y)
					wide = max(wide, x + box.width)
					x += box.width + gap
					row = max(row, box.height)
				}
				return (places, CGSize(width: wide, height: y + row))
			}
			func spread(_ size: CGSize) -> CGFloat {
				max(size.width / 1.6, size.height)
			}
			return [1.2, 1.5, 1.9, 2.4, 3].map { shelve(max(widest, sqrt(area * $0))) }.min { spread($0.1) < spread($1.1) } ?? ([], .zero)
		}

		func measure(_ n: Int) {
			let held = kids[n]
			guard !held.isEmpty else {
				frames[n].size = ranks[n] >= 2 ? Nest.card : CGSize(width: Nest.card.width, height: 40)
				return
			}
			held.forEach(measure)
			var places: [CGPoint] = []
			var content = CGSize.zero
			if held.allSatisfy({ ranks[$0] >= 2 && kids[$0].isEmpty }) {
				kids[n] = held.sorted { (ranks[$0], nodes[$0].line ?? 0, nodes[$0].label) < (ranks[$1], nodes[$1].line ?? 0, nodes[$1].label) }
				let across = max(1, Int((Double(held.count) * Double(Nest.card.height / Nest.card.width) * 1.6).squareRoot().rounded()))
				let pitch = CGSize(width: Nest.card.width + 4, height: Nest.card.height + 4)
				places = held.indices.map { CGPoint(x: CGFloat($0 % across) * pitch.width, y: CGFloat($0 / across) * pitch.height) }
				content = CGSize(width: CGFloat(min(across, held.count)) * pitch.width - 4, height: CGFloat((held.count + across - 1) / across) * pitch.height - 4)
			} else {
				(places, content) = pack(held)
			}
			heads[n] = ranks[n] == 0 ? max(48, min(260, content.height * 0.05)) : 26
			for (kid, place) in zip(kids[n], places) {
				frames[kid].origin = CGPoint(x: place.x + 6, y: place.y + heads[n])
			}
			frames[n].size = CGSize(width: max(content.width + 12, Nest.card.width), height: heads[n] + content.height + 6)
		}

		func settle(_ n: Int, _ origin: CGPoint) {
			frames[n].origin = origin
			for kid in kids[n] {
				settle(kid, CGPoint(x: origin.x + frames[kid].minX, y: origin.y + frames[kid].minY))
			}
		}

		func walk(_ view: CGRect, _ scale: CGFloat, _ visit: (Int, Bool) -> Void) {
			let level = Nest.level(scale)
			func step(_ n: Int) {
				let box = frames[n]
				guard box.intersects(view), box.width * scale >= 3 else { return }
				let open = box.width * scale >= 28 && kids[n].contains { ranks[$0] <= level }
				visit(n, open)
				guard open else { return }
				for kid in kids[n] where ranks[kid] <= level {
					step(kid)
				}
			}
			for n in tops where ranks[n] <= level {
				step(n)
			}
		}

		func hit(_ point: CGPoint, _ scale: CGFloat) -> Node? {
			var found: Node?
			walk(CGRect(x: point.x, y: point.y, width: 0.01, height: 0.01), scale) { n, _ in
				if frames[n].contains(point) {
					found = nodes[n]
				}
			}
			return found
		}

		var unit: CGFloat {
			40 / max(size.width, size.height)
		}

		func place(_ n: Int) -> SCNVector3 {
			let box = frames[n]
			let x = ranks[n] >= 2 ? box.minX + 6 : box.midX
			let y = kids[n].isEmpty ? box.midY : box.minY + heads[n] / 2
			return SCNVector3((x - size.width / 2) * unit, (size.height / 2 - y) * unit, CGFloat(ranks[n]) * 0.02)
		}

		static func key(_ far: CGFloat, _ aim: SCNVector3) -> String {
			let level = Orbit.Code.level(far)
			guard level > 0 else { return "0" }
			let grid = max(0.3, far * 0.3)
			return "\(level):\(Int(log2(far) * 2)):\(Int((aim.x / grid).rounded())):\(Int((aim.y / grid).rounded()))"
		}

		func spread(_ far: CGFloat, _ aim: SCNVector3) -> ([Galaxy.Spot], [(String, String)]) {
			let level = Orbit.Code.level(far)
			let reach = far * 0.9
			var close: [(Int, CGFloat)] = []
			for n in nodes.indices where ranks[n] <= level {
				let at = place(n)
				let x: CGFloat = at.x - aim.x
				let y: CGFloat = at.y - aim.y
				let gap = hypot(x, y)
				if ranks[n] == 0 {
					close.append((n, gap - 1000))
				} else if gap < reach {
					close.append((n, gap))
				}
			}
			let list = close.sorted { $0.1 < $1.1 }.prefix(Nest.most).map(\.0)
			let font: CGFloat = 0.013 * [36, 12, 5.5, 2.5][level]
			var boxes: [CGRect] = []
			var named: Set<Int> = []
			for n in list.sorted(by: { (ranks[$0], -(near[nodes[$0].id]?.count ?? 0)) < (ranks[$1], -(near[nodes[$1].id]?.count ?? 0)) }) where named.count < 80 {
				let at = place(n)
				let box = CGRect(x: at.x + 0.08, y: at.y - font * 0.6, width: font * (0.42 * CGFloat(min(28, nodes[n].label.count)) + 0.25), height: font * 1.2)
				guard !boxes.contains(where: { $0.intersects(box) }) else { continue }
				boxes.append(box)
				named.insert(n)
			}
			let small = max(0.008, min(0.05, Nest.card.height * unit * 0.45))
			let spots = list.map { n in
				let node = nodes[n]
				let degree = CGFloat(near[node.id]?.count ?? 0)
				let size = ranks[n] == 0 ? min(0.3, 0.08 + 0.03 * log2(1 + degree)) : ranks[n] == 1 ? min(0.09, small * 1.6) : small
				let site = node.path.isEmpty ? "" : node.path + (node.line.map { ":\($0)" } ?? "")
				let name = node.kind == "dir" || node.kind == "package" ? (node.label as NSString).lastPathComponent : node.label
				return Galaxy.Spot(id: node.id, kind: node.kind, title: node.label, detail: [site, node.note].filter { !$0.isEmpty }.joined(separator: "\n"), color: Drawing.tint(node.look), size: size, at: place(n), live: false, label: named.contains(n) ? String(name.prefix(28)) : "", target: node.path, font: font)
			}
			let shown = Set(list.map { nodes[$0].id })
			var links: [(String, String)] = []
			for n in list where links.count < Nest.most {
				for tie in near[nodes[n].id] ?? [] where tie.from == nodes[n].id && shown.contains(tie.to) {
					links.append((tie.from, tie.to))
				}
			}
			for n in list where links.count < Nest.most * 2 && shown.contains(nodes[n].parent) {
				links.append((nodes[n].parent, nodes[n].id))
			}
			return (spots, links)
		}
	}

	struct Atlas: View, Equatable {
		let nest: Nest
		let scale: CGFloat
		let shift: CGPoint
		let over: String
		let root: String

		static func == (a: Atlas, b: Atlas) -> Bool {
			a.nest === b.nest && a.scale == b.scale && a.shift == b.shift && a.over == b.over && a.root == b.root
		}

		var body: some View {
			Canvas { context, size in
				var drawn: [String: CGRect] = [:]
				var leaves: [String] = []
				var tones: [String: Color] = [:]
				var marks: [String: GraphicsContext.ResolvedImage] = [:]
				func tone(_ look: String) -> Color {
					if let held = tones[look] { return held }
					let made = Color(nsColor: Drawing.tint(look))
					tones[look] = made
					return made
				}
				nest.walk(CGRect(x: -shift.x / scale, y: -shift.y / scale, width: size.width / scale, height: size.height / scale), scale) { n, open in
					let node = nest.nodes[n]
					let frame = nest.frames[n]
					let box = CGRect(x: frame.minX * scale + shift.x, y: frame.minY * scale + shift.y, width: frame.width * scale, height: frame.height * scale)
					let look = node.look
					let tint = tone(look)
					let held = node.id == over
					drawn[node.id] = box
					if !open {
						leaves.append(node.id)
					}
					let shape = Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(Ink.row, box.height / 4))
					context.fill(shape, with: .color(tint.opacity(held ? 0.3 : open ? 0.04 : 0.14)))
					context.stroke(shape, with: .color(node.id == root ? Ink.accent : tint.opacity(held ? 1 : 0.45)), lineWidth: node.id == root ? 2 : 1)
					let head = open ? nest.heads[n] * scale : box.height
					guard box.width >= 30, head >= 9 else { return }
					let font = min(11, max(7.5, head * 0.55))
					let line = font * 1.35
					let top = box.minY + max(0, (min(head, 28) - line) / 2)
					var left = box.minX + 4
					var right = box.maxX - 4
					if box.width >= 48, head >= 14 {
						let mark = marks[look] ?? context.resolve(Image(systemName: Drawing.glyphs[look] ?? "circle"))
						marks[look] = mark
						var ink = mark
						ink.shading = .color(tint)
						let fit = font / max(mark.size.width, mark.size.height, 1)
						let drawing = CGSize(width: mark.size.width * fit, height: mark.size.height * fit)
						context.draw(ink, in: CGRect(x: left + (font - drawing.width) / 2, y: top + (line - drawing.height) / 2, width: drawing.width, height: drawing.height))
						left += font + 4
					}
					let links = nest.near[node.id]?.count ?? 0
					if links > 0, !open, box.width >= 110 {
						context.draw(Text("\(links)").font(.system(size: font * 0.85, weight: .semibold)).foregroundColor(tint), at: CGPoint(x: right, y: top + line / 2), anchor: .trailing)
						right -= 26
					}
					guard right - left >= 14 else { return }
					let name = ["dir", "package", "file"].contains(node.kind) ? (node.label as NSString).lastPathComponent : node.label
					context.draw(Text(name).font(.system(size: font, weight: .semibold)).foregroundColor(Ink.fg), in: CGRect(x: left, y: top, width: right - left, height: line))
				}
				func curve(_ path: inout Path, _ a: CGRect, _ b: CGRect) {
					let from = CGPoint(x: a.midX, y: a.midY), to = CGPoint(x: b.midX, y: b.midY)
					let bend = max(abs(to.y - from.y) * 0.5, 16)
					path.move(to: from)
					path.addCurve(to: to, control1: CGPoint(x: from.x, y: from.y + bend), control2: CGPoint(x: to.x, y: to.y - bend))
				}
				func wire(_ path: Path, _ tie: Tie, _ strong: Bool) {
					let look = tie.rel == "imports" ? "dependency" : nest.at[tie.to].map { nest.nodes[$0].look } ?? "symbol"
					context.stroke(path, with: .color(tone(look).opacity(strong ? 1 : over.isEmpty ? 0.35 : 0.1)), style: StrokeStyle(lineWidth: strong ? 1.6 : 0.8, dash: [3, 3]))
				}
				let ends = Set(leaves)
				var seen: [Tie] = []
				for id in leaves where seen.count <= 600 {
					for tie in nest.near[id] ?? [] where tie.from == id && ends.contains(tie.to) {
						seen.append(tie)
					}
				}
				if seen.count <= 600 {
					for (_, held) in Dictionary(grouping: seen, by: { $0.rel == "imports" ? "" : nest.at[$0.to].map { nest.nodes[$0].look } ?? "" }) {
						var path = Path()
						for tie in held {
							if let a = drawn[tie.from], let b = drawn[tie.to] { curve(&path, a, b) }
						}
						wire(path, held[0], false)
					}
				}
				for tie in (nest.near[over] ?? []).prefix(300) {
					var other = tie.from == over ? tie.to : tie.from
					while drawn[other] == nil, let n = nest.at[other] {
						other = nest.nodes[n].parent
					}
					guard other != over, let here = drawn[over], let there = drawn[other] else { continue }
					var path = Path()
					curve(&path, tie.from == over ? here : there, tie.from == over ? there : here)
					wire(path, tie, true)
				}
			}
		}
	}

	struct Overview: View, Equatable {
		let nest: Nest

		static func == (a: Overview, b: Overview) -> Bool {
			a.nest === b.nest
		}

		var body: some View {
			Canvas { context, size in
				let unit = size.width / nest.size.width
				var tones: [String: Color] = [:]
				for (n, frame) in nest.frames.enumerated() where nest.ranks[n] <= 1 {
					let look = nest.nodes[n].look
					let tint = tones[look] ?? Color(nsColor: Drawing.tint(look))
					tones[look] = tint
					context.fill(Path(CGRect(x: frame.minX * unit, y: frame.minY * unit, width: max(1, frame.width * unit), height: max(1, frame.height * unit))), with: .color(tint.opacity(nest.ranks[n] == 0 ? 0.1 : 0.6)))
				}
			}
		}
	}

	struct Tie {
		let from: String
		let to: String
		let rel: String
		let weight: Int
	}

	static let cli = NSHomeDirectory() + "/.local/bin/slyed"
	static let dense = 400
	static let kinds: [(String, String, Int)] = [("project", "projects", 0xd5b778), ("plan", "plans", 0xf2a66b), ("package", "packages", 0xe8bf6a), ("dir", "dirs", 0xe06c75), ("file", "files", 0x6aab73), ("symbol", "symbols", 0xe5c07b), ("dependency", "dependencies", 0xb48ead), ("external", "externals", 0x2aacb8), ("task", "tasks", 0x56a8f5), ("record", "records", 0xff7eb6), ("question", "questions", 0xe5989b), ("worktree", "worktrees", 0x7aa2f7), ("session", "sessions", 0x57c1c8), ("agent", "agents", 0xbb9af7), ("tool", "tools", 0xa9b1bd), ("command", "commands", 0xc9a26d), ("skill", "skills", 0xf7768e)]
	static let forms: [(String, String, Int)] = [("function", "functions", 0x78beff), ("method", "methods", 0xc77dbb), ("variable", "variables", 0xef8221), ("const", "constants", 0x9ece6a), ("type", "types", 0x42c3d4)]
	static let shades: [(String, String, Int)] = kinds.flatMap { $0.0 == "symbol" ? forms + [$0] : [$0] }
	static let others = [0x57c1c8, 0xc9a26d, 0x7aa2f7, 0xf7768e, 0x9ece6a, 0xbb9af7]
	static let lift: [String: CGFloat] = ["task": 1.4, "record": -1.4, "plan": 0.8]
	@ObservedObject var model: Model
	let scope: String
	var within = ""
	var page = false
	var zoomed = 1.0
	var lens = ""
	@State private var shape = ""
	@State private var tiered = Tier()
	@State private var degrees: [String: Int] = [:]
	@State private var chosen = ""
	@State private var term = ""
	@State private var nodes: [Node] = []
	@State private var loaded: [Node] = []
	@State private var muted: Set<String> = []
	@State private var camera = Camera()
	@State private var ties: [Tie] = []
	@State private var laid: ([Galaxy.Spot], [(String, String)]) = ([], [])
	@State private var title = ""
	@State private var base = ""
	@State private var zoom: CGFloat = 1
	@State private var pinch: CGFloat = 1
	@State private var inside = false
	@State private var wheel: Any?
	@State private var whole = false
	@State private var pointer = CGPoint.zero
	@State private var problem = ""
	@State private var loading = false
	@State private var plans: [(Int, String)] = []
	@State private var over = ""
	@State private var kept = ""
	@State private var home: (String, SCNVector3, CGFloat)?
	@State private var nest = Nest()
	@State private var counted: [String: Int] = [:]
	@State private var mapped = false
	@State private var heavy = false
	@State private var aim: CGPoint?
	@State private var grip: CGPoint?

	var shown: String {
		chosen.isEmpty ? scope : chosen
	}

	var folder: String {
		!within.isEmpty ? within : model.atlas.isEmpty ? (model.repo.isEmpty ? model.root : model.repo) : model.atlas
	}

	var stacked: Bool {
		lens.isEmpty ? model.layers : lens == "layers"
	}

	static func degree(_ ties: [Tie]) -> [String: Int] {
		ties.filter { $0.rel != "contains" }.reduce(into: [String: Int]()) { sum, tie in
			sum[tie.from, default: 0] += 1
			sum[tie.to, default: 0] += 1
		}
	}

	static func look(_ kind: String, _ form: String) -> String {
		kind == "symbol" && forms.contains(where: { $0.0 == form }) ? form : kind
	}

	static func tint(_ kind: String) -> NSColor {
		Sheet.tone(shades.first { $0.0 == kind }?.2 ?? others[kind.utf8.reduce(0) { $0 + Int($1) } % others.count])
	}

	static func args(_ scope: String) -> [String] {
		let words = scope.split(separator: " ", maxSplits: 1).map(String.init)
		guard words.count > 1 else { return ["graph"] + words }
		return ["graph", words[0]] + (words[0] == "find" ? words[1].split(separator: " ").map(String.init) : [words[1]])
	}

	static func aim(_ node: Node) -> String? {
		switch node.kind {
		case "dir", "package", "file": return node.path.isEmpty ? nil : "box " + node.path
		case "symbol": return "box " + node.label
		default: return nil
		}
	}

	static func lay(_ nodes: [Node], _ ties: [Tie]) -> ([Galaxy.Spot], [(String, String)]) {
		var degree: [String: Int] = [:]
		for tie in ties {
			degree[tie.from, default: 0] += 1
			degree[tie.to, default: 0] += 1
		}
		func reach(_ count: Int) -> CGFloat {
			0.7 + 0.3 * sqrt(CGFloat(count))
		}
		let gold: CGFloat = 2.39996
		let known = Dictionary(nodes.map { ($0.id, $0) }) { first, _ in first }
		func home(_ node: Node) -> String {
			var up = known[node.parent]
			while let held = up, !["dir", "package", "plan"].contains(held.kind) {
				up = known[held.parent]
			}
			return up?.id ?? ""
		}
		let outer = nodes.filter { $0.kind == "dependency" || $0.kind == "external" }
		let homes = Dictionary(grouping: nodes.filter { !["project", "dir", "package", "plan", "dependency", "external"].contains($0.kind) && !home($0).isEmpty }, by: home)
		let groups = homes.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
		let anchors = Dictionary(uniqueKeysWithValues: groups.compactMap { group in known[group.key].map { (group.key, $0) } })
		let taken = Set(anchors.values.map(\.id) + outer.map(\.id) + groups.flatMap { $0.value.map(\.id) })
		let middle = nodes.filter { !taken.contains($0.id) }
		let wide = groups.map { reach($0.value.count) }.max() ?? 0
		let heart = middle.isEmpty ? 0 : 0.7 + 0.6 * sqrt(CGFloat(middle.count))
		let girth = groups.reduce(CGFloat(0)) { $0 + 2 * reach($1.value.count) + 0.6 }
		var ring = groups.count > 1 ? max(girth / (2 * .pi), wide * 1.2) : 0
		if heart > 0, !groups.isEmpty {
			ring = max(ring, heart + wide + 0.8)
		}
		let rim = max(max(ring + wide, heart) + 3, CGFloat(outer.count) * 0.55 / (2 * .pi))
		var at: [String: SCNVector3] = [:]
		for (n, group) in groups.enumerated() {
			let around = CGFloat(n) / CGFloat(groups.count) * .pi * 2
			let center = SCNVector3(ring * cos(around), 0, ring * sin(around))
			if let anchor = anchors[group.key] {
				at[anchor.id] = center
			}
			for (m, node) in group.value.enumerated() {
				let turn = CGFloat(m) * gold
				let out = 0.5 + 0.3 * sqrt(CGFloat(m + 1))
				at[node.id] = SCNVector3(center.x + out * cos(turn), CGFloat(m % 5 - 2) * 0.2, center.z + out * sin(turn))
			}
		}
		for (m, node) in middle.enumerated() {
			let turn = CGFloat(m) * gold
			let out = heart * sqrt(CGFloat(m) / CGFloat(middle.count))
			at[node.id] = SCNVector3(out * cos(turn), (lift[node.kind] ?? 0) + CGFloat(m % 3 - 1) * 0.15, out * sin(turn))
		}
		for (n, node) in outer.enumerated() {
			let around = CGFloat(n) / CGFloat(outer.count) * .pi * 2
			at[node.id] = SCNVector3(rim * cos(around), CGFloat(n % 3 - 1) * 0.7, rim * sin(around))
		}
		let named = Set(nodes.sorted { (degree[$0.id] ?? 0, $1.id) > (degree[$1.id] ?? 0, $0.id) }.prefix(40).map(\.id))
		let spots = nodes.compactMap { node -> Galaxy.Spot? in
			guard let place = at[node.id] else { return nil }
			let base = tint(node.look)
			let tone = node.state == "planned" ? base.blended(withFraction: 0.55, of: NSColor(white: 0.3, alpha: 1)) ?? base : base
			let site = node.path.isEmpty ? "" : node.path + (node.line.map { ":\($0)" } ?? "")
			return Galaxy.Spot(id: node.id, kind: node.kind, title: node.label, detail: [site, node.note].filter { !$0.isEmpty }.joined(separator: "\n"), color: tone, size: min(0.24, 0.03 + 0.032 * log2(1 + CGFloat(degree[node.id] ?? 0))),
				at: place, live: false, label: named.contains(node.id) ? String(node.label.prefix(28)) : "", target: node.path)
		}
		var once: Set<String> = []
		let links = ties.filter { at[$0.from] != nil && at[$0.to] != nil && once.insert($0.from + ">" + $0.to).inserted }.map { ($0.from, $0.to) }
		return (spots, links)
	}

	static func arrange(_ nodes: [Node], _ all: [Node], _ ties: [Tie], _ mapped: Bool, _ heavy: Bool, _ far: CGFloat, _ aim: SCNVector3) -> (Nest, Tier, ([Galaxy.Spot], [(String, String)])) {
		let nest = Nest(nodes, ties, Dictionary(all.map { ($0.id, $0.parent) }) { first, _ in first })
		return (nest, mapped ? Tier() : tier(nodes), heavy ? nest.spread(far, aim) : lay(nodes, ties))
	}

	static func band(_ node: Node) -> String {
		node.kind == "dir" ? "folder" : node.kind == "symbol" ? (node.form.isEmpty ? "symbol" : node.form) : node.kind
	}

	static func tier(_ nodes: [Node]) -> Tier {
		let known = Set(nodes.map(\.id))
		var kids: [String: [Node]] = [:]
		var tops: [Node] = []
		for node in nodes.sorted(by: { ($0.kind, $0.label) < ($1.kind, $1.label) }) {
			if known.contains(node.parent) {
				kids[node.parent, default: []].append(node)
			} else {
				tops.append(node)
			}
		}
		let layers = Array(Set(nodes.map(\.layer))).sorted()
		var out = Tier()
		out.deep = Array(repeating: 1, count: layers.count)
		func walk(_ node: Node) {
			let held = kids[node.id] ?? []
			guard !held.isEmpty else {
				out.slots[node.id] = out.width + 0.5
				out.width += 1
				return
			}
			let start = out.width
			let leaves = held.filter { kids[$0.id] == nil }
			for (at, leaf) in leaves.enumerated() {
				out.slots[leaf.id] = start + CGFloat(at / Tier.stack) + 0.5
				out.drops[leaf.id] = at % Tier.stack
				let row = layers.firstIndex(of: leaf.layer) ?? 0
				out.deep[row] = max(out.deep[row], min(leaves.count, Tier.stack))
			}
			out.width += CGFloat((leaves.count + Tier.stack - 1) / Tier.stack)
			held.filter { kids[$0.id] != nil }.forEach(walk)
			out.slots[node.id] = (start + out.width) / 2
		}
		tops.forEach(walk)
		for node in nodes {
			out.rows[node.id] = layers.firstIndex(of: node.layer) ?? 0
		}
		out.bands = layers.map { layer in
			var seen: [String] = []
			for node in nodes where node.layer == layer && !seen.contains(band(node)) {
				seen.append(band(node))
			}
			return seen.joined(separator: " · ")
		}
		return out
	}

	func layerPick(_ node: Node) {
		if let aim = Drawing.aim(node) {
			chosen = aim
		} else {
			pick(node.id)
		}
	}

	func climb(_ node: Node) {
		if node.kind == "project" {
			chosen = "repo"
		} else if let aim = Drawing.aim(node) {
			chosen = aim
		}
	}

	func node(_ id: String) -> Node? {
		nest.at[id].map { nest.nodes[$0] }
	}

	var trail: some View {
		var chain: [Node] = []
		var up = node(base)
		while let held = up {
			chain.insert(held, at: 0)
			up = node(held.parent)
		}
		return HStack(spacing: 4) {
			ForEach(Array(chain.enumerated()), id: \.element.id) { at, node in
				if at > 0 {
					Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(Ink.dim)
				}
				Hover { over in
					Text(node.kind == "dir" ? (node.label as NSString).lastPathComponent : node.label).font(.system(size: 11, weight: node.id == base ? .semibold : .regular)).foregroundStyle(node.id == base ? Ink.fg : over ? Color.white : Ink.dim).lineLimit(1)
						.padding(.horizontal, 6).padding(.vertical, 2)
						.background(RoundedRectangle(cornerRadius: Ink.chip).fill(over ? Ink.hover : Color.clear))
						.contentShape(Rectangle())
						.cursor(.pointingHand).onTapGesture { climb(node) }
				}
				.tip(node.path.isEmpty ? node.label : node.path)
			}
			Spacer(minLength: 0)
		}
		.padding(.horizontal, 10).padding(.vertical, 3).background(Ink.pane)
	}

	static let glyphs = ["project": "shippingbox", "package": "cube", "dir": "folder", "file": "doc.text", "symbol": "curlybraces", "dependency": "link", "external": "globe", "task": "checkmark.square", "record": "bookmark", "question": "questionmark.bubble", "plan": "map", "solution": "lightbulb", "worktree": "arrow.triangle.branch", "session": "terminal", "agent": "cpu", "tool": "wrench.adjustable", "command": "chevron.left.forwardslash.chevron.right", "skill": "sparkles", "function": "function", "method": "m.square", "variable": "character.cursor.ibeam", "const": "lock", "type": "t.square"]

	func box(_ node: Node, _ width: CGFloat, _ height: CGFloat, _ links: Int) -> some View {
		let tint = Color(nsColor: Drawing.tint(node.look))
		let root = node.id == base
		let held = over == node.id
		return HStack(alignment: .top, spacing: 5) {
			Image(systemName: Drawing.glyphs[node.look] ?? "circle").font(.system(size: 10, weight: .medium)).foregroundStyle(tint).frame(width: 12, height: 12)
			VStack(alignment: .leading, spacing: 1) {
				Text(node.kind == "dir" || node.kind == "file" ? (node.label as NSString).lastPathComponent : node.label).font(.system(size: 11, weight: .semibold)).lineLimit(1).truncationMode(.middle)
				Text(["worktree", "session", "agent", "tool", "command", "skill"].contains(node.kind) && !node.note.isEmpty ? node.note : Drawing.band(node)).font(.system(size: 8.5)).foregroundStyle(Ink.dim).lineLimit(1)
			}
			Spacer(minLength: 0)
			if links > 0 {
				Text("\(links)").font(.system(size: 8.5, weight: .semibold)).monospacedDigit().foregroundStyle(tint).padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(tint.opacity(0.18)))
			}
		}
		.padding(.horizontal, 6).padding(.vertical, 5)
		.frame(width: width, height: height)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.slab))
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(tint.opacity(held ? 0.3 : 0.1)))
		.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(root ? Ink.accent : tint.opacity(held ? 1 : 0.5), lineWidth: root ? 2 : 1))
		.opacity(node.state == "planned" ? 0.6 : 1)
		.contentShape(Rectangle())
		.onHover { inside in
			over = inside ? node.id : ""
			if inside { kept = node.id }
		}
		.onTapGesture(count: 2) { pick(node.id) }
		.cursor(.pointingHand).onTapGesture { layerPick(node) }
	}

	var layered: some View {
		let tier = tiered
		let known = Dictionary(nodes.map { ($0.id, $0) }) { first, _ in first }
		let degree = degrees
		return GeometryReader { area in
			let across = min(max(area.size.width / 6, 120), 190)
			let down = min(max(area.size.height / 5, 56), 84)
			let pitch = down * 0.72
			let gutter = across * 0.7
			let wide = gutter + tier.width * across
			let tall = tier.deep.map { down + CGFloat($0 - 1) * pitch }
			let tops = tall.indices.map { tall[..<$0].reduce(0, +) }
			let high = max(tall.reduce(0, +), down)
			let fit = whole ? min(1, area.size.width / max(wide, 1), area.size.height / max(high, 1)) : min(1, max(0.75, area.size.width / max(wide, 1)))
			let level = min(8, max(0.05, fit * zoom * pinch))
			let spot = { (id: String) -> CGPoint in
				let row = tier.rows[id] ?? 0
				return CGPoint(x: gutter + (tier.slots[id] ?? 0) * across, y: (row < tops.count ? tops[row] : 0) + down / 2 + CGFloat(tier.drops[id] ?? 0) * pitch)
			}
			ScrollView([.horizontal, .vertical]) {
				ZStack(alignment: .topLeading) {
					ForEach(Array(tier.bands.enumerated()), id: \.offset) { at, name in
						Rectangle().fill(at % 2 == 0 ? Color.white.opacity(0.025) : Color.clear).frame(width: wide, height: tall[at]).position(x: wide / 2, y: tops[at] + tall[at] / 2)
						Text(name.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.6).foregroundStyle(Ink.dim).lineLimit(2)
							.frame(width: gutter - 10, height: 30, alignment: .topLeading).contentShape(Rectangle()).tip(name).position(x: 5 + (gutter - 10) / 2, y: tops[at] + 21)
					}
					Canvas { context, _ in
						let half = down * 0.32
						for node in nodes where tier.slots[node.parent] != nil && (tier.drops[node.id] ?? 0) == 0 {
							let from = spot(node.parent), to = spot(node.id)
							let mid = to.y - down / 2
							var line = Path()
							line.move(to: CGPoint(x: from.x, y: from.y + half))
							line.addLine(to: CGPoint(x: from.x, y: mid))
							line.addLine(to: CGPoint(x: to.x, y: mid))
							line.addLine(to: CGPoint(x: to.x, y: to.y - half))
							context.stroke(line, with: .color(Color.white.opacity(0.22)), lineWidth: 1)
						}
						for tie in ties where tie.rel != "contains" && known[tie.from]?.parent != tie.to && known[tie.to]?.parent != tie.from {
							guard tier.slots[tie.from] != nil, tier.slots[tie.to] != nil else { continue }
							let held = tie.from == over || tie.to == over
							var line = Path()
							let a = spot(tie.from), b = spot(tie.to)
							let bend = max(abs(b.y - a.y) * 0.5, down * 0.5)
							line.move(to: a)
							line.addCurve(to: b, control1: CGPoint(x: a.x, y: a.y + bend), control2: CGPoint(x: b.x, y: b.y - bend))
							context.stroke(line, with: .color(Color(nsColor: Drawing.tint(tie.rel == "imports" ? "dependency" : known[tie.to]?.look ?? "symbol")).opacity(held ? 1 : over.isEmpty ? 0.45 : 0.12)), style: StrokeStyle(lineWidth: held ? 1.6 : 0.8, dash: [3, 3]))
						}
					}
					.frame(width: wide, height: high).allowsHitTesting(false)
					ForEach(nodes, id: \.id) { node in
						box(node, across * 0.88, down * 0.64, degree[node.id] ?? 0).position(spot(node.id))
					}
				}
				.frame(width: wide, height: high)
				.scaleEffect(level, anchor: .topLeading)
				.frame(width: wide * level, height: high * level, alignment: .topLeading)
				.padding(.bottom, area.size.height * 0.2).padding(.trailing, area.size.width * 0.04)
				.background(Thin())
			}
			.scrollIndicators(.visible)
			.overlay(alignment: .topTrailing) {
				if wide * level > area.size.width * 1.2 {
					Canvas { context, size in
						for node in nodes {
							let at = spot(node.id)
							context.fill(Path(CGRect(x: at.x / wide * size.width - 1.5, y: at.y / high * size.height - 1, width: 3, height: 2)), with: .color(Color(nsColor: Drawing.tint(node.look))))
						}
					}
					.frame(width: 180, height: 180 * min(1, max(0.2, high / wide)))
					.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.slab.opacity(0.9)))
					.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
					.padding(10).allowsHitTesting(false)
				}
			}
			.gesture(MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { done in
				zoom = min(20, max(0.3, zoom * done.magnification))
				pinch = 1
			})
		}
	}

	func pose(_ by: CGFloat, _ spot: CGPoint?) -> (scale: CGFloat, aim: CGPoint) {
		let fit = camera.fit
		func held(_ scale: CGFloat) -> CGFloat {
			min(Nest.closest, max(fit * 0.5, scale))
		}
		let from = held(fit * zoom), next = held(from * by)
		let middle = aim ?? CGPoint(x: nest.size.width / 2, y: nest.size.height / 2)
		guard let spot else { return (next, middle) }
		let x = spot.x - camera.size.width / 2, y = spot.y - camera.size.height / 2
		return (next, CGPoint(x: middle.x + x / from - x / next, y: middle.y + y / from - y / next))
	}

	func magnify(_ by: CGFloat, _ spot: CGPoint? = nil) {
		guard mapped else {
			zoom = min(20, max(0.3, zoom * by))
			return
		}
		let next = pose(by, spot)
		aim = next.aim
		zoom = next.scale / camera.fit
	}

	func slide(_ x: CGFloat, _ y: CGFloat, _ from: CGPoint) {
		let scale = pose(1, nil).scale
		aim = CGPoint(x: min(nest.size.width, max(0, from.x - x / scale)), y: min(nest.size.height, max(0, from.y - y / scale)))
	}

	var plane: some View {
		GeometryReader { area in
			let fit = min(area.size.width / nest.size.width, area.size.height / nest.size.height) * 0.96
			let _ = (camera.fit, camera.size) = (max(fit, 0.001), area.size)
			let now = pose(pinch, pinch == 1 ? nil : pointer)
			let shift = CGPoint(x: area.size.width / 2 - now.aim.x * now.scale, y: area.size.height / 2 - now.aim.y * now.scale)
			let world = { (at: CGPoint) in CGPoint(x: (at.x - shift.x) / now.scale, y: (at.y - shift.y) / now.scale) }
			Atlas(nest: nest, scale: now.scale, shift: shift, over: over, root: base).equatable()
				.contentShape(Rectangle())
				.cursor(.pointingHand)
				.onContinuousHover { phase in
					let found = if case .active(let at) = phase { nest.hit(world(at), now.scale)?.id ?? "" } else { "" }
					if found != over {
						over = found
					}
				}
				.gesture(DragGesture(minimumDistance: 4).onChanged { drag in
					let from = grip ?? now.aim
					grip = from
					slide(drag.translation.width, drag.translation.height, from)
				}.onEnded { _ in grip = nil })
				.onTapGesture(count: 2, coordinateSpace: .local) { at in
					if let found = nest.hit(world(at), now.scale) { pick(found.id) }
				}
				.onTapGesture(coordinateSpace: .local) { at in
					if let found = nest.hit(world(at), now.scale), found.path != "." { layerPick(found) }
				}
				.overlay(alignment: .topTrailing) {
					if nest.size.width * now.scale > area.size.width * 1.2 || nest.size.height * now.scale > area.size.height * 1.2 {
						let unit = 180 / max(nest.size.width, nest.size.height)
						Overview(nest: nest).equatable()
							.frame(width: nest.size.width * unit, height: nest.size.height * unit)
							.overlay(alignment: .topLeading) {
								let seen = CGRect(x: -shift.x / now.scale, y: -shift.y / now.scale, width: area.size.width / now.scale, height: area.size.height / now.scale).intersection(CGRect(origin: .zero, size: nest.size))
								if !seen.isNull {
									Rectangle().strokeBorder(Ink.accent, lineWidth: 1).frame(width: max(3, seen.width * unit), height: max(3, seen.height * unit)).offset(x: seen.minX * unit, y: seen.minY * unit)
								}
							}
							.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.slab.opacity(0.9)))
							.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
							.padding(10).allowsHitTesting(false)
					}
				}
				.gesture(MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { done in
					magnify(done.magnification, pointer)
					pinch = 1
				})
		}
		.clipped()
	}

	func drift(_ far: CGFloat, _ aim: SCNVector3) {
		camera.far = far
		camera.aim = aim
		guard heavy, Nest.key(far, aim) != camera.key else { return }
		let key = Nest.key(far, aim)
		camera.key = key
		let held = nest
		DispatchQueue.global(qos: .userInitiated).async {
			let found = held.spread(far, aim)
			DispatchQueue.main.async {
				guard held === nest, key == camera.key else { return }
				laid = found
			}
		}
	}

	func load() {
		let scope = shown
		let dir = folder
		let off = muted
		let zoomed = zoomed
		let builds = !lens.isEmpty
		let code = scope == "repo" || scope.hasPrefix("box ")
		let unbuilt = model.unbuilt
		loading = true
		DispatchQueue.global().async {
			let ran = call(Drawing.cli, Drawing.args(scope) + ["--json"] + (code ? ["--all"] : ["--limit", "160"]), dir: dir.isEmpty ? nil : dir)
			let found = (try? JSONSerialization.jsonObject(with: ran.out)) as? [String: Any]
			let said = String(decoding: ran.err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
			let listed = (found?["nodes"] as? [[String: Any]] ?? []).map { one in
				Node(id: one["id"] as? String ?? "", kind: one["kind"] as? String ?? "", label: one["label"] as? String ?? "", parent: one["parent"] as? String ?? "", layer: one["layer"] as? Int ?? 0, form: one["form"] as? String ?? "", note: one["note"] as? String ?? "", path: one["path"] as? String ?? "", line: one["line"] as? Int, state: one["state"] as? String ?? "")
			}
			let bare = builds && !dir.isEmpty && (found == nil ? said.contains("no index") || code && said.contains("in the index") : code && !listed.contains { $0.kind != "project" })
			let failed = bare ? unbuilt[projectRoot(dir)] ?? "" : ""
			let got = failed.isEmpty ? listed : []
			let tied = (found?["edges"] as? [[String: Any]] ?? []).map { one in
				Tie(from: one["from"] as? String ?? "", to: one["to"] as? String ?? "", rel: one["rel"] as? String ?? "", weight: one["weight"] as? Int ?? 1)
			}
			let visible = got.filter { !off.contains($0.look) }
			let large = code && got.count > Drawing.dense
			let crowded = code && got.count > Nest.most
			let close = 36 / zoomed
			let (held, tier, spread) = Drawing.arrange(visible, got, tied, large, crowded, close, SCNVector3(0, 0, 0))
			let degree = Drawing.degree(tied)
			let tally = Dictionary(grouping: got, by: \.look).mapValues(\.count)
			let far = spread.0.map { hypot($0.at.x, $0.at.z) }.max() ?? 0
			DispatchQueue.main.async {
				guard scope == shown, dir == folder else { return }
				if bare {
					model.reindex(dir, once: true)
				}
				loaded = got
				nodes = visible
				zoom = zoomed
				ties = tied
				laid = spread
				tiered = tier
				degrees = degree
				nest = held
				counted = tally
				mapped = large
				heavy = crowded
				aim = nil
				title = found?["title"] as? String ?? ""
				base = found?["root"] as? String ?? ""
				problem = !failed.isEmpty ? failed : dir.isEmpty ? "no repo is open" : found == nil ? (said.isEmpty ? "slyed graph " + scope + " answered nothing in " + (dir as NSString).lastPathComponent : said) : got.isEmpty ? "nothing to draw for " + scope : ""
				kept = ""
				camera.zoomed = zoomed
				camera.key = crowded ? Nest.key(close, SCNVector3(0, 0, 0)) : ""
				home = (scope + "\t\(Date().timeIntervalSince1970)", SCNVector3(0, 0, 0), crowded ? min(90, max(1.5, close)) : min(90, max(1.5, min(90, max(8, far * 2.4 + 4)) / zoomed)))
				loading = false
			}
		}
	}

	func listPlans() {
		let dir = folder
		DispatchQueue.global().async {
			let ran = call(Drawing.cli, ["graph", "plan", "list", "--json"], dir: dir.isEmpty ? nil : dir)
			let found = String(decoding: ran.out, as: UTF8.self).split(separator: "\n").compactMap { line in
				(try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
			}.compactMap { one in
				(one["id"] as? Int).map { ($0, one["title"] as? String ?? "") }
			}
			DispatchQueue.main.async {
				guard dir == folder else { return }
				plans = found
			}
		}
	}

	func source(_ flag: String, _ name: String) {
		let scope = shown
		let dir = folder
		DispatchQueue.global().async {
			let ran = call(Drawing.cli, Drawing.args(scope) + [flag, "--limit", "400"], dir: dir.isEmpty ? nil : dir)
			let text = String(decoding: ran.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
			DispatchQueue.main.async {
				guard ran.code == 0, !text.isEmpty else {
					model.status = "slyed graph " + scope + " gave no " + name + " source"
					return
				}
				copy(text)
				model.status = name + " source of " + scope + " copied"
			}
		}
	}

	func mute(_ kind: String) {
		if muted.contains(kind) {
			muted.remove(kind)
		} else {
			muted.insert(kind)
		}
		let all = loaded, off = muted, tied = ties
		let large = mapped, crowded = heavy, far = camera.far > 0 ? camera.far : 36, spot = camera.aim
		camera.key = crowded ? Nest.key(far, spot) : ""
		DispatchQueue.global().async {
			let visible = all.filter { !off.contains($0.look) }
			let (held, tier, spread) = Drawing.arrange(visible, all, tied, large, crowded, far, spot)
			DispatchQueue.main.async {
				guard off == muted, all.map(\.id) == loaded.map(\.id) else { return }
				nodes = visible
				laid = spread
				tiered = tier
				nest = held
			}
		}
	}

	func pick(_ id: String) {
		guard let node = nodes.first(where: { $0.id == id }) else { return }
		let inside = folder
		if node.kind == "task" {
			model.kitOpen = false
			model.boardOpen = false
			model.memoryOpen = false
			DispatchQueue.global().async {
				let text = taskText(inside, String(node.id.dropFirst(5)))
				DispatchQueue.main.async { model.converse(nil, node.label, "", text) }
			}
			return
		}
		if node.kind == "project", !node.path.isEmpty, !(inside + "/").hasPrefix(node.path + "/") {
			model.adopt(node.path)
			return
		}
		let places = node.path.hasPrefix("/") ? [node.path] : [inside + "/" + node.path]
		let empty = node.path.isEmpty
		DispatchQueue.global(qos: .userInitiated).async {
			let file = empty ? nil : places.first { place in
				var folder: ObjCBool = false
				return FileManager.default.fileExists(atPath: place, isDirectory: &folder) && !folder.boolValue
			}
			DispatchQueue.main.async {
				if let file {
					model.kitOpen = false
					model.boardOpen = false
					model.memoryOpen = false
					model.inspected = ""
					model.graphed = ""
					model.jump(file, node.line)
				} else if let aim = Drawing.aim(node) {
					chosen = aim
				}
			}
		}
	}

	func choice(_ name: String, _ value: String, _ tip: String) -> some View {
		Hover { over in
			Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(shown == value ? Ink.fg : over ? Color.white : Ink.dim)
				.padding(.horizontal, 7).padding(.vertical, 3)
				.background(RoundedRectangle(cornerRadius: Ink.row).fill(shown == value ? Ink.chosen : Color.clear))
				.contentShape(Rectangle())
				.cursor(.pointingHand).onTapGesture { chosen = value }
		}
		.tip(tip)
	}

	func find() {
		let text = term.trimmingCharacters(in: .whitespacesAndNewlines)
		if !text.isEmpty {
			chosen = "find " + text
		}
	}

	var strip: some View {
		HStack(spacing: 8) {
			if !nodes.isEmpty {
				Text(title + " · \(nodes.count) nodes · \(ties.count) edges")
					.font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.middle)
			}
			if lens.isEmpty {
				Toggles {
					choice("Work", "work", "The worktrees, tasks and sessions of this repo: which tools each model called, what it ran and which files it read and edited, with when")
					choice("Code", "repo", "The folders, files and functions of this repo and what each calls, uses and imports")
					choice("Dependencies", "external", "What this repo imports from outside it")
					choice("Projects", "all", "Every indexed project and which depends on which")
					if !model.file.isEmpty {
						choice("File", "box " + model.file, "The open file with its symbols, callers, dependencies, tasks and records")
					}
				}
			}
			Menu {
				if plans.isEmpty {
					Button("No plans in this repo") {}.disabled(true)
				}
				ForEach(plans, id: \.0) { plan in
					Button("#\(plan.0) " + plan.1) { chosen = "plan \(plan.0)" }
				}
			} label: {
				Image(systemName: "square.stack.3d.up").font(.system(size: 12)).foregroundStyle(shown.hasPrefix("plan ") ? Ink.accent : Ink.dim)
				if shown.hasPrefix("plan ") {
					Text(shown).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.accent)
				}
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().cursor(.pointingHand).tip("The plans drawn in this repo")
			TextField("Find words or /regexp/", text: $term)
				.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).padding(.horizontal, 8).padding(.vertical, 3)
				.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.well)).frame(maxWidth: 220)
				.onSubmit { find() }
			if lens.isEmpty {
				Toggles {
					Icon(name: "circle.hexagongrid", on: !model.layers, tip: "Web: the graph in 3D, clustered by the folder that holds each node") { model.layers = false }
					Icon(name: "list.bullet.indent", on: model.layers, tip: "Layers: the graph top down, one band per layer, parents joined to what they contain") { model.layers = true }
				}
			}
			if stacked {
				Icon(name: "arrow.up.left.and.arrow.down.right", on: whole && !mapped, tip: "Fit the whole graph in the pane") {
					whole.toggle()
					zoom = 1
					aim = nil
				}
				Icon(name: "minus.magnifyingglass", tip: "Zoom out, or pinch") { magnify(0.8) }
				Icon(name: "plus.magnifyingglass", tip: "Zoom in, or pinch") { magnify(1.25) }
			}
			Menu {
				Button("Copy as D2") { source("--d2", "D2") }
				Button("Copy as Mermaid") { source("--mermaid", "Mermaid") }
			} label: {
				Image(systemName: "square.and.arrow.up").font(.system(size: 12)).foregroundStyle(Ink.dim)
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).focusable(false).focusEffectDisabled().fixedSize().cursor(.pointingHand).tip("Export this graph")
		}
	}

	var stamp: Int {
		var hasher = Hasher()
		hasher.combine(term)
		hasher.combine(zoom)
		hasher.combine(whole)
		hasher.combine(shown)
		hasher.combine(plans.map(\.0))
		hasher.combine(nodes.count)
		hasher.combine(ties.count)
		hasher.combine(stacked)
		hasher.combine(title)
		hasher.combine(model.file)
		return hasher.finalize()
	}

	func header(_ node: Node) -> some View {
		let tied = nest.near[node.id] ?? []
		let rels = Dictionary(grouping: tied, by: \.rel).map { $0.key + " " + String($0.value.reduce(0) { $0 + $1.weight }) }.sorted().joined(separator: " · ")
		let color = Color(nsColor: Drawing.tint(node.look))
		return VStack(alignment: .leading, spacing: 2) {
			HStack(spacing: 7) {
				Circle().fill(color).frame(width: 8, height: 8).shadow(color: color, radius: 4)
				Text(node.look.uppercased()).font(.system(size: 9.5, weight: .medium)).tracking(0.6).foregroundStyle(Ink.dim)
				Text(node.label).font(.system(size: 12, weight: .semibold)).lineLimit(2)
				if !node.state.isEmpty {
					Text(node.state).font(.system(size: 9.5, weight: .medium)).foregroundStyle(Ink.dim).padding(.horizontal, 5).background(Capsule().fill(Ink.hover))
				}
				if let aim = Drawing.aim(node) {
					Icon(name: "scope", on: shown == aim, size: 10, tip: "Draw " + aim) { chosen = aim }
				}
			}
			if !node.note.isEmpty {
				Text(node.note).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(3).padding(.leading, 15)
			}
			if !node.path.isEmpty {
				Text(node.path + (node.line.map { ":\($0)" } ?? "")).font(.system(size: 11)).foregroundStyle(Ink.accent).lineLimit(1).truncationMode(.head).padding(.leading, 15)
			}
			Text(tied.isEmpty ? "no links" : "\(tied.count) links · " + rels).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(2).padding(.leading, 15)
		}
		.padding(8)
		.frame(maxWidth: 460, alignment: .leading)
		.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.pane))
	}

	var body: some View {
		let known = Drawing.shades.map(\.0)
		let present = known.filter { counted[$0] != nil } + counted.keys.filter { !known.contains($0) }.sorted()
		let node = node(stacked || !over.isEmpty ? over : kept)
		VStack(spacing: 0) {
			if stacked {
				trail
			}
			ZStack(alignment: .topLeading) {
				if stacked && mapped {
					plane.background(Ink.slab.opacity(0.55))
				} else if stacked {
					layered.background(Ink.slab.opacity(0.55))
				} else {
					Graph(spots: laid.0, links: laid.1, flashes: [:], hover: { id in
						over = id
						if !id.isEmpty { kept = id }
					}, pick: pick, read: { spot in { spot.detail } }, home: home, moved: drift)
				}
				if nodes.isEmpty {
					Text(loading ? "reading the index" : problem).font(.system(size: 12)).foregroundStyle(Ink.dim).frame(maxWidth: .infinity, maxHeight: .infinity)
						.allowsHitTesting(false)
				}
				if let node {
					header(node).fixedSize(horizontal: false, vertical: true).offset(x: stacked ? pointer.x + 16 : page ? -10 : 10, y: stacked ? pointer.y + 18 : 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: page && !stacked ? .topTrailing : .topLeading).allowsHitTesting(!stacked)
				}
				VStack(alignment: .leading, spacing: 0) {
					if !page {
						Spacer(minLength: 0)
					}
					(page ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
						ForEach(present, id: \.self) { kind in
							HStack(spacing: 5) {
								Circle().fill(Color(nsColor: Drawing.tint(kind))).frame(width: 6, height: 6).shadow(color: Color(nsColor: Drawing.tint(kind)), radius: 3)
								Text("\(counted[kind] ?? 0) " + (Drawing.shades.first { $0.0 == kind }?.1 ?? kind)).monospacedDigit().lineLimit(1).fixedSize()
							}
							.opacity(muted.contains(kind) ? 0.4 : 1).contentShape(Rectangle())
							.cursor(page ? .pointingHand : .arrow).onTapGesture { if page { mute(kind) } }
						}
						if !page {
							Spacer(minLength: 8)
							Text(stacked ? "scroll pans · pinch zooms · click zooms in · double click opens" : "drag orbits · pinch zooms · click opens").lineLimit(1).foregroundStyle(Ink.dim)
						}
					}
					.font(.system(size: 11)).foregroundStyle(Ink.fg)
					.padding(.horizontal, 8).padding(.vertical, 4).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.slab)).overlay(RoundedRectangle(cornerRadius: Ink.chip).strokeBorder(Ink.line, lineWidth: 1))
				}
				.padding(10)
				.allowsHitTesting(page)
			}
			.onContinuousHover { phase in
				if case .active(let at) = phase {
					pointer = at
					inside = true
				} else {
					inside = false
				}
			}
		}
		.clipShape(RoundedRectangle(cornerRadius: Ink.card))
		.overlay(RoundedRectangle(cornerRadius: Ink.card).strokeBorder(Ink.line, lineWidth: 1))
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.onAppear {
			shape = lens
			load()
			listPlans()
			wheel = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
				guard inside, lens.isEmpty ? model.layers : shape == "layers" else { return event }
				guard !event.modifierFlags.intersection([.command, .control]).isEmpty else {
					guard mapped else { return event }
					let step: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
					slide(event.scrollingDeltaX * step, event.scrollingDeltaY * step, pose(1, nil).aim)
					return nil
				}
				magnify(max(0.5, 1 + event.scrollingDeltaY * 0.01), pointer)
				return nil
			}
		}
		.onDisappear {
			wheel.map(NSEvent.removeMonitor)
			wheel = nil
		}
		.onChange(of: scope) { chosen = "" }
		.onChange(of: lens) { shape = lens }
		.onChange(of: shown) { load() }
		.onChange(of: within) {
			load()
			listPlans()
		}
		.onChange(of: zoomed) {
			let ratio = zoomed / camera.zoomed
			camera.zoomed = zoomed
			zoom = zoomed
			home = ("zoom\(zoomed)", camera.aim, min(90, max(1.5, camera.far / ratio)))
		}
		.onChange(of: model.repo) {
			load()
			listPlans()
		}
		.onChange(of: model.atlas) {
			load()
			listPlans()
		}
		.onChange(of: model.indexed) {
			load()
			listPlans()
		}
		.preference(key: Strip.self, value: page ? nil : Strip.Held(key: stamp, view: AnyView(strip)))
	}
}
