import Foundation
import Kit
import Store

extension Design {
	public static let fan = 4

	public struct Hop: Equatable {
		public let from: Int
		public let to: Int
		public let label: String

		public init(from: Int, to: Int, label: String) {
			self.from = from
			self.to = to
			self.label = label
		}
	}

	public struct Group {
		public let number: Int
		public let name: String
		public let screens: [Int]
		public var host: Int { screens.first ?? 0 }

		public init(number: Int, name: String, screens: [Int]) {
			self.number = number
			self.name = name
			self.screens = screens
		}
	}

	public struct Flow {
		public let number: Int
		public let name: String
		public let steps: [Int]
		public let states: [[Int]]
		public let mark: Int

		public init(number: Int, name: String, steps: [Int], states: [[Int]], mark: Int) {
			self.number = number
			self.name = name
			self.steps = steps
			self.states = states
			self.mark = mark
		}

		public var screens: [Int] {
			var seen: Set<Int> = []
			return (steps + states.flatMap { $0 }).filter { seen.insert($0).inserted }
		}

		public func step(_ id: Int) -> Int? {
			(steps.firstIndex(of: id) ?? states.firstIndex { $0.contains(id) }).map { $0 + 1 }
		}
	}

	public struct Found {
		public var flows: [Int] = []
		public var groups: [Int] = []
		public var screens: [Int] = []
		public var actions: [Hop] = []

		public init() {}
	}

	public struct Chart {
		public let names: [Int: String]
		public let hops: [Hop]
		public let groups: [Group]
		public let flows: [Flow]
		public let stored: Bool

		public init(names: [Int: String], hops: [Hop], groups: [Group], flows: [Flow], stored: Bool = false) {
			self.names = names
			self.hops = hops
			self.groups = groups
			self.flows = flows
			self.stored = stored
		}

		public var rest: [Int] {
			let held = Set(flows.flatMap(\.screens))
			return names.keys.filter { !held.contains($0) }.sorted()
		}
	}

	public static func free(_ frame: CGRect, _ taken: [CGRect]) -> CGPoint {
		let held = taken.map { $0.insetBy(dx: 0.001, dy: 0.001) }
		let columns = [frame.minX] + taken.flatMap { [$0.minX - frame.width, $0.maxX] }
		let rows = [frame.minY] + taken.flatMap { [$0.minY - frame.height, $0.maxY] }
		func far(_ at: CGPoint) -> CGFloat { hypot(at.x - frame.minX, at.y - frame.minY) }
		let spots = columns.flatMap { x in rows.map { CGPoint(x: x, y: $0) } }.sorted { far($0) < far($1) }
		return spots.first { at in !held.contains { $0.intersects(CGRect(origin: at, size: frame.size)) } } ?? frame.origin
	}

	public static func plain(_ name: String) -> String {
		(["png", "jpg", "jpeg", "webp", "html"].contains((name as NSString).pathExtension.lowercased()) ? (name as NSString).deletingPathExtension : name).lowercased()
	}

	public static func base(_ name: String) -> String {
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

	public static func states(_ names: [Int: String], _ hops: [Hop]) -> [Bool] {
		func holds(_ hop: Hop, _ target: (String) -> String) -> Bool {
			guard let from = names[hop.from], let to = names[hop.to] else { return false }
			return state(from, target(to), hop.label)
		}
		let strict = hops.map { holds($0, { $0 }) }
		let words = Set(zip(hops, strict).filter { $0.1 }.map { $0.0.label.lowercased() })
		return zip(hops, strict).map { hop, found in found || words.contains(hop.label.lowercased()) && holds(hop, base) }
	}

	static func moves(_ names: [Int: String], _ hops: [Hop]) -> [Hop] {
		zip(hops, states(names, hops)).filter { !$0.1 && names[$0.0.from] != nil && names[$0.0.to] != nil }.map(\.0)
	}

	public static func members(_ ids: [Int], _ names: [Int: String], _ hops: [Hop]) -> [Int: [Int]] {
		let hops = hops.filter { names[$0.from] != nil && names[$0.to] != nil }
		var up: [Int: Int] = [:]
		func root(_ id: Int) -> Int {
			var at = id
			while let next = up[at] { at = next }
			return at
		}
		var moves: [Hop] = []
		for (hop, state) in zip(hops, states(names, hops)) {
			if !state {
				moves.append(hop)
			} else if up[hop.to] == nil, root(hop.from) != hop.to {
				up[hop.to] = hop.from
			}
		}
		var members: [Int: [Int]] = [:]
		for id in ids { members[root(id), default: []].append(id) }
		let busy = Set(moves.map { (from: root($0.from), to: root($0.to)) }.filter { $0.from != $0.to }.flatMap { [$0.from, $0.to] })
		func weight(_ id: Int) -> (Int, Int, Int) {
			(busy.contains(id) ? 1 : 0, members[id]?.count ?? 0, plain(names[id] ?? "").hasSuffix("-default") ? 1 : 0)
		}
		let stems = members.keys.map { (id: $0, stem: base(names[$0] ?? ""), weight: weight($0)) }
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
		return Dictionary(uniqueKeysWithValues: members.map { host, held in
			(host, [host] + held.filter { $0 != host }.sorted { (plain(names[$0] ?? ""), $0) < (plain(names[$1] ?? ""), $1) })
		})
	}

	static func roots(_ groups: [Int: [Int]]) -> [Int: Int] {
		Dictionary(groups.flatMap { host, held in held.map { ($0, host) } }, uniquingKeysWith: { first, _ in first })
	}

	public static func columns(_ members: [Int: [Int]], _ names: [Int: String], _ hops: [Hop]) -> [[Int]] {
		let root = roots(members)
		func title(_ id: Int) -> String { plain(names[id] ?? "") }
		var below: [Int: [Int]] = [:]
		var above: [Int: [Int]] = [:]
		for hop in moves(names, hops) {
			guard let from = root[hop.from], let to = root[hop.to], from != to, !(below[from]?.contains(to) ?? false) else { continue }
			below[from, default: []].append(to)
			above[to, default: []].append(from)
		}
		func reach(_ id: Int) -> Int {
			var seen: Set<Int> = [id]
			var queue = [id]
			while let next = queue.popLast() {
				for child in below[next] ?? [] where seen.insert(child).inserted { queue.append(child) }
			}
			return seen.count
		}
		let joined = members.keys.filter { below[$0] != nil || above[$0] != nil }.sorted { (title($0), $0) < (title($1), $1) }
		let seeds = joined.filter { above[$0] == nil }.map { ($0, reach($0)) }.sorted { $0.1 > $1.1 }.map(\.0) + joined
		var depth: [Int: Int] = [:]
		var rank: [Int: Int] = [:]
		for (order, seed) in seeds.enumerated() where depth[seed] == nil {
			depth[seed] = 0
			rank[seed] = order
			var queue = [seed]
			var at = 0
			while at < queue.count {
				for child in below[queue[at]] ?? [] where depth[child] == nil {
					depth[child] = depth[queue[at], default: 0] + 1
					rank[child] = order
					queue.append(child)
				}
				at += 1
			}
		}
		let last = (depth.values.max() ?? -1) + 1
		for id in members.keys where depth[id] == nil { depth[id] = last }
		var columns: [[Int]] = []
		var order: [Int: Int] = [:]
		for level in Set(depth.values).sorted() {
			func mean(_ id: Int) -> Double {
				let parents = (above[id] ?? []).compactMap { order[$0] }
				return parents.isEmpty ? Double.greatestFiniteMagnitude : Double(parents.reduce(0, +)) / Double(parents.count)
			}
			let column = members.keys.filter { depth[$0] == level }.map { (id: $0, rank: rank[$0] ?? seeds.count, mean: mean($0), title: title($0)) }.sorted { ($0.rank, $0.mean, $0.title, $0.id) < ($1.rank, $1.mean, $1.title, $1.id) }.map(\.id)
			for (at, id) in column.enumerated() { order[id] = at }
			columns.append(column)
		}
		return columns
	}

	public static func groups(_ ids: [Int], _ names: [Int: String], _ hops: [Hop], _ headings: [Int: String] = [:]) -> [Group] {
		let members = members(ids, names, hops)
		return columns(members, names, hops).flatMap { $0 }.enumerated().map { at, host in
			let screens = members[host] ?? [host]
			return Group(number: at + 1, name: screens.lazy.compactMap { headings[$0] }.first { !$0.isEmpty } ?? base(names[host] ?? ""), screens: screens)
		}
	}

	static func navigation(_ groups: [Group], _ names: [Int: String], _ hops: [Hop]) -> (root: [Int: Int], number: [Int: Int], out: [Int: [Hop]], hubs: Set<Int>, origins: Set<Int>, entries: Set<Int>) {
		let root = roots(Dictionary(groups.map { ($0.host, $0.screens) }, uniquingKeysWith: { first, _ in first }))
		let number = Dictionary(groups.map { ($0.host, $0.number) }, uniquingKeysWith: { first, _ in first })
		var out: [Int: [Hop]] = [:]
		var entered: Set<Int> = []
		for hop in moves(names, hops) {
			guard let from = root[hop.from], let to = root[hop.to], from != to, !(out[from]?.contains { $0.to == to } ?? false) else { continue }
			out[from, default: []].append(Hop(from: from, to: to, label: hop.label))
			entered.insert(to)
		}
		out = out.mapValues { $0.sorted { number[$0.to, default: 0] < number[$1.to, default: 0] } }
		let hubs = Set(out.filter { $0.value.count >= fan }.keys)
		let entries = Set(out.keys).subtracting(entered)
		return (root, number, out, hubs, hubs.union(entries), entries)
	}

	static func walked(_ from: Int, _ out: [Int: [Hop]]) -> [Int: Int] {
		var far = [from: 0]
		var queue = [from]
		var at = 0
		while at < queue.count {
			for hop in out[queue[at]] ?? [] where far[hop.to] == nil {
				far[hop.to] = far[queue[at], default: 0] + 1
				queue.append(hop.to)
			}
			at += 1
		}
		return far
	}

	public static func flow(_ number: Int, _ name: String, _ steps: [Int], _ groups: [Group], _ mark: Int) -> Flow {
		Flow(number: number, name: name, steps: steps, states: steps.map { step in groups.first { $0.host == step }.map { Array($0.screens.dropFirst()) } ?? [] }, mark: mark)
	}

	public static func derived(_ groups: [Group], _ names: [Int: String], _ hops: [Hop]) -> [Flow] {
		let made = navigation(groups, names, hops)
		func number(_ id: Int) -> Int { made.number[id] ?? 0 }
		let reach = Dictionary(uniqueKeysWithValues: made.entries.map { ($0, walked($0, made.out).count) })
		let main = made.entries.min { (-(reach[$0] ?? 0), number($0)) < (-(reach[$1] ?? 0), number($1)) } ?? made.origins.min { number($0) < number($1) }
		let far = main.map { walked($0, made.out) } ?? [:]
		var flows: [Flow] = []
		for origin in made.origins.sorted(by: { (far[$0] ?? Int.max, number($0)) < (far[$1] ?? Int.max, number($1)) }) {
			for first in made.out[origin] ?? [] {
				var steps = [origin, first.to]
				var seen: Set<Int> = [origin, first.to]
				var queue = made.hubs.contains(first.to) ? [] : [first.to]
				var at = 0
				while at < queue.count {
					for hop in made.out[queue[at]] ?? [] where seen.insert(hop.to).inserted {
						steps.append(hop.to)
						if !made.hubs.contains(hop.to) { queue.append(hop.to) }
					}
					at += 1
				}
				flows.append(flow(flows.count + 1, first.label.isEmpty ? base(names[first.to] ?? "") : first.label, steps, groups, first.to))
			}
		}
		return flows
	}

	public static func along(_ flow: Flow, _ chart: Chart) -> [Hop] {
		let root = roots(Dictionary(chart.groups.map { ($0.host, $0.screens) }, uniquingKeysWith: { first, _ in first }))
		let inside = Set(flow.steps.compactMap { root[$0] })
		let start = flow.steps.first.flatMap { root[$0] }
		let mark = root[flow.mark]
		return moves(chart.names, chart.hops).filter { hop in
			guard let from = root[hop.from], let to = root[hop.to], from != to, inside.contains(from), inside.contains(to) else { return false }
			return from != start || mark == start || to == mark
		}
	}

	public static func matcher(_ query: String) -> ((String) -> Bool)? {
		let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else { return nil }
		func pattern(_ word: String) -> Bool { word.count > 2 && word.hasPrefix("/") && word.hasSuffix("/") }
		let tests: [(String) -> Bool] = (pattern(text) ? [text] : text.split(separator: " ").map(String.init)).map { word in
			if pattern(word), let found = try? NSRegularExpression(pattern: String(word.dropFirst().dropLast()), options: .caseInsensitive) {
				return { found.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
			}
			let wanted = word.lowercased()
			return { $0.lowercased().contains(wanted) }
		}
		return { hay in tests.allSatisfy { $0(hay) } }
	}

	public static func find(_ query: String, _ chart: Chart) -> Found {
		var found = Found()
		guard let matches = matcher(query) else { return found }
		found.flows = chart.flows.filter { matches($0.name) }.map(\.number)
		found.groups = chart.groups.filter { matches($0.name) }.map(\.number)
		found.screens = chart.names.keys.filter { matches(plain(chart.names[$0] ?? "")) }.sorted { (plain(chart.names[$0] ?? ""), $0) < (plain(chart.names[$1] ?? ""), $1) }
		found.actions = moves(chart.names, chart.hops).filter { !$0.label.isEmpty && matches($0.label) }
		return found
	}

	static func wireframe(_ store: Store, _ name: String?, project: Int) -> (id: Int, name: String)? {
		let row = name.flatMap { $0.isEmpty ? nil : $0 }.map { store.rows("SELECT id, name FROM design_boards WHERE project_id = ? AND name = ?", [project, $0]).first } ?? store.rows("SELECT b.id, b.name FROM design_boards b WHERE b.project_id = ? AND b.kind = 'screens' ORDER BY (SELECT count(*) FROM design_images WHERE board_id = b.id) DESC, b.id", [project]).first
		return row.map { ($0.int(0), $0.text(1)) }
	}

	static func chart(_ store: Store, _ board: Int) -> Chart {
		let images = store.rows("SELECT id, name, heading FROM design_images WHERE board_id = ? ORDER BY id", [board]).filter { !Consent.ruled(Tasks.main, "image", String($0.int(0)), "design") }
		let names = Dictionary(images.map { ($0.int(0), $0.text(1)) }, uniquingKeysWith: { first, _ in first })
		let headings = Dictionary(images.map { ($0.int(0), $0.text(2)) }, uniquingKeysWith: { first, _ in first })
		let hops = store.rows("SELECT l.from_id, l.to_id, l.label FROM design_links l JOIN design_images i ON i.id = l.from_id WHERE i.board_id = ? ORDER BY l.id", [board]).map { Hop(from: $0.int(0), to: $0.int(1), label: $0.text(2)) }
		let groups = groups(images.map { $0.int(0) }, names, hops, headings)
		let held = store.rows("SELECT name, screens FROM design_flows WHERE board_id = ? ORDER BY id", [board])
		guard !held.isEmpty else { return Chart(names: names, hops: hops, groups: groups, flows: derived(groups, names, hops)) }
		let made = navigation(groups, names, hops)
		let flows = held.enumerated().map { at, row in
			let steps = ids(row.text(1)).filter { names[$0] != nil }
			let starts = steps.first.flatMap { made.root[$0] }.map(made.origins.contains) ?? false
			return flow(at + 1, row.text(0), steps, groups, starts && steps.count > 1 ? steps[1] : steps.first ?? 0)
		}
		return Chart(names: names, hops: hops, groups: groups, flows: flows, stored: true)
	}

	static func json(_ flow: Flow) -> Json {
		["number": flow.number, "name": flow.name, "steps": flow.steps, "states": flow.states, "screens": flow.screens, "mark": flow.mark]
	}

	static func json(_ group: Group) -> Json {
		["number": group.number, "name": group.name, "screens": group.screens]
	}

	static func said(_ chart: Chart, _ ids: [Int]) -> String {
		ids.map { "\($0) \(plain(chart.names[$0] ?? ""))" }.joined(separator: ", ")
	}

	static func flow(_ store: Store, _ words: [String], _ named: [String: String], _ piped: Bool, project: Int = Tasks.project) -> Int32 {
		guard let board = wireframe(store, named["board"], project: project) else { return Base.fail("design: no wireframe board, slyed design shot <url|file.html> makes one") }
		let chart = chart(store, board.id)
		let rest = Array(words.dropFirst())
		func put(_ name: String, _ steps: [Int]) {
			store.exec("INSERT INTO design_flows (board_id, name, screens, at) VALUES (?, ?, ?, ?)", [board.id, name, steps.map(String.init).joined(separator: ","), Tasks.stamp()])
		}
		func keep() {
			if !chart.stored { chart.flows.forEach { put($0.name, $0.steps) } }
		}
		func row(_ flow: Flow) -> Int {
			let rows = store.rows("SELECT id FROM design_flows WHERE board_id = ? ORDER BY id", [board.id])
			return flow.number <= rows.count ? rows[flow.number - 1].int(0) : 0
		}
		func picked(_ words: [String]) -> [Int]? {
			let found = words.flatMap { $0.split(separator: ",") }.map { Int($0).flatMap { chart.names[$0] == nil ? nil : $0 } }
			return found.isEmpty || found.contains(nil) ? nil : found.compactMap { $0 }
		}
		let wanted = rest.first.flatMap { key in Int(key).map { n in chart.flows.first { $0.number == n } } ?? chart.flows.first { $0.name.lowercased() == key.lowercased() } }
		switch words.first ?? "" {
		case "":
			if piped {
				Base.say(Base.text(["board": board.name, "stored": chart.stored, "flows": chart.flows.map(json), "rest": chart.rest] as Json))
				return 0
			}
			for flow in chart.flows { Base.say("\(flow.number)  \(flow.name)  \(flow.screens.count) screens, \(flow.steps.count) steps: " + flow.steps.map { plain(chart.names[$0] ?? "") }.joined(separator: " > ")) }
			Base.say("no flow  \(chart.rest.count) screens")
			return 0
		case "add":
			guard rest.count > 1, !rest[0].isEmpty, let steps = picked(Array(rest.dropFirst())) else { return Base.fail("design: flow add takes a name and images of \(board.name)", 2) }
			store.transaction {
				keep()
				put(rest[0], steps)
			}
			Base.say("design: flow \(chart.flows.count + 1) \(rest[0]) added, \(steps.count) steps")
			return 0
		case "set":
			guard let wanted else { return Base.fail("design: no flow \(rest.first ?? "") on \(board.name)") }
			guard let steps = picked(Array(rest.dropFirst())) else { return Base.fail("design: flow set takes a flow and images of \(board.name)", 2) }
			store.transaction {
				keep()
				store.exec("UPDATE design_flows SET screens = ?, at = ? WHERE id = ?", [steps.map(String.init).joined(separator: ","), Tasks.stamp(), row(wanted)])
			}
			Base.say("design: flow \(wanted.number) \(wanted.name), \(steps.count) steps")
			return 0
		case "rename":
			let name = rest.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
			guard let wanted else { return Base.fail("design: no flow \(rest.first ?? "") on \(board.name)") }
			guard !name.isEmpty else { return Base.fail("design: flow rename takes a flow and its new name", 2) }
			store.transaction {
				keep()
				store.exec("UPDATE design_flows SET name = ?, at = ? WHERE id = ?", [name, Tasks.stamp(), row(wanted)])
			}
			Base.say("design: flow \(wanted.number) is named \(name)")
			return 0
		case "drop":
			guard let wanted else { return Base.fail("design: no flow \(rest.first ?? "") on \(board.name)") }
			store.transaction {
				keep()
				store.exec("DELETE FROM design_flows WHERE id = ?", [row(wanted)])
			}
			Base.say("design: flow \(wanted.number) \(wanted.name) dropped")
			return 0
		case "reset":
			store.exec("DELETE FROM design_flows WHERE board_id = ?", [board.id])
			Base.say("design: the flows of \(board.name) follow its links again")
			return 0
		default: return Base.fail(usage, 2)
		}
	}

	static func group(_ store: Store, _ words: [String], _ named: [String: String], _ piped: Bool, project: Int = Tasks.project) -> Int32 {
		guard let board = wireframe(store, named["board"], project: project) else { return Base.fail("design: no wireframe board, slyed design shot <url|file.html> makes one") }
		let chart = chart(store, board.id)
		switch words.first ?? "" {
		case "":
			if piped {
				Base.say(Base.text(["board": board.name, "groups": chart.groups.map(json)] as Json))
				return 0
			}
			for group in chart.groups { Base.say("\(group.number)  \(group.name)  \(group.screens.count - 1) states: " + said(chart, group.screens)) }
			return 0
		case "rename":
			guard words.count > 1, let n = Int(words[1]), let group = chart.groups.first(where: { $0.number == n }) else { return Base.fail("design: no group \(words.dropFirst().first ?? "") on \(board.name)") }
			let name = words.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
			store.transaction {
				group.screens.forEach { store.exec("UPDATE design_images SET heading = ? WHERE id = ?", [$0 == group.host ? name : "", $0]) }
			}
			Base.say("design: group \(n) is named " + (name.isEmpty ? base(chart.names[group.host] ?? "") : name))
			return 0
		default: return Base.fail(usage, 2)
		}
	}

	static func seek(_ store: Store, _ words: [String], _ named: [String: String], _ piped: Bool, project: Int = Tasks.project) -> Int32 {
		let query = words.joined(separator: " ")
		guard matcher(query) != nil else { return Base.fail(usage, 2) }
		guard let board = wireframe(store, named["board"], project: project) else { return Base.fail("design: no wireframe board, slyed design shot <url|file.html> makes one") }
		let chart = chart(store, board.id)
		let found = find(query, chart)
		let flows = chart.flows.filter { found.flows.contains($0.number) }
		let groups = chart.groups.filter { found.groups.contains($0.number) }
		let screens = found.screens.map { id in ["id": id, "name": chart.names[id] ?? "", "flows": chart.flows.filter { $0.screens.contains(id) }.map(\.number)] as Json }
		let actions = found.actions.map { ["from": $0.from, "to": $0.to, "label": $0.label] as Json }
		let empty = flows.isEmpty && groups.isEmpty && screens.isEmpty && actions.isEmpty
		if piped {
			Base.say(Base.text(["board": board.name, "flows": flows.map(json), "groups": groups.map(json), "screens": screens, "actions": actions] as Json))
			return empty ? 1 : 0
		}
		Base.say("flows \(flows.count)")
		for flow in flows { Base.say("  \(flow.number)  \(flow.name)  \(flow.screens.count) screens") }
		Base.say("screens \(screens.count)")
		for id in found.screens { Base.say("  \(said(chart, [id]))  in flows " + chart.flows.filter { $0.screens.contains(id) }.map { String($0.number) }.joined(separator: " ")) }
		Base.say("actions \(actions.count)")
		for hop in found.actions { Base.say("  \(hop.label): \(said(chart, [hop.from])) to \(said(chart, [hop.to]))") }
		Base.say("groups \(groups.count)")
		for group in groups { Base.say("  \(group.number)  \(group.name)  \(group.screens.count - 1) states") }
		return empty ? 1 : 0
	}
}
