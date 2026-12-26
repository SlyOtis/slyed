import AppKit
import Combine
import SwiftUI
import Chrome

struct Switchboard: View {
	@ObservedObject var model: Model
	@ObservedObject var live: Live
	@ObservedObject var tick: Tick
	@ObservedObject var insight: Insight
	@ObservedObject var depot: Depot
	let reveal: (String) -> Void
	@ObservedObject private var governor = Governor.shared
	@ObservedObject private var lanes = BoardLanes.shared
	@StateObject private var signals = Signals()
	static let order = ["doing", "testing", "review", "staged", "blocked", "open", "draft"]
	static let shown = 8
	static let latest = 8

	var cards: [Card] {
		live.cards.filter { insight.project.isEmpty || $0.repo == insight.project }
	}

	var racks: [(name: String, cards: [Card], more: Int)] {
		let grouped = Dictionary(grouping: cards.filter { $0.status != "done" }) { $0.domain.isEmpty ? "other" : $0.domain }
		func place(_ card: Card) -> Int { Board.place(card, live.focus[card.repo] ?? "") }
		return grouped.sorted { (place($0.value[0]), $0.key) < (place($1.value[0]), $1.key) }.map { name, held in
			let sorted = held.sorted { (Switchboard.order.firstIndex(of: $0.status) ?? 9, Int($0.number) ?? 0) < (Switchboard.order.firstIndex(of: $1.status) ?? 9, Int($1.number) ?? 0) }
			return (name, Array(sorted.prefix(Switchboard.shown)), max(sorted.count - Switchboard.shown, 0))
		}
	}

	var since: Date {
		Date().addingTimeInterval(-Double(insight.range) * 86400)
	}

	var landed: [Card] {
		let since = since
		return Array(cards.filter { $0.status == "done" && $0.updated >= since && !lanes.cleaned.contains($0.id) }.sorted { $0.updated > $1.updated }.prefix(12))
	}

	var agents: [Agent] {
		let repo = insight.project
		guard !repo.isEmpty else { return tick.agents }
		let trees = Set(cards.map(\.tree).filter { !$0.isEmpty })
		return tick.agents.filter { agent in agent.dir == repo || agent.dir.hasPrefix(repo + "/") || live.feeds.contains { $0.group == agent.sid && !$0.trees.isDisjoint(with: trees) } }
	}

	var feeds: [Feed] {
		let held = Set(agents.map(\.sid))
		return live.feeds.filter { held.contains($0.group) }
	}

	func lane(_ card: Card) -> String {
		"l:" + (card.domain.isEmpty ? "other" : card.domain)
	}

	func dock(_ feed: Feed, _ open: [Card]) -> Card? {
		let main = tick.agents.first { $0.sid == feed.group }
		let own = feed.id == main?.logs.first
		let held = own ? open.first { $0.session == feed.group || $0.session == main?.name } : nil
		let treed = open.filter { !$0.tree.isEmpty && feed.trees.contains($0.tree) }
		return held ?? treed.first { $0.status == "doing" } ?? treed.first
	}

	var past: [Signal] {
		let repo = insight.project
		let since = since
		let known = cards
		let moves = live.moves.filter { repo.isEmpty || $0.card.hasPrefix(repo + "#") }.map { move in
			let done = move.to == "done"
			let at = "l:" + (move.domain.isEmpty ? "other" : move.domain)
			let from = done || ["blocked", "review", "staged", "testing"].contains(move.to) ? at : "desk"
			let to = done ? "rail" : move.to == "blocked" ? "you" : from == at ? "desk" : at
			return Signal(id: move.id, kind: done ? "lands" : "moves", text: "#" + move.number + (move.from.isEmpty ? " is " : " " + move.from + " to ") + move.to + " · " + move.title, from: from, to: to, at: move.at)
		}
		let commits = live.commits.filter { repo.isEmpty || $0.repo == repo }.prefix(8).map { commit in
			let card = known.first { $0.repo == commit.repo && !$0.tree.isEmpty && commit.refs.contains($0.tree) }
			let from = card.flatMap { $0.status == "done" ? nil : lane($0) } ?? "desk"
			return Signal(id: "commit " + commit.id, kind: "commits", text: commit.who + " commits " + commit.id + " " + commit.subject, from: from, to: "git", at: Date(timeIntervalSince1970: commit.at))
		}
		return (moves + commits).filter { $0.at >= since }
	}

	func observe() {
		let open = racks.flatMap(\.cards)
		signals.observe(feeds, past, agents, insight.waits) { dock($0, open).map(lane) ?? "desk" }
	}

	func head(_ title: String) -> some View {
		Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.dim).lineLimit(1)
	}

	var ends: some View {
		let asking = agents.contains { !$0.questions.isEmpty }
		let busy = agents.contains { $0.status == "busy" }
		let reading = signals.flying.contains { $0.from == "k" }
		let runs = feeds.compactMap { feed in feed.lines.last { $0.firstMatch(of: Signals.tests) != nil }.map { (feed: feed, line: $0, running: feed.busy && feed.lines.last == $0) } }
		let run = runs.first { $0.running } ?? runs.last
		let here = insight.project.isEmpty || insight.project == model.repo
		let branch = here ? depot.branch : ""
		return HStack(spacing: 8) {
			Module(title: "Sessions", word: agents.isEmpty ? "none" : busy ? "busy" : "quiet", tint: busy ? Ink.busy : Ink.dim, tip: "The sessions at work, click goes to Running now", slim: true) { reveal("running") }
				.anchorPreference(key: Pins.self, value: .bounds) { ["desk": $0] }
			Module(title: "You", word: asking ? "asked" : "clear", tint: asking ? Ink.warn : Ink.dim, tip: "Questions of the sessions that wait for you, click opens them", slim: true) { model.openQuestions() }
				.anchorPreference(key: Pins.self, value: .bounds) { ["you": $0] }
			Module(title: "Knowledge", word: reading ? "read" : "idle", tint: reading ? Ink.info : Ink.dim, tip: "Plans, specs, architecture, design and memory the sessions read, click goes to Top boxes", slim: true) { reveal("boxes") }
				.anchorPreference(key: Pins.self, value: .bounds) { ["k": $0] }
			Module(title: "Build and tests", word: run.map { $0.running ? "running" : "ran" } ?? "none seen", tint: run?.running == true ? Ink.busy : Ink.dim,
				note: run.map { String($0.line.dropFirst(5).prefix(32)) } ?? "", tip: run.map { $0.feed.name + " · " + $0.line.dropFirst(5) } ?? "No build or test command in the logs of the running agents", slim: true)
				.anchorPreference(key: Pins.self, value: .bounds) { ["build": $0] }
			Module(title: "Git", word: !here ? "not open" : branch.isEmpty ? "not read" : depot.changes.isEmpty ? "clean" : "\(depot.changes.count) changed", tint: branch.isEmpty ? Ink.dim : depot.changes.isEmpty ? Ink.good : Ink.warn,
				note: branch, tip: here ? "The repository of the open project, click opens the Git page" : "Git reads the open project only, click opens its Git page", slim: true) { model.openGit() }
				.anchorPreference(key: Pins.self, value: .bounds) { ["git": $0] }
		}
	}

	func module(_ card: Card, _ working: [String: [String]]) -> some View {
		let names = working[card.id] ?? []
		return Module(title: "#" + card.number + " " + card.title, word: card.status, tint: Board.tone(card.status),
			note: names.isEmpty ? card.session : names.joined(separator: ", "), tip: card.title + " in " + (card.repo as NSString).lastPathComponent + ", click opens the task") {
			let agent = tick.agents.first { $0.name == card.session || $0.sid == card.session }
			DispatchQueue.global().async {
				let text = taskText(card.repo, card.number)
				DispatchQueue.main.async { model.converse(agent, "#" + card.number + " " + card.title, agent?.logs.first ?? "", text) }
			}
		}
	}

	var board: some View {
		let racks = racks
		let open = racks.flatMap(\.cards)
		let landed = landed
		let working = Dictionary(grouping: feeds.filter(\.busy)) { dock($0, open)?.id ?? "" }.mapValues { $0.map(\.name) }
		let cords = ["you", "k", "build", "git"].map { ($0, "desk") } + racks.flatMap { [("desk", "l:" + $0.name), ("l:" + $0.name, "rail")] }
		return VStack(alignment: .leading, spacing: Wires.drop * 2) {
			ends
			HStack(alignment: .top, spacing: 8) {
				ForEach(racks, id: \.name) { lane in
					VStack(alignment: .leading, spacing: 6) {
						head(lane.name)
						ForEach(lane.cards) { module($0, working) }
						if lane.more > 0 {
							Text("\(lane.more) more").font(.system(size: 10)).foregroundStyle(Ink.dim)
						}
					}
					.transformAnchorPreference(key: Pins.self, value: .bounds) { $0["l:" + lane.name] = $1 }
				}
				if racks.isEmpty {
					Text("No task is in work or waiting.").font(.system(size: 12)).foregroundStyle(Ink.dim)
				}
			}
			VStack(alignment: .leading, spacing: 6) {
				head("Integration")
				if landed.isEmpty {
					Text("Nothing landed in the last \(insight.range) days.").font(.system(size: 12)).foregroundStyle(Ink.dim)
				}
				HStack(alignment: .top, spacing: 8) {
					ForEach(landed) { module($0, [:]) }
				}
			}
			.transformAnchorPreference(key: Pins.self, value: .bounds) { $0["rail"] = $1 }
		}
		.backgroundPreferenceValue(Pins.self) { anchors in
			GeometryReader { area in
				Wires(pins: anchors.mapValues { area[$0] }, cords: cords, flying: signals.flying)
			}
		}
	}

	var happening: some View {
		var seen: Set<String> = []
		let list = (signals.log + past).filter { seen.insert($0.id).inserted }.sorted { $0.at > $1.at }.prefix(Switchboard.latest)
		return VStack(alignment: .leading, spacing: 2) {
			HStack(spacing: 10) {
				head("What is happening")
				Spacer(minLength: 0)
				ForEach(Signal.kinds, id: \.0) { kind in
					HStack(spacing: 4) {
						Circle().fill(kind.1).frame(width: 6, height: 6)
						Text(kind.0).font(.system(size: 10)).foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
					}
				}
			}
			if list.isEmpty {
				Text("Nothing has happened yet.").font(.system(size: 12)).foregroundStyle(Ink.dim)
			}
			ForEach(Array(list)) { signal in
				HStack(spacing: 6) {
					Circle().fill(signal.tint).frame(width: 6, height: 6)
					Text(signal.kind).font(.system(size: 10, weight: .medium)).foregroundStyle(signal.tint).frame(width: 50, alignment: .leading)
					Text(signal.text).font(.system(size: 11.5)).lineLimit(1).truncationMode(.tail)
					Spacer(minLength: 4)
					Text(signal.at.formatted(date: Calendar.current.isDateInToday(signal.at) ? .omitted : .abbreviated, time: .shortened)).font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
				}
				.padding(.horizontal, 5).frame(height: 20).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.tile))
			}
		}
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			ScrollView(.horizontal) {
				board
			}
			happening
		}
		.padding(.horizontal, 4).padding(.vertical, 4)
		.onAppear(perform: observe)
		.onReceive(live.objectWillChange.merge(with: tick.objectWillChange, insight.objectWillChange).debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { observe() }
	}
}
