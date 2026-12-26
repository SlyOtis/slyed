import AppKit
import SwiftUI

final class Signals: ObservableObject {
	static let travel = 1.4
	static let tests = #/^Bash .*\b(build|test|tests|check|lint|vitest|pytest)\b/#
	@Published var log: [Signal] = []
	@Published var flying: [Signal] = []
	let opened = Date()
	private var lines: [String: [String]] = [:]
	private var seen: Set<String> = []
	private var asked: [String: Int] = [:]
	private var waits: Set<String> = []

	func observe(_ feeds: [Feed], _ past: [Signal], _ agents: [Agent], _ held: [String], _ dock: (Feed) -> String) {
		let settled = Date().timeIntervalSince(opened) > 4
		var fresh: [Signal] = []
		for feed in feeds {
			if let old = lines[feed.id] {
				for (at, line) in added(old, feed.lines).suffix(settled ? 4 : 0).enumerated() {
					if let made = signal(feed, line, dock(feed), "\(feed.id)\n\(Date().timeIntervalSince1970)\n\(at)") {
						fresh.append(made)
					}
				}
			} else if settled, feed.busy, let born = (try? FileManager.default.attributesOfItem(atPath: feed.id)[.creationDate]) as? Date, born >= opened.addingTimeInterval(-5) {
				fresh.append(Signal(id: feed.id + "\nstart", kind: "starts", text: feed.name + " starts " + feed.detail, from: "desk", to: dock(feed), at: born))
			}
			lines[feed.id] = feed.lines
		}
		for one in past where seen.insert(one.id).inserted && one.at >= opened.addingTimeInterval(-5) {
			fresh.append(one)
		}
		for agent in agents {
			if let before = asked[agent.sid], agent.questions.count > before {
				fresh.append(Signal(id: agent.sid + "\nasks\n\(Date().timeIntervalSince1970)", kind: "waits", text: agent.name + " asks " + agent.why, from: "desk", to: "you", at: Date()))
			}
			asked[agent.sid] = agent.questions.count
		}
		if settled {
			for line in held where !waits.contains(line) {
				fresh.append(Signal(id: line + "\n\(Date().timeIntervalSince1970)", kind: "waits", text: "the loop waits: " + line, from: "desk", to: "you", at: Date()))
			}
		}
		waits = Set(held)
		guard !fresh.isEmpty else { return }
		log = Array((fresh.reversed() + log).prefix(60))
		fire(Array(fresh.suffix(16)))
	}

	private func added(_ old: [String], _ new: [String]) -> ArraySlice<String> {
		for cut in 0..<old.count where new.starts(with: old[cut...]) {
			return new.dropFirst(old.count - cut)
		}
		return new[...]
	}

	private func signal(_ feed: Feed, _ line: String, _ at: String, _ id: String) -> Signal? {
		let tool = String(line.prefix { $0 != " " })
		let rest = String(line.dropFirst(tool.count).drop { $0 == " " })
		let text = feed.name + " " + rest
		switch tool {
		case "Read", "Grep", "Glob": return Signal(id: id, kind: "reads", text: text, from: source(rest), to: at, at: Date())
		case "Edit", "MultiEdit", "Write", "NotebookEdit": return Signal(id: id, kind: "edits", text: text, from: at, to: "git", at: Date())
		case "AskUserQuestion": return Signal(id: id, kind: "waits", text: text, from: at, to: "you", at: Date())
		case "Bash":
			if line.firstMatch(of: Signals.tests) != nil { return Signal(id: id, kind: "runs", text: text, from: at, to: "build", at: Date()) }
			if rest.hasPrefix("slyed memory") || rest.hasPrefix("slyed box") { return Signal(id: id, kind: "reads", text: text, from: source(rest), to: at, at: Date()) }
			return nil
		default: return nil
		}
	}

	private func source(_ subject: String) -> String {
		let words = subject.lowercased()
		return ["memory", "spec", "architect", "design", "plan", "vision"].contains { words.contains($0) } ? "k" : "git"
	}

	private func fire(_ list: [Signal]) {
		guard !Governor.shared.still else { return }
		let now = Date()
		flying = Array((flying + list.enumerated().map { at, one in
			var made = one
			made.born = now.addingTimeInterval(Double(at) * 0.12)
			return made
		}).suffix(24))
		DispatchQueue.main.asyncAfter(deadline: .now() + Signals.travel + Double(list.count) * 0.12) {
			self.flying.removeAll { $0.born.addingTimeInterval(Signals.travel) <= Date() }
		}
	}
}
