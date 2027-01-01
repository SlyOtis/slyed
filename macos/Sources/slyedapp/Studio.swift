import AppKit
import Core
import SwiftUI
import Observation

@Observable final class Studio {
	static let takes = ["palette", "type", "layout", "motion", "components"]
	static let starters = ["flag", "todo", "question", "blocker"]
	var store = ""
	var boards: [Mood] = []
	var shots: [Shot] = []
	var concepts: [Concept] = []
	var board = 0
	var part = "flow" {
		didSet { if part != oldValue { shut() } }
	}
	var at = -1
	var picked: Set<Int> = []
	var zoom = 150.0
	var opened = 0 {
		didSet { if opened != oldValue { shut() } }
	}
	var region: CGRect?
	var concept = 0
	var compare: Set<Int> = []
	var look = Look()
	var busy = ""
	var joins: [Join] = []
	// The links the code wires between screens: a route or destination one opens, and a component one is built from.
	var coded: [Join] = []
	var tool = "box"
	var live = false
	var tied: [Int: Tie] = [:]
	var flows: [Int: [Design.Flow]] = [:]
	var groups: [Int: [Design.Group]] = [:]
	var lit: Set<Int> = []
	var query = ""
	var folded = false
	var states = true
	var labels = true
	var hunting = false
	var writing: Writing?
	var boxing = 0
	var tagging: Tagging?
	var against = 0
	var naming = ""
	var linking = false
	var marked: Set<String> = []
	var tasking = true
	var edit: ([String]) -> Void = { _ in }
	let lens = Lens()
	var leaves: [Int: Leaf] = [:]
	var page: () -> Void = {}
	var join: (Int, Int, Bool) -> Void = { _, _, _ in }
	var relabel: (Int, Int, String) -> Void = { _, _, _ in }
	var rename: (Int, String) -> Void = { _, _ in }
	var move: (Int, CGPoint?) -> Void = { _, _ in }
	var panel: (String, String) -> Void = { _, _ in }
	var root = ""
	var dir = ""
	var load: () -> Void = {}
	var add: ([String]) -> Void = { _ in }
	var drop: ([NSItemProvider]) -> Void = { _ in }
	var paste: () -> Void = {}
	var files: () -> Void = {}
	var make: () -> Void = {}
	var take: (Int, Int, [String]) -> Void = { _, _, _ in }
	var finding: (Int, String) -> Void = { _, _ in }
	var pin: (Bool) -> Void = { _ in }
	var round: () -> Void = {}
	var keep: () -> Void = {}
	var remove: () -> Void = {}

	var shown: [Shot] {
		shots.filter { $0.board == board }
	}

	var routes: [Design.Flow] {
		flows[board] ?? []
	}

	var clusters: [Design.Group] {
		groups[board] ?? []
	}

	var chart: Design.Chart {
		let held = shots.filter { $0.board == board }
		let names = Dictionary(held.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
		return Design.Chart(names: names, hops: joins.filter { names[$0.from] != nil }.map { Design.Hop(from: $0.from, to: $0.to, label: $0.label) }, groups: clusters, flows: routes,
			tags: Dictionary(held.map { ($0.id, $0.tags) }, uniquingKeysWith: { first, _ in first }), comments: Dictionary(held.map { ($0.id, $0.pins.map(\.text)) }, uniquingKeysWith: { first, _ in first }))
	}

	var narrowed: Bool {
		!lit.isEmpty || !marked.isEmpty
	}

	var kept: Set<Int>? {
		narrowed ? Design.tagged(marked, chart).union(isolated.flatMap(\.screens)) : nil
	}

	var deck: [Shot] {
		guard part == "gallery" else { return shown }
		let named = Dictionary(shown.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		let row = Design.order(shown.map(\.id), clusters, kept).compactMap { named[$0] }
		return row.filter { $0.number > 0 }.sorted { $0.number < $1.number } + row.filter { $0.number == 0 }
	}

	func revision(_ image: Int) -> Int {
		shots.first { $0.id == image }?.revision ?? 1
	}

	var versus: Pin? {
		shots.flatMap(\.pins).first { $0.id == against && $0.after > 0 }
	}

	var offered: [String] {
		let used = Design.tags(chart).map(\.name)
		return used + Studio.starters.filter { !used.contains($0) }
	}

	func tags(_ on: Tagging) -> [String] {
		switch on.kind {
		case .screen: return shots.first { $0.id == on.id }?.tags ?? []
		case .group: return clusters.first { $0.number == on.id }?.tags ?? []
		case .flow: return routes.first { $0.number == on.id }?.tags ?? []
		}
	}

	func tag(_ add: Bool, _ word: String, _ on: Tagging) {
		change(["tag", add ? "add" : "drop", word] + (on.kind == .screen ? [String(on.id)] : [on.kind == .group ? "--group" : "--flow", String(on.id)]))
	}

	@discardableResult
	func shut() -> Bool {
		let held = writing != nil || boxing > 0 || tagging != nil || against > 0 || !naming.isEmpty || linking
		linking = false
		naming = ""
		writing = nil
		boxing = 0
		tagging = nil
		against = 0
		return held
	}

	func unname(_ kinds: String...) {
		if kinds.contains(where: naming.hasPrefix) { naming = "" }
	}

	func widen() {
		lit = []
		marked = []
	}

	var isolated: [Design.Flow] {
		guard !lit.isEmpty else { return [] }
		var out = routes.filter { lit.contains($0.number) }
		if lit.contains(0) {
			let rest = chart.rest
			out.append(Design.Flow(number: 0, name: "No flow", steps: rest, states: [], mark: rest.first ?? 0))
		}
		return out
	}

	func mark(_ tag: String, _ add: Bool) {
		if add {
			marked.formSymmetricDifference([tag])
		} else {
			marked = [tag]
			lit = []
		}
		at = -1
	}

	func isolate(_ number: Int, _ add: Bool) {
		if !add {
			lit = [number]
			marked = []
		} else if lit.contains(number) {
			lit.remove(number)
		} else {
			lit.insert(number)
		}
		at = -1
	}

	func found(_ chart: Design.Chart) -> Design.Found {
		var out = Design.find(query, chart)
		guard let matches = Design.matcher(query) else { return out }
		out.screens += chart.names.keys.sorted().filter { !out.screens.contains($0) && tied[$0].map { matches($0.name) } == true }
		return out
	}

	func hunt() {
		if part != "flow" || mood?.kind != "screens" { wireframe() }
		opened = 0
		folded = false
		hunting = true
	}

	func change(_ args: [String]) {
		guard let mood else { return }
		edit(args + ["--board", mood.name])
	}

	func fill(_ found: [String: Any]?) {
		func ints(_ value: Any?) -> [Int] { value as? [Int] ?? [] }
		let held = found?["flows"] as? [[String: Any]] ?? []
		flows = Dictionary(grouping: held) { $0["board"] as? Int ?? 0 }.mapValues { $0.map { Design.Flow(number: $0["number"] as? Int ?? 0, name: $0["name"] as? String ?? "", steps: ints($0["steps"]), states: $0["states"] as? [[Int]] ?? [], mark: $0["mark"] as? Int ?? 0, tags: $0["tags"] as? [String] ?? []) }.sorted { $0.number < $1.number } }
		let grouped = found?["groups"] as? [[String: Any]] ?? []
		groups = Dictionary(grouping: grouped) { $0["board"] as? Int ?? 0 }.mapValues { $0.map { Design.Group(number: $0["number"] as? Int ?? 0, name: $0["name"] as? String ?? "", screens: ints($0["screens"]), tags: $0["tags"] as? [String] ?? []) }.sorted { $0.number < $1.number } }
		lit = lit.filter { $0 == 0 || $0 <= routes.count }
		marked = marked.intersection(Design.tags(chart).map(\.name))
		tasking = found?["tasks"] as? Bool ?? true
	}

	func place(_ id: Int, _ spot: CGPoint?) {
		guard let at = shots.firstIndex(where: { $0.id == id }) else { return }
		shots[at].place = spot
		move(id, spot)
	}

	func step(_ image: Int) {
		opened = image
		region = nil
		at = deck.firstIndex { $0.id == image } ?? at
	}

	func enter(_ next: String) {
		let held = part == "gallery" || next == "gallery" ? focus : 0
		part = next
		opened = 0
		at = deck.firstIndex { $0.id == held } ?? (next == "gallery" && !deck.isEmpty ? 0 : -1)
	}

	func go(_ by: Int) {
		let row = deck
		guard row.indices.contains(at + by) else { return }
		shut()
		at += by
		if opened > 0 {
			opened = row[at].id
			region = nil
		}
	}

	func pick(_ mood: Mood) {
		board = mood.id
		at = -1
		widen()
		shut()
		query = ""
		picked = []
		opened = 0
		if !["grid", "flow", "findings", "gallery"].contains(part) { part = mood.kind == "screens" ? "flow" : "grid" }
		if part == "gallery", !deck.isEmpty { at = 0 }
	}

	var wired: Bool {
		["flow", "gallery"].contains(part) ? mood?.kind != "inspiration" : ["grid", "findings"].contains(part) && mood?.kind == "screens"
	}

	func wireframe() {
		let held = part == "gallery" ? focus : 0
		if mood?.kind != "screens", let wire = boards.first(where: { $0.kind == "screens" && $0.images > 0 }) ?? boards.first(where: { $0.kind == "screens" }) {
			board = wire.id
			widen()
		}
		part = "flow"
		at = shown.firstIndex { $0.id == held } ?? -1
		picked = []
		opened = 0
		shut()
	}

	var focus: Int {
		if opened > 0 { return opened }
		let row = deck
		return ["grid", "flow", "gallery"].contains(part) && row.indices.contains(at) ? row[at].id : 0
	}

	var pins: [Pin] {
		shown.flatMap(\.pins).sorted { $0.n < $1.n }
	}

	var current: Concept? {
		concepts.first { $0.id == concept }
	}

	var mood: Mood? {
		boards.first { $0.id == board }
	}

	var count: Int {
		["grid", "gallery"].contains(part) ? deck.count : part == "findings" ? pins.count : part == "concepts" ? concepts.count : 0
	}

	var compared: [Concept] {
		let set = concepts.filter { compare.contains($0.id) }
		return Array((set.count >= 2 ? set : concepts).prefix(4))
	}

	func leaf(_ shot: Shot, _ live: Bool) -> Leaf? {
		guard let target = URL(string: shot.page) else { return nil }
		let held = leaves[shot.id].flatMap { $0.target == target && $0.wide == Double(shot.width) ? $0 : nil } ?? Leaf(target, Double(shot.width))
		held.live = live
		leaves[shot.id] = held
		return held
	}

	func home(_ root: String) -> String {
		dir.isEmpty ? root : dir
	}

	static func read(_ dir: String) -> (root: String, tied: [Int: Tie], coded: [Join]) {
		let first = String(decoding: git(dir, ["worktree", "list", "--porcelain"]).out, as: UTF8.self).split(separator: "\n").first.map(String.init) ?? ""
		let root = first.hasPrefix("worktree ") ? String(first.dropFirst(9)) : dir
		let linked = (try? JSONSerialization.jsonObject(with: call(NSHomeDirectory() + "/.local/bin/slyed", ["design", "graph", "--json"], dir: root).out)) as? [[String: Any]] ?? []
		var code: [Int: Tie] = [:]
		let pictured = Dictionary(linked.compactMap { tree in (tree["image"] as? Int).map { (tree["screen"] as? String ?? "", $0) } }, uniquingKeysWith: { first, _ in first })
		let called = Dictionary(linked.compactMap { tree in (tree["image"] as? Int).map { (tree["name"] as? String ?? "", $0) } }, uniquingKeysWith: { first, _ in first })
		var wired: [Join] = []
		for tree in linked {
			guard let image = tree["image"] as? Int else { continue }
			for link in tree["links"] as? [[String: Any]] ?? [] {
				if let to = pictured[link["to"] as? String ?? ""], to != image { wired.append(Join(from: image, to: to, label: link["label"] as? String ?? "")) }
			}
			for name in tree["uses"] as? [String] ?? [] {
				if let to = called[name], to != image { wired.append(Join(from: image, to: to, label: "uses")) }
			}
		}
		for tree in linked where !(tree["path"] as? String ?? "").isEmpty {
			let screen = tree["screen"] as? String ?? ""
			for image in tree["shows"] as? [Int] ?? [] {
				code[image] = Tie(screen: screen, name: tree["name"] as? String ?? screen, path: tree["path"] as? String ?? "", line: tree["line"] as? Int ?? 0)
			}
		}
		return (root, code, Array(Set(wired)).sorted { ($0.from, $0.to, $0.label) < ($1.from, $1.to, $1.label) })
	}
}
