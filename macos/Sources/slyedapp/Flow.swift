import AppKit
import Core
import SwiftUI
import Chrome

struct Flow: View {
	var model: Model
	var studio: Studio
	@ObservedObject var lens: Lens
	@State private var held: [Int] = []
	@State private var pulled = CGSize.zero
	@State private var guides: [Guide] = []
	@State private var from: CGSize?
	@State private var over = 0
	@State private var wire: (from: Int, to: CGPoint)?
	@State private var chosen: Join?
	@State private var label = ""
	@State private var title = ""
	@State private var word = ""
	@State private var tasked = true
	@State private var titling = false
	@FocusState private var wording: Bool
	@State private var wheel: Any?
	@State private var reading = false
	@State private var drawing: CGRect?
	@State private var tall: CGFloat = 120
	@FocusState private var typing: Bool

	struct Drawn {
		let shots: [Shot]
		let joins: [Join]
		let lit: [Design.Flow]
		let tints: [Join: Int]
		let sheet: Atlas.Sheet
		let rest: [Int: CGRect]
		let world: [Int: CGRect]
		let narrowed: Bool
	}

	struct Tile {
		let group: Design.Group?
		let family: [Int]
		let frame: CGRect
		let head: CGRect
	}

	typealias Said = (name: Bool, tie: Bool)

	var key: String {
		"\(studio.root)#\(studio.board)#\(studio.shown.isEmpty)#\(studio.lit.sorted())#\(studio.marked.sorted())"
	}

	var crown: CGFloat {
		max(13, min(20, Atlas.crown * lens.unit))
	}

	var pad: CGFloat {
		max(3, min(12, 0.06 * lens.unit))
	}

	var side: CGFloat {
		studio.part == "gallery" || studio.clusters.isEmpty && studio.routes.isEmpty ? 0 : studio.folded ? 40 : Legend.width + 8
	}

	func scene() -> Drawn {
		let lit = studio.isolated
		let narrowed = studio.narrowed
		var shots = studio.shown
		let stored = Set(studio.joins)
		var joins = studio.joins + studio.coded.filter { !stored.contains($0) }
		var tints: [Join: Int] = [:]
		if narrowed {
			let chart = studio.chart
			let tagged = Design.tagged(studio.marked, chart)
			let held = studio.kept ?? []
			shots = shots.filter { held.contains($0.id) }.map { shot in
				var one = shot
				one.place = nil
				return one
			}
			joins = zip(chart.hops, Design.states(chart.names, chart.hops)).filter { $0.1 && held.contains($0.0.from) && held.contains($0.0.to) }.map { Join(from: $0.0.from, to: $0.0.to, label: $0.0.label) }
			for flow in lit {
				for hop in Design.along(flow, chart) {
					let join = Join(from: hop.from, to: hop.to, label: hop.label)
					guard tints[join] == nil else { continue }
					tints[join] = flow.number
					joins.append(join)
				}
			}
			let drawn = Set(joins)
			joins += studio.joins.filter { tagged.contains($0.from) && tagged.contains($0.to) && !drawn.contains($0) }
		}
		let sheet = Atlas.lay(shots, joins, studio.clusters, states: studio.states)
		if !studio.states {
			var host: [Int: Int] = [:]
			for family in sheet.families { for id in family { host[id] = family.first } }
			var seen = Set<Join>()
			joins = joins.compactMap { join in
				let moved = Join(from: host[join.from] ?? join.from, to: host[join.to] ?? join.to, label: join.label)
				guard moved.from != moved.to, seen.insert(moved).inserted else { return nil }
				if let tint = tints[join] { tints[moved] = tint }
				return moved
			}
		}
		let rest = settled(shots, sheet)
		var world = rest
		for id in held { world[id] = rest[id]?.offsetBy(dx: pulled.width, dy: pulled.height) }
		return Drawn(shots: shots, joins: joins, lit: lit, tints: tints, sheet: sheet, rest: rest, world: world, narrowed: narrowed)
	}

	func settled(_ shots: [Shot], _ sheet: Atlas.Sheet) -> [Int: CGRect] {
		let named = Dictionary(shots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		func bounds(_ spots: [CGRect]) -> CGRect? {
			spots.dropFirst().reduce(spots.first) { $0?.union($1) }
		}
		func laid(_ family: [Int]) -> [Int: CGRect] {
			Dictionary(family.compactMap { id in sheet.spots[id].map { (id, $0) } }, uniquingKeysWith: { first, _ in first })
		}
		func placed(_ family: [Int]) -> [Int: CGRect] {
			var shift = CGSize.zero
			if let host = family.first, let place = named[host]?.place, let spot = sheet.spots[host] {
				shift = CGSize(width: place.x - spot.minX, height: place.y - spot.minY)
			}
			var spots: [Int: CGRect] = [:]
			for id in family {
				guard let shot = named[id], var spot = sheet.spots[id] else { continue }
				if let place = shot.place { spot.origin = place } else { spot = spot.offsetBy(dx: shift.width, dy: shift.height) }
				spots[id] = spot
			}
			return spots
		}
		let moved = sheet.families.map { family in family.contains { named[$0]?.place != nil } }
		var out: [Int: CGRect] = [:]
		var taken: [CGRect] = []
		for (at, family) in sheet.families.enumerated() {
			var spots = laid(family)
			if moved[at] {
				let wanted = placed(family)
				let ahead = sheet.families.indices.filter { $0 > at && !moved[$0] }.compactMap { bounds(Array(laid(sheet.families[$0]).values)) }
				if let area = bounds(Array(wanted.values)), !(taken + ahead).contains(where: { $0.intersects(area) }) { spots = wanted }
			}
			if let area = bounds(Array(spots.values)) { taken.append(area) }
			out.merge(spots) { _, new in new }
		}
		return out
	}

	func strayed(_ sheet: Atlas.Sheet, _ world: [Int: CGRect]) -> Set<Int> {
		Set(sheet.families.flatMap { family -> [Int] in
			guard let host = family.first, let base = world[host], let home = sheet.spots[host] else { return [] }
			return family.dropFirst().filter { id in
				guard let spot = world[id], let laid = sheet.spots[id] else { return false }
				return abs((spot.minX - base.minX) - (laid.minX - home.minX)) + abs((spot.minY - base.minY) - (laid.minY - home.minY)) > 0.01
			}
		})
	}

	func fit(_ spots: [Int: CGRect]) {
		guard !spots.isEmpty, lens.stage.width > 0 else { return }
		lens.show(bounds(Array(spots.values)), side)
		lens.framed = key
	}

	func bounds(_ spots: [CGRect]) -> CGRect {
		let top = Atlas.head + (studio.clusters.isEmpty ? 0 : Atlas.crown)
		return spots.reduce(CGRect.null) { $0.union(CGRect(x: $1.minX, y: $1.minY - top, width: $1.width, height: $1.height + top)) }
	}

	func reveal(_ ids: [Int], _ picked: Int) {
		var made = scene()
		if studio.narrowed, !ids.allSatisfy({ made.world[$0] != nil }) {
			studio.widen()
			made = scene()
		}
		studio.at = studio.shown.firstIndex { $0.id == picked } ?? -1
		chosen = nil
		studio.unname("screen ")
		let spots = ids.compactMap { made.world[$0] }
		guard !spots.isEmpty, lens.stage.width > 0 else { return }
		lens.centre(bounds(spots), side)
		lens.framed = key
	}

	func point(_ hop: Design.Hop) {
		reveal([hop.from, hop.to], 0)
		chosen = Join(from: hop.from, to: hop.to, label: hop.label)
		label = hop.label
	}

	func name(_ id: Int) -> String {
		studio.shots.first { $0.id == id }?.name ?? String(id)
	}

	func select(_ shot: Shot) {
		studio.at = studio.deck.firstIndex { $0.id == shot.id } ?? -1
		chosen = nil
		if studio.naming != "screen \(shot.id)" { studio.unname("screen ") }
		if studio.boxing != shot.id { studio.boxing = 0 }
	}

	func write(_ shot: Shot, _ box: CGRect?) {
		select(shot)
		studio.tagging = nil
		studio.boxing = 0
		studio.writing = Writing(image: shot.id, box: box)
	}

	func arm(_ shot: Shot) {
		select(shot)
		studio.writing = nil
		studio.tagging = nil
		studio.boxing = studio.boxing == shot.id ? 0 : shot.id
	}

	func label(_ on: Tagging) {
		studio.writing = nil
		studio.boxing = 0
		studio.tagging = on
	}

	func discard() {
		model.pulse.draft = ""
		studio.writing = nil
	}

	func open(_ shot: Shot) {
		select(shot)
		studio.opened = shot.id
		studio.region = nil
	}

	func rename(_ shot: Shot) {
		select(shot)
		title = shot.name
		studio.naming = "screen \(shot.id)"
	}

	func keep(_ shot: Shot) {
		let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
		studio.naming = ""
		if !next.isEmpty, next != shot.name { studio.rename(shot.id, next) }
	}

	func remove(_ shot: Shot) {
		studio.picked = [shot.id]
		studio.remove()
	}

	func said(_ shot: Shot, _ group: Design.Group, _ width: CGFloat) -> Said {
		width < 56 ? (false, false) : (Design.base(shot.name) == group.name, width >= 220 && studio.tied[group.host] != nil)
	}

	func lip(_ shot: Shot, _ spot: CGRect, _ said: Said) -> CGFloat {
		let room = Atlas.head * lens.unit
		if studio.naming == "screen \(shot.id)" { return max(24, min(room, 34)) }
		guard room >= 9, spot.width >= 24 else { return 0 }
		if said.name, said.tie || studio.tied[shot.id] == nil || spot.width < (room >= 28 ? 60 : 190) { return 0 }
		return max(11, min(room, 34))
	}

	func tiles(_ sheet: Atlas.Sheet, _ shots: [Shot], _ spots: [Int: CGRect]) -> [Tile] {
		let named = Dictionary(shots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
		let grouped = Dictionary(studio.clusters.flatMap { group in group.screens.map { ($0, group) } }, uniquingKeysWith: { first, _ in first })
		return sheet.families.compactMap { family in
			guard let host = family.first, let base = spots[host], let shot = named[host] else { return nil }
			let there = family.filter { spots[$0] != nil && named[$0] != nil }
			let group = grouped[host]
			guard group != nil || there.count > 1 else { return nil }
			let width = there.reduce(base.maxX) { max($0, spots[$1]?.maxX ?? $0) } - base.minX
			let heading = group.map { said(shot, $0, width) } ?? (false, false)
			var frame = there.reduce(CGRect.null) { out, id in
				guard let spot = spots[id], let shot = named[id] else { return out }
				let lift = lip(shot, spot, id == host ? heading : (false, false))
				return out.union(CGRect(x: spot.minX, y: spot.minY - lift, width: spot.width, height: spot.height + lift))
			}
			var head = CGRect.zero
			if group != nil {
				head = CGRect(x: base.minX, y: base.minY - lip(shot, base, heading) - crown, width: width, height: crown)
				frame = frame.union(head)
			}
			return Tile(group: group, family: there, frame: frame.insetBy(dx: -pad, dy: -pad), head: head)
		}
	}

	func land(_ ids: [Int], _ rest: [Int: CGRect], _ by: CGSize) -> CGSize {
		let made = scene()
		var spots = rest
		for id in ids { spots[id] = rest[id]?.offsetBy(dx: by.width, dy: by.height) }
		let all = tiles(made.sheet, made.shots, spots.mapValues { lens.screen($0) })
		guard let tile = all.first(where: { $0.family.first == ids.first }) else { return by }
		let spot = Design.free(tile.frame, all.filter { $0.family.first != ids.first }.map(\.frame))
		return CGSize(width: by.width + (spot.x - tile.frame.minX) / lens.unit, height: by.height + (spot.y - tile.frame.minY) / lens.unit)
	}

	struct Guide: Hashable {
		let from: CGPoint
		let to: CGPoint
	}

	// Smart guides as Figma draws them: a screen being dragged snaps its edges and centre to those of the screens around it
	// when they come within a few points, and a line shows each alignment it holds.
	func snap(_ ids: [Int], _ rest: [Int: CGRect], _ by: CGSize) -> (CGSize, [Guide]) {
		guard let lead = ids.first.flatMap({ rest[$0] })?.offsetBy(dx: by.width, dy: by.height) else { return (by, []) }
		let others = rest.filter { !ids.contains($0.key) }.map(\.value)
		let reach = 6 / lens.unit
		func near(_ mine: [CGFloat], _ theirs: (CGRect) -> [CGFloat]) -> CGFloat? {
			var best: CGFloat?
			for other in others {
				for a in mine {
					for b in theirs(other) where abs(b - a) <= reach && abs(b - a) < abs(best ?? .infinity) {
						best = b - a
					}
				}
			}
			return best
		}
		let dx = near([lead.minX, lead.midX, lead.maxX]) { [$0.minX, $0.midX, $0.maxX] } ?? 0
		let dy = near([lead.minY, lead.midY, lead.maxY]) { [$0.minY, $0.midY, $0.maxY] } ?? 0
		let held = lead.offsetBy(dx: dx, dy: dy)
		var lines: [Guide] = []
		let tiny = 0.5 / lens.unit
		for other in others {
			for x in [held.minX, held.midX, held.maxX] where [other.minX, other.midX, other.maxX].contains(where: { abs($0 - x) < tiny }) {
				lines.append(Guide(from: CGPoint(x: x, y: min(held.minY, other.minY)), to: CGPoint(x: x, y: max(held.maxY, other.maxY))))
			}
			for y in [held.minY, held.midY, held.maxY] where [other.minY, other.midY, other.maxY].contains(where: { abs($0 - y) < tiny }) {
				lines.append(Guide(from: CGPoint(x: min(held.minX, other.minX), y: y), to: CGPoint(x: max(held.maxX, other.maxX), y: y)))
			}
		}
		return (CGSize(width: by.width + dx, height: by.height + dy), lines)
	}

	func pull(_ ids: [Int], _ rest: [Int: CGRect]) -> some Gesture {
		DragGesture(minimumDistance: 3, coordinateSpace: .named("board")).onChanged { drag in
			held = ids
			(pulled, guides) = snap(ids, rest, CGSize(width: drag.translation.width / lens.unit, height: drag.translation.height / lens.unit))
		}.onEnded { drag in
			let by = land(ids, rest, snap(ids, rest, CGSize(width: drag.translation.width / lens.unit, height: drag.translation.height / lens.unit)).0)
			guides = []
			for id in ids {
				guard let spot = rest[id] else { continue }
				studio.place(id, CGPoint(x: spot.minX + by.width, y: spot.minY + by.height))
			}
			held = []
			pulled = .zero
		}
	}

	@ViewBuilder func banner(_ group: Design.Group, _ tile: Tile, _ rest: [Int: CGRect], _ lit: Bool) -> some View {
		let head = tile.head
		let size = min(13, max(9, head.height * 0.65))
		let states = group.screens.count - 1
		if studio.naming == "head \(group.number)" {
			TextField("name", text: $title).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).frame(width: max(170, head.width - 2))
				.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.lift))
				.focused($typing)
				.onSubmit {
					let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
					studio.naming = ""
					if next != group.name { studio.change(["group", "rename", String(group.number), next]) }
				}
				.onExitCommand { studio.naming = "" }
				.onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } }
				.offset(x: head.minX - 5, y: head.minY - 2)
		} else if head.width >= 14 {
			HStack(alignment: .firstTextBaseline, spacing: 5) {
				Text("\(group.number)").font(.system(size: size, weight: .bold)).monospacedDigit().foregroundStyle(Ink.fg).fixedSize()
				if head.width >= 56 {
					Text(group.name).font(.system(size: size, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1)
				}
				if head.width >= 220, let tie = studio.tied[group.host] {
					Text(tie.name).font(.system(size: size - 1, design: .monospaced)).foregroundStyle(Ink.accent).lineLimit(1)
						.onTapGesture { model.jump(studio.root + "/" + tie.path, tie.line > 0 ? tie.line : nil) }
				}
				if head.width >= 130, states > 0 {
					Text(states == 1 ? "1 state" : "\(states) states").font(.system(size: size - 1)).foregroundStyle(Ink.dim).lineLimit(1)
				}
				if head.width >= 130, !group.tags.isEmpty {
					Legend.chips(group.tags, size - 2)
				}
			}
			.frame(width: head.width, height: head.height, alignment: .leading)
			.clipped()
			.contentShape(Rectangle())
			.cursor(tile.family.contains { held.contains($0) } ? .closedHand : .pointingHand)
			.onTapGesture(count: 2) {
				title = group.name
				studio.naming = "head \(group.number)"
			}
			.onTapGesture {
				if let shot = studio.shown.first(where: { $0.id == group.host }) { select(shot) }
			}
			.gesture(pull(tile.family, rest), including: lit ? .subviews : .all)
			.tip("Group \(group.number), \(group.name): drag moves the whole group, double click renames it")
			.contextMenu {
				Button("Rename") {
					title = group.name
					studio.naming = "head \(group.number)"
				}
				Button("Tags…") { label(Tagging(kind: .group, id: group.number)) }
				Button("Lay Out Again") { tile.family.forEach { studio.place($0, nil) } }
					.disabled(lit || !studio.shown.contains { tile.family.contains($0.id) && $0.place != nil })
			}
			.offset(x: head.minX, y: head.minY)
		}
	}

	func strokes(_ curves: [(join: Join, curve: Atlas.Curve)], _ lit: Bool, _ look: (Join) -> (tint: Color, strength: Double)) -> some View {
		let size = min(9, max(4, lens.unit * 0.12))
		let drawn = curves.map { (curve: $0.curve, look: look($0.join)) }
		return Canvas { context, _ in
			for one in drawn {
				let line = one.curve
				var path = Path()
				path.move(to: line.start)
				path.addCurve(to: line.end, control1: line.first, control2: line.second)
				context.stroke(path, with: .color(one.look.tint.opacity(one.look.strength * (lit ? 1 : 0.6))), lineWidth: lit ? 2 : 1.25)
				let angle = atan2(line.end.y - line.second.y, line.end.x - line.second.x)
				var tip = Path()
				tip.move(to: line.end)
				tip.addLine(to: CGPoint(x: line.end.x - size * cos(angle - 0.45), y: line.end.y - size * sin(angle - 0.45)))
				tip.addLine(to: CGPoint(x: line.end.x - size * cos(angle + 0.45), y: line.end.y - size * sin(angle + 0.45)))
				tip.closeSubpath()
				context.fill(tip, with: .color(one.look.tint.opacity(one.look.strength * (lit ? 1 : 0.75))))
			}
		}
		.allowsHitTesting(false)
	}

	func badges(_ id: Int, _ lit: [Design.Flow]) -> [(text: String, flow: Int)] {
		lit.isEmpty
			? studio.routes.filter { $0.mark == id }.map { (String($0.number), $0.number) }
			: lit.filter { $0.number > 0 }.compactMap { flow in flow.step(id).map { ("\(flow.number).\($0)", flow.number) } }
	}

	var lettering: CGFloat {
		min(10, max(7, lens.unit * 0.2))
	}

	func places(_ curves: [(join: Join, curve: Atlas.Curve)], _ screens: [CGRect]) -> [(join: Join, at: CGPoint)] {
		var taken: [CGRect] = []
		return curves.compactMap { one -> (join: Join, at: CGPoint)? in
			let size = CGSize(width: one.join.label.isEmpty ? 16 : CGFloat(one.join.label.count) * lettering * 0.6 + 10, height: lettering + 5)
			func box(_ t: CGFloat) -> CGRect {
				let at = one.curve.point(t)
				return CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height)
			}
			let steps: [CGFloat] = [0.5, 0.58, 0.42, 0.66, 0.34, 0.74, 0.26, 0.82, 0.18, 0.9, 0.1]
			guard let free = steps.first(where: { t in !screens.contains { $0.intersects(box(t)) } && !taken.contains { $0.intersects(box(t)) } }) else { return nil }
			taken.append(box(free))
			return (one.join, one.curve.point(free))
		}
	}

	func chip(_ join: Join, _ at: CGPoint, _ lit: Bool, _ look: (tint: Color, strength: Double), _ tinted: Bool) -> some View {
		Text(join.label.isEmpty ? "·" : join.label).font(.system(size: lit ? 10 : lettering)).foregroundStyle(Ink.fg).padding(.horizontal, lit ? 5 : 3).padding(.vertical, 1)
			.background(Capsule().fill(Ink.lift))
			.overlay(Capsule().strokeBorder(lit || tinted ? look.tint : Ink.line, lineWidth: 1))
			.opacity(look.strength)
			.fixedSize()
			.contentShape(Capsule())
			.cursor(studio.joins.contains(join) ? .pointingHand : .arrow)
			.onTapGesture {
				guard studio.joins.contains(join) else { return }
				chosen = join
				label = join.label
			}
			.tip(studio.joins.contains(join) ? "\(name(join.from)) to \(name(join.to)): click to relabel or remove" : "\(name(join.from)) to \(name(join.to)): " + (join.label == "uses" ? "built from it in the code" : "the code opens it at " + join.label))
			.position(at)
	}

	func editor(_ join: Join, _ at: CGPoint, _ size: CGSize) -> some View {
		HStack(spacing: 4) {
			TextField("label", text: $label).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 11)).frame(width: 140)
				.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
				.focused($typing)
				.onSubmit {
					studio.relabel(join.from, join.to, label)
					chosen = nil
				}
				.onExitCommand { chosen = nil }
				.onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } }
			Icon(name: "checkmark", size: 10, tip: "Keep the label") {
				studio.relabel(join.from, join.to, label)
				chosen = nil
			}
			Icon(name: "trash", size: 10, tip: "Remove the link from \(name(join.from)) to \(name(join.to))") {
				studio.join(join.from, join.to, true)
				chosen = nil
			}
			Icon(name: "xmark", size: 10, tip: "Close") { chosen = nil }
		}
		.padding(4)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.lift))
		.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
		.fixedSize()
		.position(x: min(max(at.x, 130), max(130, size.width - 130)), y: min(max(at.y, 16), max(16, size.height - 16)))
	}

	@ViewBuilder func caption(_ shot: Shot, _ spot: CGRect, _ word: String?, _ said: Said) -> some View {
		let room = Atlas.head * lens.unit
		let size = min(11, max(8, room * 0.65))
		if studio.naming == "screen \(shot.id)" {
			field(shot, max(170, spot.width))
		} else if room >= 9, spot.width >= 24 {
			let grouped = word != nil
			let shown = said.name ? "" : spot.width >= 130 ? shot.name : grouped ? word ?? "" : Design.base(shot.name)
			let text = Text(shown).font(.system(size: size, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(grouped ? .head : .tail)
				.onTapGesture(count: 2) { rename(shot) }
			let tie = said.tie ? nil : studio.tied[shot.id]
			let link = Text(tie?.name ?? "").font(.system(size: size - 1, design: .monospaced)).foregroundStyle(Ink.accent).lineLimit(1)
				.contentShape(Rectangle()).cursor(.pointingHand)
				.onTapGesture { if let tie { model.jump(studio.root + "/" + tie.path, tie.line > 0 ? tie.line : nil) } }
				.tip(tie.map { "Drawn by \($0.name) in \($0.path)" } ?? "")
			if room >= 28, spot.width >= 60 {
				VStack(alignment: .leading, spacing: 0) {
					if !shown.isEmpty { text }
					if tie != nil { link }
				}
			} else {
				HStack(spacing: 6) {
					if !shown.isEmpty { text }
					if tie != nil, spot.width >= 190 { link }
				}
			}
		}
	}

	func field(_ shot: Shot, _ width: CGFloat? = nil) -> some View {
		TextField("name", text: $title).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 11)).frame(width: width)
			.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.lift))
			.focused($typing)
			.onSubmit { keep(shot) }
			.onExitCommand { studio.naming = "" }
			.onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } }
	}

	func picture(_ shot: Shot, _ spot: CGRect, _ full: Bool = false) -> some View {
		Group {
			if shot.page.isEmpty {
				Plate(db: studio.store, id: shot.id, full: full, side: full ? 0 : min(960, Plate.side(shot, spot.width)), revision: shot.revision)
			} else if spot.width >= 90, let leaf = studio.leaf(shot, false) {
				Web(view: leaf)
			} else {
				Rectangle().fill(Ink.well).overlay(Image(systemName: "globe").font(.system(size: 11)).foregroundStyle(Ink.dim))
			}
		}
		.frame(width: spot.width, height: spot.height)
		.clipped()
	}

	func flag(_ pin: Pin) -> some View {
		HStack(spacing: 3) {
			Text(pin.title).font(.system(size: 9.5, weight: .bold)).monospacedDigit().foregroundStyle(Color.white).lineLimit(1)
				.padding(.horizontal, 4).background(Capsule().fill(Color.black.opacity(0.65))).overlay(Capsule().strokeBorder(pin.tint, lineWidth: 1.5)).fixedSize()
			if pin.after > 0 {
				Text("Compare").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.white).padding(.horizontal, 5).background(Capsule().fill(Ink.accent)).fixedSize()
					.contentShape(Capsule()).cursor(.pointingHand).onTapGesture { studio.against = pin.id }
			}
		}
		.tip(pin.told)
	}

	func comments(_ shot: Shot, _ spot: CGRect) -> some View {
		ZStack(alignment: .topLeading) {
			ForEach(shot.pins.filter { !$0.whole }) { pin in
				Rectangle().strokeBorder(pin.tint, lineWidth: pin.tool == "marker" ? 0 : 1.5)
					.background(pin.tool == "marker" ? Ink.warn.opacity(0.35) : pin.tint.opacity(0.1))
					.frame(width: max(6, pin.frame.width * spot.width), height: max(6, pin.frame.height * spot.height))
					.offset(x: pin.frame.minX * spot.width, y: pin.frame.minY * spot.height)
					.allowsHitTesting(false)
			}
			ForEach(shot.pins.filter { !$0.whole }) { pin in
				flag(pin).offset(x: pin.frame.minX * spot.width, y: pin.frame.minY * spot.height)
			}
			VStack(alignment: .trailing, spacing: 2) {
				ForEach(shot.pins.filter(\.whole).prefix(max(1, Int(spot.height / 20)))) { flag($0) }
			}
			.padding(2)
			.frame(width: spot.width, height: spot.height, alignment: .bottomTrailing)
		}
		.frame(width: spot.width, height: spot.height, alignment: .topLeading)
		.clipped()
	}

	func dashed(_ box: CGRect, _ spot: CGRect) -> some View {
		Rectangle().strokeBorder(Ink.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
			.frame(width: box.width * spot.width, height: box.height * spot.height)
			.offset(x: box.minX * spot.width, y: box.minY * spot.height)
			.allowsHitTesting(false)
	}

	func pencil(_ shot: Shot, _ spot: CGRect) -> some View {
		func drawn(_ drag: DragGesture.Value) -> CGRect {
			let a = CGPoint(x: min(max(drag.startLocation.x / spot.width, 0), 1), y: min(max(drag.startLocation.y / spot.height, 0), 1))
			let b = CGPoint(x: min(max(drag.location.x / spot.width, 0), 1), y: min(max(drag.location.y / spot.height, 0), 1))
			return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
		}
		return Color.clear.contentShape(Rectangle()).cursor(.crosshair)
			.highPriorityGesture(DragGesture(minimumDistance: 2).onChanged { drawing = drawn($0) }.onEnded { drag in
				let box = drawn(drag)
				drawing = nil
				if box.width > 0.005, box.height > 0.005 { write(shot, box) }
			})
	}

	func traced(_ shot: Shot, _ spot: CGRect) -> some View {
		ZStack(alignment: .topLeading) {
			if studio.boxing == shot.id { pencil(shot, spot) }
			if let box = studio.boxing == shot.id ? drawing : studio.writing?.image == shot.id ? studio.writing?.box : nil { dashed(box, spot) }
		}
	}

	@ViewBuilder func menu(_ shot: Shot) -> some View {
		Button("Open") { open(shot) }
		Button("Rename") { rename(shot) }
		Button("Comment on It") { write(shot, nil) }
		Button("Comment on a Box") { arm(shot) }
		ForEach(shot.pins.filter { $0.after > 0 }) { pin in
			Button("Compare Comment \(pin.n)") { studio.against = pin.id }
		}
		Button("Tags…") {
			select(shot)
			label(Tagging(kind: .screen, id: shot.id))
		}
		ForEach(studio.joins.filter { $0.from == shot.id }, id: \.to) { join in
			Button("Unlink from " + name(join.to)) { studio.join(join.from, join.to, true) }
		}
		if studio.mood?.kind == "screens" {
			Divider()
			Button("New Flow from Here") { studio.change(["flow", "add", Design.base(shot.name), String(shot.id)]) }
			Menu("Add to Flow") {
				ForEach(studio.routes, id: \.number) { flow in
					Button("\(flow.number)  \(flow.name)") { studio.change(["flow", "set", String(flow.number)] + (flow.steps + [shot.id]).map(String.init)) }
				}
			}
			ForEach(studio.routes.filter { $0.steps.contains(shot.id) }, id: \.number) { flow in
				Button("Remove from Flow \(flow.number)  \(flow.name)") {
					let rest = flow.steps.filter { $0 != shot.id }
					studio.change(rest.isEmpty ? ["flow", "drop", String(flow.number)] : ["flow", "set", String(flow.number)] + rest.map(String.init))
				}
			}
			Divider()
		}
		Button("Remove from the Board") { remove(shot) }
	}

	func node(_ shot: Shot, _ spot: CGRect, _ word: String?, _ spots: [Int: CGRect], _ current: Bool, _ lit: [Design.Flow], _ said: Said, _ ids: [Int], _ rest: [Int: CGRect]) -> some View {
		let head = lip(shot, spot, said)
		let pointed = over == shot.id || wire.map { $0.from != shot.id && spot.contains($0.to) } == true
		let handled = (current || over == shot.id || wire?.from == shot.id) && spot.width >= 24
		let numbered = badges(shot.id, lit)
		return VStack(alignment: .leading, spacing: 0) {
			if head > 0 {
				HStack(spacing: 3) {
					if !numbered.isEmpty, studio.naming != "screen \(shot.id)" {
						ForEach(numbered.prefix(max(1, Int(spot.width / 40))), id: \.flow) { badge in
							Text(badge.text).font(.system(size: min(10, max(8, head * 0.55)), weight: .bold)).monospacedDigit().foregroundStyle(Ink.slab)
								.padding(.horizontal, 3).background(Capsule().fill(Legend.tone(badge.flow))).fixedSize()
						}
					}
					caption(shot, spot, word, said)
				}
				.frame(width: studio.naming == "screen \(shot.id)" ? max(180, spot.width) : spot.width, height: head, alignment: .leading)
			}
			picture(shot, spot)
				.overlay(Rectangle().strokeBorder(current || pointed ? Ink.accent : Ink.line, lineWidth: current ? 2 : 1))
				.overlay(alignment: .topLeading) {
					if head == 0, !numbered.isEmpty, spot.width >= 16 {
						HStack(spacing: 2) {
							ForEach(numbered.prefix(max(1, Int(spot.width / 26))), id: \.flow) { badge in
								Text(badge.text).font(.system(size: min(11, max(8, spot.width * 0.11)), weight: .bold)).monospacedDigit().foregroundStyle(Ink.slab)
									.padding(.horizontal, 3).background(Capsule().fill(Legend.tone(badge.flow))).fixedSize()
							}
						}
						.padding(2)
						.allowsHitTesting(false)
					}
				}
				.overlay(alignment: .bottomTrailing) {
					if !shot.pins.isEmpty, spot.width >= 30, spot.width < 120 {
						Label("\(shot.pins.count)", systemImage: "pin").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.white)
							.padding(.horizontal, 4).background(Capsule().fill(Color.black.opacity(0.55))).padding(2)
					}
				}
				.overlay(alignment: .bottomLeading) {
					if !shot.tags.isEmpty, spot.width >= 60 {
						Legend.chips(shot.tags).padding(2)
							.frame(maxWidth: shot.pins.isEmpty ? spot.width : spot.width * 0.6, alignment: .leading).clipped()
							.allowsHitTesting(false)
					}
				}
				.overlay(alignment: .topLeading) {
					if !shot.pins.isEmpty, spot.width >= 120 { comments(shot, spot) }
				}
				.overlay(alignment: .topLeading) { traced(shot, spot) }
				.contentShape(Rectangle())
				.onHover { over = $0 ? shot.id : over == shot.id ? 0 : over }
				.onTapGesture(count: 2) { open(shot) }
				.onTapGesture { select(shot) }
				.gesture(pull(ids, rest), including: studio.narrowed ? .subviews : .all)
				.cursor(held.contains(shot.id) ? .closedHand : .pointingHand)
				.tip("\(shot.name)  \(shot.width)×\(shot.height)" + (studio.tied[shot.id].map { "\nDrawn by \($0.name)" } ?? "") + (shot.note.isEmpty ? "" : "\n" + shot.note) + shot.pins.map { "\n" + $0.told }.joined())
				.contextMenu { menu(shot) }
				.overlay(alignment: .trailing) {
					if handled {
						Circle().fill(Ink.accent).overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5)).frame(width: 12, height: 12)
							.padding(3).contentShape(Circle())
							.cursor(.crosshair)
							.gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("board")).onChanged { drag in
								wire = (shot.id, drag.location)
							}.onEnded { drag in
								if let found = spots.first(where: { $0.key != shot.id && $0.value.contains(drag.location) }) { studio.join(shot.id, found.key, false) }
								wire = nil
							})
							.tip("Drag to a screen to link \(shot.name) to it; click the link to label it")
					}
				}
		}
		.offset(x: spot.minX, y: spot.minY - head)
	}

	@ViewBuilder func actions(_ shot: Shot) -> some View {
		Icon(name: "text.bubble", size: 10, tip: "Comment on the whole of \(shot.name)") { write(shot, nil) }
		Icon(name: "rectangle.dashed", on: studio.boxing == shot.id, size: 10, tip: "Drag a box on \(shot.name) and comment on it") { arm(shot) }
		Icon(name: "tag", on: studio.tagging.map { $0.kind == .screen && $0.id == shot.id } == true, size: 10, tip: "Add or remove the tags of \(shot.name), in the input") {
			if studio.tagging.map({ $0.kind == .screen && $0.id == shot.id }) == true { studio.tagging = nil } else { label(Tagging(kind: .screen, id: shot.id)) }
		}
		Icon(name: "arrow.up.left.and.arrow.down.right", size: 10, tip: "Open \(shot.name) to select or highlight a spot") { open(shot) }
		Icon(name: "pencil", size: 10, tip: "Rename \(shot.name)") { rename(shot) }
		Icon(name: "trash", size: 10, tip: "Remove \(shot.name) from the board") { remove(shot) }
	}

	func aim(_ shot: Shot) {
		if studio.writing?.image != shot.id { studio.writing = Writing(image: shot.id, box: nil) }
	}

	func suggest(_ tags: [String], _ held: Bool, _ on: Tagging) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: 4) {
				ForEach(tags, id: \.self) { tag in
					Pill(title: held ? tag + "  ×" : "+ " + tag, on: held) {
						studio.tag(!held, tag, on)
						if !held { word = "" }
						wording = true
					}
					.tip(held ? "Remove the tag " + tag : "Add the tag " + tag)
				}
			}
		}
	}

	func token(_ icon: String, _ text: String, _ tip: String, _ drop: (() -> Void)?) -> some View {
		HStack(spacing: 3) {
			Image(systemName: icon).font(.system(size: 9))
			Text(text).font(.system(size: 11)).lineLimit(1)
			if let drop {
				Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Ink.dim)
					.contentShape(Rectangle()).cursor(.pointingHand).onTapGesture(perform: drop)
			}
		}
		.foregroundStyle(Ink.fg)
		.padding(.horizontal, 6).padding(.vertical, 2)
		.background(Capsule().fill(Ink.chosen))
		.overlay(Capsule().strokeBorder(Ink.accent.opacity(0.6), lineWidth: 1))
		.fixedSize()
		.tip(tip)
	}

	func dock(_ shot: Shot) -> some View {
		let box = studio.writing?.image == shot.id ? studio.writing?.box : nil
		let on = Tagging(kind: .screen, id: shot.id)
		let tagging = studio.tagging.map { $0.kind == .screen && $0.id == shot.id } == true
		let held = studio.tags(on)
		let wanted = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		let offered = studio.offered.filter { !held.contains($0) && (wanted.isEmpty || $0.contains(wanted)) }
		let task = tasked && studio.tasking
		return VStack(alignment: .leading, spacing: 4) {
			HStack(spacing: 6) {
				Image(systemName: tagging ? "tag" : box == nil ? "rectangle" : "rectangle.dashed").font(.system(size: 11)).foregroundStyle(Ink.accent)
				Text(Design.plain(shot.name)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
				Text(tagging ? "tags" : box == nil ? "whole screen" : "the box").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
				if tagging, !offered.isEmpty {
					Spacer(minLength: 8)
					ScrollView(.horizontal, showsIndicators: false) {
						HStack(spacing: 4) {
							ForEach(offered, id: \.self) { tag in
								Text("+ " + tag).font(.system(size: 11)).foregroundStyle(Ink.dim)
									.padding(.horizontal, 6).padding(.vertical, 1)
									.overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
									.contentShape(Capsule()).cursor(.pointingHand)
									.onTapGesture {
										studio.tag(true, tag, on)
										word = ""
										wording = true
									}
									.tip("Add the tag " + tag)
							}
						}
					}
					.frame(maxWidth: 320)
				}
			}
			HStack(spacing: 4) {
				if tagging {
					ForEach(held, id: \.self) { tag in
						token("tag", tag, "Remove the tag " + tag) { studio.tag(false, tag, on) }
					}
					TextField(text: $word, prompt: Text("Write a tag, return adds it").foregroundStyle(Ink.dim)) { Text("tag") }
						.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 13))
						.focused($wording)
						.onSubmit {
							if !wanted.isEmpty { studio.tag(true, wanted, on) }
							word = ""
							wording = true
						}
						.onExitCommand {
							word = ""
							studio.tagging = nil
						}
						.onAppear { wording = true }
				} else {
					if box != nil {
						token("rectangle.dashed", "box", "The comment goes on the box drawn on the screen; remove it to comment on the whole screen") { studio.writing = Writing(image: shot.id, box: nil) }
					}
					Draft(pulse: model.pulse, hint: box == nil ? "Comment on the screen, or drag a box on it first" : "Comment on the box", deep: 0)
				}
			}
			.padding(.leading, 4)
			.frame(minHeight: 24, alignment: .leading)
			HStack(spacing: 2) {
				Icon(name: "rectangle.dashed", on: studio.boxing == shot.id, size: 10, tip: "Drag a box on \(shot.name) and comment on it") { arm(shot) }
				Icon(name: "tag", on: tagging, size: 10, tip: tagging ? "Back to the comment, Escape" : "Tags of \(shot.name), written in the input") {
					if tagging { studio.tagging = nil } else { label(on) }
				}
				Icon(name: "checklist", on: task, size: 10, tip: studio.tasking ? (task ? "The comment is saved as a task an agent picks up; click to save it as a comment only" : "The comment is saved as a comment only; click to save it as a task an agent picks up") : "Tasks are off for this project: slyed project on tasks turns them on") { tasked.toggle() }
					.disabled(!studio.tasking || tagging)
				Spacer(minLength: 4)
				if !tagging {
					Icon(name: "paperplane", tip: "Ask the Claude Code session of this project about this screen, with the text") {
						aim(shot)
						model.askDesign()
					}
					.padding(.trailing, 4)
					SendDisc(tip: task ? "Save the comment on the screen as a task" : "Save the comment on the screen", enabled: true) {
						aim(shot)
						studio.pin(task)
					}
				}
			}
			.frame(height: 30)
		}
		.modifier(Composer(deep: 0))
		.frame(maxWidth: 620)
		.frame(maxWidth: .infinity)
	}


	func tools(_ shot: Shot) -> some View {
		HStack(spacing: 2) {
			actions(shot)
		}
		.padding(2)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.lift))
		.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
		.fixedSize()
	}

	func bar(_ shot: Shot, _ spot: CGRect) -> some View {
		let above = spot.minY - min(Atlas.head * lens.unit, 34) - (studio.clusters.isEmpty ? 0 : crown) - 14
		return tools(shot).position(x: max(spot.midX, side + 72), y: above > 12 ? above : spot.maxY + 14)
	}

	func writer(_ writing: Writing) -> some View {
		VStack(alignment: .leading, spacing: 4) {
			HStack(spacing: 4) {
				Text(Design.plain(name(writing.image)) + (writing.box == nil ? ", the whole screen" : ", the box")).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.middle)
				Spacer(minLength: 4)
				Icon(name: "xmark", size: 10, tip: "Discard the comment, Escape") { discard() }
			}
			Draft(pulse: model.pulse, hint: "Write the comment", deep: 0, now: true)
			if !studio.tasking {
				Text("Tasks are off for this project, so there is no AI comment").font(.system(size: 10)).foregroundStyle(Ink.warn)
			}
			HStack(spacing: 4) {
				Icon(name: "paperplane", tip: "Send the text to the Claude Code session of this project, with this screen") {
					model.askDesign()
					if model.pulse.draft.isEmpty { studio.writing = nil }
				}
				Spacer(minLength: 4)
				Pill(title: "Comment", on: false) { studio.pin(false) }.tip("Keep the comment on the screen, without a task")
				Pill(title: "AI Comment", on: studio.tasking) { studio.pin(true) }.tip(studio.tasking ? "Keep the comment and store it as a task" : "Tasks are off for this project: slyed project on tasks turns them on")
			}
		}
		.modifier(Composer(deep: 0))
	}

	func floating<Content: View>(_ anchor: CGRect, _ size: CGSize, @ViewBuilder _ content: () -> Content) -> some View {
		let wide = min(320, max(220, size.width * 0.3))
		let below = anchor.maxY + 8
		let top = below + tall <= size.height - 8 ? below : anchor.minY - tall - 8
		return content()
			.frame(width: wide)
			.fixedSize(horizontal: false, vertical: true)
			.background(GeometryReader { box in
				Color.clear.onAppear { tall = box.size.height }.onChange(of: box.size.height) { _, now in tall = now }
			})
			.offset(x: min(max(anchor.minX, side + 8), max(side + 8, size.width - wide - 8)), y: min(max(top, 8), max(8, size.height - tall - 8)))
	}

	func written(_ writing: Writing, _ spot: CGRect, _ size: CGSize) -> some View {
		let box = writing.box ?? CGRect(x: 0, y: 0, width: 1, height: 1)
		return floating(CGRect(x: spot.minX + box.minX * spot.width, y: spot.minY + box.minY * spot.height, width: box.width * spot.width, height: box.height * spot.height), size) { writer(writing) }
			.id(writing.image)
	}

	func vacant(_ size: CGSize) -> some View {
		Text(studio.boards.contains { $0.kind == "screens" } ? "Nothing on this panel. Drop images or html files here, or let an agent run slyed design shot." : "No wireframe yet. Make one from the panel menu, or let an agent run slyed design shot.")
			.font(.system(size: 12)).foregroundStyle(Ink.dim).multilineTextAlignment(.center).padding(.horizontal, 20)
			.frame(width: size.width, height: size.height).allowsHitTesting(false)
	}

	func wheeled(_ event: NSEvent) -> NSEvent? {
		guard !reading, let at = lens.pointer else { return event }
		if event.type == .magnify {
			lens.zoom(lens.unit * (1 + event.magnification), at)
		} else if event.modifierFlags.intersection([.command, .control]).isEmpty {
			let step: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
			lens.slide(CGSize(width: event.scrollingDeltaX * step, height: event.scrollingDeltaY * step))
		} else {
			lens.zoom(lens.unit * (1 + event.scrollingDeltaY * 0.01), at)
		}
		return nil
	}

	func board(_ size: CGSize) -> some View {
		let made = scene()
		let shots = made.shots
		let selected = studio.at >= 0 && studio.at < studio.shown.count ? studio.shown[studio.at].id : 0
		let sheet = made.sheet
		let world = made.world
		let spots = world.mapValues { lens.screen($0) }
		let window = CGRect(origin: .zero, size: size).insetBy(dx: -160, dy: -160)
		let active = Set([selected, over, wire?.from ?? 0]).subtracting([0])
		let moved = strayed(sheet, world)
		let chart = studio.chart
		let found = studio.found(chart)
		let seeking = Design.matcher(studio.query) != nil
		let sought = chart.flows.filter { found.flows.contains($0.number) }
		let hot: Set<Int>? = seeking ? Set(found.screens + found.actions.flatMap { [$0.from, $0.to] } + sought.flatMap(\.screens) + chart.groups.filter { found.groups.contains($0.number) }.flatMap(\.screens)) : nil
		let warm = Set((found.actions + sought.flatMap { Design.along($0, chart) }).map { Join(from: $0.from, to: $0.to, label: $0.label) })
		let stated = Set(zip(chart.hops, Design.states(chart.names, chart.hops)).filter(\.1).map { Join(from: $0.0.from, to: $0.0.to, label: $0.0.label) })
		let present = Set(shots.map(\.id))
		var plain: [Join] = []
		var states: [Join] = []
		for join in made.joins {
			guard present.contains(join.from), present.contains(join.to) else { continue }
			if !stated.contains(join) {
				plain.append(join)
			} else if active.contains(join.to) || moved.contains(join.from) || moved.contains(join.to) || chosen == join {
				states.append(join)
			}
		}
		let drawnByHand = Set(studio.joins)
		// What a screen is built from is drawn quiet beside the links that lead from it to another screen.
		func look(_ join: Join) -> (tint: Color, strength: Double) {
			let built = join.label == "uses" && !drawnByHand.contains(join)
			return (made.tints[join].map(Legend.tone) ?? (built ? Ink.dim : Ink.accent), seeking && !warm.contains(join) ? 0.15 : built ? 0.5 : 1)
		}
		let lines = Atlas.curves(plain, spots) + Atlas.curves(states, spots)
		let lit = lines.filter { active.contains($0.join.from) || active.contains($0.join.to) || chosen == $0.join }
		let seen = lines.filter { window.intersects(CGRect(x: min($0.curve.start.x, $0.curve.end.x), y: min($0.curve.start.y, $0.curve.end.y), width: abs($0.curve.end.x - $0.curve.start.x) + 1, height: abs($0.curve.end.y - $0.curve.start.y) + 1)) }
		let tiles = tiles(sheet, shots, spots).filter { tile in window.intersects(tile.frame) || tile.family.contains { held.contains($0) } }
		let headed = tiles.compactMap { tile in tile.group.map { (group: $0, tile: tile) } }
		let titles = Dictionary(headed.compactMap { one in shots.first { $0.id == one.tile.family.first }.map { ($0.id, said($0, one.group, one.tile.head.width)) } }, uniquingKeysWith: { first, _ in first })
		let families = Dictionary(sheet.families.compactMap { family in family.first.map { ($0, family) } }, uniquingKeysWith: { first, _ in first })
		let marks = studio.labels && (lens.unit >= 24 || made.narrowed && lens.unit >= 12) ? places(lit + seen.filter { one in !lit.contains { $0.join == one.join } }, Array(spots.values) + headed.map { CGRect(x: $0.tile.head.minX, y: $0.tile.head.minY, width: min($0.tile.head.width, 180), height: $0.tile.head.height) }) : []
		return ZStack(alignment: .topLeading) {
			Rectangle().fill(Color.clear).contentShape(Rectangle()).cursor(from == nil ? .openHand : .closedHand)
				.gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("board")).onChanged { drag in
					let start = from ?? lens.pan
					from = start
					lens.pan = CGSize(width: start.width + drag.translation.width, height: start.height + drag.translation.height)
					lens.moved = true
				}.onEnded { _ in from = nil })
				.onTapGesture {
					studio.at = -1
					chosen = nil
					studio.unname("screen ", "head ")
					studio.boxing = 0
				}
			strokes(seen.filter { one in !lit.contains { $0.join == one.join } }, false, look)
			ForEach(shots) { shot in
				if let spot = spots[shot.id], window.intersects(spot) || held.contains(shot.id) || shot.id == wire?.from {
					node(shot, spot, sheet.words[shot.id], spots, shot.id == selected, made.lit, titles[shot.id] ?? (false, false), families[shot.id] ?? [shot.id], made.rest)
						.opacity(hot?.contains(shot.id) == false ? 0.2 : 1)
				}
			}
			ForEach(headed, id: \.group.number) { one in
				banner(one.group, one.tile, made.rest, made.narrowed)
					.opacity(hot.map { found in one.group.screens.contains { found.contains($0) } } == false ? 0.3 : 1)
			}
			strokes(lit, true, look)
			if !guides.isEmpty {
				Canvas { context, _ in
					var path = Path()
					for guide in guides {
						path.move(to: CGPoint(x: guide.from.x * lens.unit + lens.pan.width, y: guide.from.y * lens.unit + lens.pan.height))
						path.addLine(to: CGPoint(x: guide.to.x * lens.unit + lens.pan.width, y: guide.to.y * lens.unit + lens.pan.height))
					}
					context.stroke(path, with: .color(Color(nsColor: Sheet.tone(0xf24822))), lineWidth: 1)
				}
				.allowsHitTesting(false)
			}
			if let wire, let spot = spots[wire.from] {
				Canvas { context, _ in
					let line = Atlas.curve(CGPoint(x: spot.maxX, y: spot.midY), .right, wire.to, .left)
					var path = Path()
					path.move(to: line.start)
					path.addCurve(to: line.end, control1: line.first, control2: line.second)
					context.stroke(path, with: .color(Ink.accent), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
				}
				.allowsHitTesting(false)
			}
			ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
				if window.contains(mark.at) {
					chip(mark.join, mark.at, lit.contains { $0.join == mark.join }, look(mark.join), made.tints[mark.join] != nil)
				}
			}
			if let shot = shots.first(where: { $0.id == selected }), let spot = spots[shot.id], held.isEmpty, wire == nil, !studio.naming.hasPrefix("screen "), chosen == nil, studio.writing == nil, studio.tagging == nil {
				bar(shot, spot)
			}
			if let chosen, let line = lines.first(where: { $0.join == chosen }) {
				editor(chosen, marks.first { $0.join == chosen }?.at ?? line.curve.point(0.5), size)
			}
			if let writing = studio.writing, let spot = spots[writing.image] {
				written(writing, spot, size)
			}
			if let on = studio.tagging, !on.listed, let anchor = on.kind == .screen ? spots[on.id] : headed.first(where: { $0.group.number == on.id })?.tile.head {
				floating(anchor, size) { Tagger(studio: studio, on: on) }
					.id("\(on.kind) \(on.id)")
			}
			if shots.isEmpty { vacant(size) }
		}
		.frame(width: size.width, height: size.height, alignment: .topLeading)
		.coordinateSpace(name: "board")
		.clipped()
		.contentShape(Rectangle())
		.onContinuousHover { phase in
			if case .active(let at) = phase { lens.pointer = at } else { lens.pointer = nil }
		}
		.onAppear {
			lens.stage = size
			if lens.framed != key { fit(world) }
		}
		.onChange(of: size) { _, now in
			lens.stage = now
			if !lens.moved { fit(world) }
		}
		.onChange(of: key) { _, _ in if lens.framed != key { fit(world) } }
		.onChange(of: studio.folded) { _, _ in if !lens.moved { fit(world) } }
		.onChange(of: lens.wanted) { _, _ in fit(world) }
		.onChange(of: lens.aimed) { _, _ in
			guard let spot = world[selected] else { return fit(world) }
			lens.show(bounds([spot]), side)
		}
		.onChange(of: chosen) { _, now in studio.linking = now != nil }
		.onChange(of: studio.linking) { _, on in if !on { chosen = nil } }
	}

	func heading(_ shot: Shot) -> some View {
		let group = studio.clusters.first { $0.screens.contains(shot.id) }
		let flows = studio.routes.filter { $0.screens.contains(shot.id) }
		return VStack(alignment: .leading, spacing: 4) {
			HStack(spacing: 8) {
				HStack(spacing: 8) {
					if shot.number > 0 {
						Text("\(shot.number)").font(.system(size: 14, weight: .bold)).monospacedDigit().foregroundStyle(Ink.accent)
					}
					if studio.naming == "screen \(shot.id)" {
						TextField("", text: $title).textFieldStyle(.plain).cursor(.iBeam)
							.font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.fg)
							.fixedSize()
							.focused($typing)
							.onSubmit { keep(shot) }
							.onExitCommand { studio.naming = "" }
							.onChange(of: typing) { _, on in if !on, studio.naming == "screen \(shot.id)" { keep(shot) } }
							.onAppear {
								DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
									typing = true
									DispatchQueue.main.async {
										guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { return }
										editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
									}
								}
							}
					} else {
						Text(shot.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
							.contentShape(Rectangle()).cursor(.iBeam)
							.onTapGesture { rename(shot) }
							.tip("Click to rename")
					}
					Icon(name: "trash", size: 11, tip: "Remove \(shot.name) from the board") { remove(shot) }
						.opacity(titling && studio.naming != "screen \(shot.id)" ? 1 : 0)
						.allowsHitTesting(titling && studio.naming != "screen \(shot.id)")
				}
				.onHover { titling = $0 }
				Spacer(minLength: 8)
			}
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 6) {
					if let group {
						Text("\(group.number)  \(group.name)").font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1)
					}
					ForEach(flows, id: \.number) { flow in
						Text("\(flow.number)  \(flow.name)").font(.system(size: 11, weight: .bold)).monospacedDigit().foregroundStyle(Ink.slab).lineLimit(1)
							.padding(.horizontal, 5).background(Capsule().fill(Legend.tone(flow.number)))
					}
					Legend.chips(shot.tags, 11)
				}
			}
		}
	}

	func stage(_ shot: Shot) -> some View {
		GeometryReader { box in
			let ratio = CGFloat(max(shot.width, 1)) / CGFloat(max(shot.height, 1))
			let wide = min(box.size.width, box.size.height * ratio)
			let spot = CGRect(x: (box.size.width - wide) / 2, y: (box.size.height - wide / ratio) / 2, width: wide, height: wide / ratio)
			ZStack(alignment: .topLeading) {
				Color.clear.contentShape(Rectangle())
					.onTapGesture {
						studio.boxing = 0
						studio.unname("screen ")
					}
				picture(shot, spot, true)
					.overlay(Rectangle().strokeBorder(Ink.line, lineWidth: 1))
					.overlay(alignment: .topLeading) { comments(shot, spot) }
					.overlay(alignment: .topLeading) { traced(shot, spot) }
					.contentShape(Rectangle())
					.onTapGesture(count: 2) { open(shot) }
					.contextMenu { menu(shot) }
					.id(shot.id)
					.offset(x: spot.minX, y: spot.minY)
			}
		}
	}

	func arrow(_ symbol: String, _ tip: String, _ by: Int, _ count: Int) -> some View {
		let reached = !(0..<count).contains(studio.at + by)
		return Icon(name: symbol, size: 16, tip: tip) { studio.go(by) }
			.disabled(reached).opacity(reached ? 0.3 : 1)
	}

	func gallery(_ size: CGSize) -> some View {
		let deck = studio.deck
		return ZStack {
			if deck.indices.contains(studio.at) {
				let shot = deck[studio.at]
				VStack(alignment: .leading, spacing: 8) {
					heading(shot)
					HStack(spacing: 8) {
						arrow("chevron.left", "Previous screen, ←", -1, deck.count)
						stage(shot)
						arrow("chevron.right", "Next screen, →", 1, deck.count)
					}
					dock(shot)
				}
			} else {
				vacant(size)
			}
		}
		.frame(width: size.width, height: size.height)
	}

	var plan: some View {
		GeometryReader { box in
			ZStack(alignment: .topLeading) {
				board(box.size)
				if side > 0 {
					Legend(studio: studio, chart: studio.chart, selected: studio.at >= 0 && studio.at < studio.shown.count ? studio.shown[studio.at].id : 0, show: reveal, link: point)
						.onHover { reading = $0 }
				}
			}
			.overlay(alignment: .bottomTrailing) { Magnifier(lens: lens).padding(12) }
		}
		.onAppear { wheel = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { wheeled($0) } }
		.onDisappear {
			wheel.map(NSEvent.removeMonitor)
			wheel = nil
			lens.pointer = nil
		}
	}

	var body: some View {
		Group {
			if studio.part == "gallery" {
				GeometryReader { gallery($0.size) }
			} else {
				plan
			}
		}
		.onDrop(of: [.fileURL, .url, .image], isTargeted: nil) { providers in
			studio.drop(providers)
			return true
		}
	}
}
