import AppKit
import SwiftUI

struct BoardGraph: View {
	let cards: [Card]
	let known: [Card]
	let read: (Card) -> Void

	var body: some View {
		let open = cards.filter { $0.status != "done" }
		let done = Set(known.filter { $0.status == "done" }.map(\.id))
		let shown = Set(open.map(\.id))
		let last = (open.map(\.wave).max() ?? 0) + 1
		let cords = open.flatMap { card in card.depends.map { (card.repo + "#" + $0, card.id) } }.filter { shown.contains($0.0) }
		var placed: [String: Int] = [:]
		for _ in open {
			for card in open {
				let behind = cords.filter { $0.1 == card.id }.compactMap { placed[$0.0] }.max() ?? 0
				placed[card.id] = max(card.wave == 0 ? last : card.wave, behind + 1)
			}
		}
		let columns = Dictionary(grouping: open) { placed[$0.id] ?? last }
		let repos = Set(open.map(\.repo)).count
		return GeometryReader { area in
			ScrollView([.horizontal, .vertical]) {
				HStack(alignment: .top, spacing: Wires.drop * 4) {
					ForEach(columns.keys.sorted(), id: \.self) { wave in
						VStack(alignment: .leading, spacing: 6) {
							Text("WAVE \(wave)").font(.system(size: 10, weight: .medium)).tracking(0.6).foregroundStyle(Ink.dim)
							ForEach((columns[wave] ?? []).sorted { (-$0.priority, $0.repo, Int($0.number) ?? 0) < (-$1.priority, $1.repo, Int($1.number) ?? 0) }) { card in
								node(card, card.depends.filter { !done.contains(card.repo + "#" + $0) }, repos)
									.anchorPreference(key: Pins.self, value: .bounds) { [card.id: $0] }
							}
						}
					}
					if open.isEmpty {
						Text("No task is open.").font(.system(size: 12)).foregroundStyle(Ink.dim)
					}
				}
				.backgroundPreferenceValue(Pins.self) { anchors in
					GeometryReader { space in
						Wires(pins: anchors.mapValues { space[$0] }, cords: cords, flying: [], across: true)
					}
				}
				.padding(8)
				.frame(minWidth: area.size.width, minHeight: area.size.height, alignment: .topLeading)
			}
		}
		.background(RoundedRectangle(cornerRadius: Ink.card).fill(Ink.pane))
	}

	func node(_ card: Card, _ needs: [String], _ repos: Int) -> some View {
		let waits = [needs.isEmpty ? "" : "waits on " + needs.map { "#" + $0 }.joined(separator: " "), card.questions > 0 ? "open question" : ""].filter { !$0.isEmpty }
		let blocked = card.status == "blocked" || !waits.isEmpty
		let note = [card.domain.isEmpty ? "no domain" : card.domain, "priority \(card.priority)", repos > 1 ? (card.repo as NSString).lastPathComponent : ""] + waits
		return Module(title: "#" + card.number + " " + card.title, word: card.status + (blocked && card.status != "blocked" ? " · blocked" : ""), tint: Board.tone(card.status),
			note: note.filter { !$0.isEmpty }.joined(separator: " · "), tip: card.title + " · " + note.filter { !$0.isEmpty }.joined(separator: " · ") + ", click opens the task") { read(card) }
	}
}
