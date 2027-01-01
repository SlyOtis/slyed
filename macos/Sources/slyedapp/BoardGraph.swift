import AppKit
import SwiftUI

// The open tasks as an isometric flow: each wave a plate on the floor, each task a solid in the tone of its status, each
// dependency a way from the task it waits on. One Canvas draws it all; a clear hit area over each solid opens the task.
struct BoardGraph: View {
	let cards: [Card]
	let known: [Card]
	let read: (Card) -> Void
	@State private var hovered = ""

	static let unit: CGFloat = 30
	static let side: CGFloat = 1.6
	static let tall: CGFloat = 0.9
	static let waves: CGFloat = 4.6
	static let rows: CGFloat = 4.4
	static let tones: [String: NSColor] = ["draft": Iso.sand, "open": Iso.sand, "doing": Iso.amber, "staged": Sheet.tone(0x4f8a8a), "review": Iso.sky, "testing": Iso.lilac, "blocked": Iso.coral, "done": Iso.mint]

	struct Place {
		let card: Card
		let u: CGFloat
		let v: CGFloat
		let label: String
		let tip: String
	}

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
		let waves = columns.keys.sorted()
		let places = waves.enumerated().flatMap { index, wave in
			(columns[wave] ?? []).sorted { (-$0.priority, $0.repo, Int($0.number) ?? 0) < (-$1.priority, $1.repo, Int($1.number) ?? 0) }.enumerated().map { row, card in
				place(card, CGFloat(index) * BoardGraph.waves, CGFloat(row) * BoardGraph.rows, card.depends.filter { !done.contains(card.repo + "#" + $0) }, repos)
			}
		}
		let plates = waves.enumerated().map { index, wave in (wave, CGFloat(index) * BoardGraph.waves, CGFloat(columns[wave]?.count ?? 0)) }
		let (frame, iso) = BoardGraph.frame(places)
		return GeometryReader { area in
			ScrollView([.horizontal, .vertical]) {
				ZStack(alignment: .topLeading) {
					Canvas { context, size in
						iso.floor(&context, size)
						for (wave, u, count) in plates {
							let wide: CGFloat = BoardGraph.side + 1.4
							let deep: CGFloat = (count - 1) * BoardGraph.rows + wide
							iso.plate(&context, u - 0.7, -0.7, wide, deep, Iso.sand)
						}
						let at = Dictionary(uniqueKeysWithValues: places.map { ($0.card.id, $0) })
						for (from, to) in cords {
							guard let a = at[from], let b = at[to] else { continue }
							iso.route(&context, BoardGraph.top(iso, a), BoardGraph.top(iso, b), hovered == a.card.id || hovered == b.card.id ? BoardGraph.tone(b.card) : nil)
						}
						for place in places.sorted(by: { $0.u + $0.v < $1.u + $1.v }) {
							iso.box(&context, place.u, place.v, BoardGraph.side, BoardGraph.side, BoardGraph.tall, BoardGraph.tone(place.card), lit: hovered == place.card.id)
						}
						for place in places {
							let foot = iso.at(place.u + BoardGraph.side, place.v + BoardGraph.side)
							iso.pill(&context, place.label, CGPoint(x: foot.x, y: foot.y + 14), width: 400)
						}
						for (wave, u, _) in plates {
							let corner = iso.at(u - 0.7, -0.7)
							iso.pill(&context, "WAVE \(wave)", CGPoint(x: corner.x, y: corner.y - BoardGraph.tall * BoardGraph.unit - 22), fill: Iso.sand, bold: true)
						}
					}
					.frame(width: max(frame.width, area.size.width), height: max(frame.height, area.size.height))
					ForEach(places, id: \.card.id) { place in
						let box = BoardGraph.hit(iso, place)
						Color.clear.contentShape(Rectangle())
							.frame(width: box.width, height: box.height)
							.offset(x: box.minX, y: box.minY)
							.onHover { inside in hovered = inside ? place.card.id : hovered == place.card.id ? "" : hovered }
							.onTapGesture { read(place.card) }
							.tip(place.tip)
					}
					if open.isEmpty {
						Text("No task is open.").font(.system(size: 12)).foregroundStyle(Ink.dim).padding(8)
					}
				}
				.frame(minWidth: area.size.width, minHeight: area.size.height, alignment: .topLeading)
			}
		}
		.background(RoundedRectangle(cornerRadius: Ink.card).fill(Color(nsColor: Iso.paper)))
	}

	func place(_ card: Card, _ u: CGFloat, _ v: CGFloat, _ needs: [String], _ repos: Int) -> Place {
		let waits = [needs.isEmpty ? "" : "waits on " + needs.map { "#" + $0 }.joined(separator: " "), card.questions > 0 ? "open question" : ""].filter { !$0.isEmpty }
		let blocked = card.status == "blocked" || !waits.isEmpty
		let note = [card.status + (blocked && card.status != "blocked" ? " · blocked" : ""), card.domain.isEmpty ? "no domain" : card.domain, "priority \(card.priority)", repos > 1 ? (card.repo as NSString).lastPathComponent : ""] + waits
		let title = card.title.count > 16 ? String(card.title.prefix(15)) + "…" : card.title
		return Place(card: card, u: u, v: v, label: "#" + card.number + " " + title, tip: card.title + " · " + note.filter { !$0.isEmpty }.joined(separator: " · ") + ", click opens the task")
	}

	static func tone(_ card: Card) -> NSColor {
		tones[card.status] ?? Iso.sand
	}

	static func top(_ iso: Iso, _ place: Place) -> CGPoint {
		iso.at(place.u + side / 2, place.v + side / 2, tall)
	}

	// The screen box of a solid and its pill, where the pointer opens the task.
	static func hit(_ iso: Iso, _ place: Place) -> CGRect {
		let left = iso.at(place.u, place.v + side).x
		let right = iso.at(place.u + side, place.v).x
		let top = iso.at(place.u, place.v, tall).y
		let bottom = iso.at(place.u + side, place.v + side).y + 24
		return CGRect(x: left, y: top, width: right - left, height: bottom - top)
	}

	// The canvas size and the projection that puts every plate, solid and pill inside it with a margin.
	static func frame(_ places: [Place]) -> (CGSize, Iso) {
		var corners: [(CGFloat, CGFloat, CGFloat)] = []
		for place in places {
			let near: CGFloat = -0.7
			let far: CGFloat = side + 0.7
			corners.append((place.u + near, place.v + near, tall))
			corners.append((place.u + far, place.v + near, 0))
			corners.append((place.u + near, place.v + far, 0))
			corners.append((place.u + far, place.v + far, 0))
		}
		let bounds = Iso.bounds(corners, unit: unit)
		let margin = CGSize(width: 110, height: 72)
		let origin = CGPoint(x: margin.width - bounds.minX, y: margin.height - bounds.minY)
		return (CGSize(width: bounds.width + margin.width * 2, height: bounds.height + margin.height * 2), Iso(unit: unit, origin: origin))
	}
}
