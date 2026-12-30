import AppKit
import Core
import SwiftUI
import Chrome

struct Flow: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio
	@ObservedObject var lens: Lens
	var dock: CGFloat = 0
	@State private var held = 0
	@State private var pulled = CGSize.zero
	@State private var from: CGSize?
	@State private var over = 0
	@State private var wire: (from: Int, to: CGPoint)?
	@State private var chosen: Join?
	@State private var label = ""
	@State private var renaming = 0
	@State private var title = ""
	@State private var wheel: Any?
	@State private var reading = false
	@State private var heading = 0
	@FocusState private var typing: Bool

	struct Drawn {
		let shots: [Shot]
		let joins: [Join]
		let lit: [Design.Flow]
		let tints: [Join: Int]
		let sheet: Atlas.Sheet
		let world: [Int: CGRect]
	}

	var key: String {
		"\(studio.root)#\(studio.board)#\(studio.filter)#\(studio.shown.isEmpty)#\(studio.lit.sorted())"
	}

	var side: CGFloat {
		studio.clusters.isEmpty && studio.routes.isEmpty ? 0 : studio.folded ? 40 : Legend.width + 8
	}

	func scene() -> Drawn {
		let lit = studio.isolated
		var shots = studio.shown
		var joins = studio.joins
		var tints: [Join: Int] = [:]
		if !lit.isEmpty {
			let chart = studio.chart
			let held = Set(lit.flatMap(\.screens))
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
		}
		let sheet = Atlas.lay(shots, joins, studio.clusters)
		return Drawn(shots: shots, joins: joins, lit: lit, tints: tints, sheet: sheet, world: world(shots, sheet))
	}

	func world(_ shots: [Shot], _ sheet: Atlas.Sheet) -> [Int: CGRect] {
		var out: [Int: CGRect] = [:]
		for shot in shots {
			guard var spot = sheet.spots[shot.id] else { continue }
			if let place = shot.place { spot.origin = place }
			if shot.id == held { spot = spot.offsetBy(dx: pulled.width, dy: pulled.height) }
			out[shot.id] = spot
		}
		return out
	}

	func fit(_ spots: [Int: CGRect]) {
		guard !spots.isEmpty, lens.stage.width > 0 else { return }
		lens.show(bounds(Array(spots.values)), dock, side)
		lens.framed = key
	}

	func bounds(_ spots: [CGRect]) -> CGRect {
		let top = Atlas.head + (studio.clusters.isEmpty ? 0 : Atlas.crown)
		return spots.reduce(CGRect.null) { $0.union(CGRect(x: $1.minX, y: $1.minY - top, width: $1.width, height: $1.height + top)) }
	}

	func reveal(_ ids: [Int], _ picked: Int) {
		if !ids.allSatisfy({ id in studio.shown.contains { $0.id == id } }) { studio.filter = "" }
		var made = scene()
		if !studio.lit.isEmpty, !ids.allSatisfy({ made.world[$0] != nil }) {
			studio.lit = []
			made = scene()
		}
		studio.at = studio.shown.firstIndex { $0.id == picked } ?? -1
		chosen = nil
		renaming = 0
		let spots = ids.compactMap { made.world[$0] }
		guard !spots.isEmpty, lens.stage.width > 0 else { return }
		lens.centre(bounds(spots), dock, side)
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
		studio.at = studio.shown.firstIndex { $0.id == shot.id } ?? -1
		chosen = nil
		if renaming != shot.id { renaming = 0 }
	}

	func open(_ shot: Shot) {
		select(shot)
		studio.opened = shot.id
		studio.region = nil
	}

	func rename(_ shot: Shot) {
		select(shot)
		title = shot.name
		renaming = shot.id
	}

	func keep(_ shot: Shot) {
		let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
		renaming = 0
		if !next.isEmpty, next != shot.name { studio.rename(shot.id, next) }
	}

	func remove(_ shot: Shot) {
		studio.picked = [shot.id]
		studio.remove()
	}

	func tiles(_ sheet: Atlas.Sheet, _ shots: [Shot], _ spots: [Int: CGRect]) -> [(group: Design.Group?, frame: CGRect)] {
		let moved = Set(shots.filter { $0.place != nil || $0.id == held }.map(\.id))
		let room = Atlas.head * lens.unit
		let crown = Atlas.crown * lens.unit
		let pad = 0.06 * lens.unit
		let grouped = Dictionary(studio.clusters.flatMap { group in group.screens.map { ($0, group) } }, uniquingKeysWith: { first, _ in first })
		return sheet.families.compactMap { family in
			guard let host = family.first else { return nil }
			let inside = moved.contains(host) ? [host] : family.filter { !moved.contains($0) }
			let group = grouped[host]
			let boxes = inside.compactMap { spots[$0] }.map { CGRect(x: $0.minX, y: $0.minY - room, width: $0.width, height: $0.height + room) }
			guard !boxes.isEmpty, group != nil || boxes.count > 1 else { return nil }
			var frame = boxes.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -pad, dy: -pad)
			if group != nil {
				frame.origin.y -= crown
				frame.size.height += crown
			}
			return (group, frame)
		}
	}

	func frames(_ tiles: [(group: Design.Group?, frame: CGRect)]) -> some View {
		ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
			RoundedRectangle(cornerRadius: Ink.card).fill(Ink.tile)
				.overlay(RoundedRectangle(cornerRadius: Ink.card).strokeBorder(Ink.line, lineWidth: 1))
				.frame(width: tile.frame.width, height: tile.frame.height)
				.offset(x: tile.frame.minX, y: tile.frame.minY)
				.allowsHitTesting(false)
		}
	}

	@ViewBuilder func banner(_ group: Design.Group, _ frame: CGRect) -> some View {
		let tall = Atlas.crown * lens.unit
		let size = min(13, max(9, tall * 0.55))
		let states = group.screens.count - 1
		if heading == group.number {
			TextField("name", text: $title).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).frame(width: max(170, frame.width - 12))
				.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.lift))
				.focused($typing)
				.onSubmit {
					let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
					heading = 0
					if next != group.name { studio.change(["group", "rename", String(group.number), next]) }
				}
				.onExitCommand { heading = 0 }
				.onAppear { typing = true }
				.offset(x: frame.minX + 2, y: frame.minY + 2)
		} else if frame.width >= 14 {
			HStack(alignment: .firstTextBaseline, spacing: 5) {
				Text("\(group.number)").font(.system(size: size, weight: .bold)).monospacedDigit().foregroundStyle(Ink.fg).fixedSize()
				if frame.width >= 56 {
					Text(group.name).font(.system(size: size, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1)
				}
				if frame.width >= 220, let tie = studio.tied[group.host] {
					Text(tie.name).font(.system(size: size - 1, design: .monospaced)).foregroundStyle(Ink.accent).lineLimit(1)
				}
				if frame.width >= 130, states > 0 {
					Text(states == 1 ? "1 state" : "\(states) states").font(.system(size: size - 1)).foregroundStyle(Ink.dim).lineLimit(1)
				}
			}
			.frame(width: max(8, frame.width - 10), height: max(13, tall), alignment: .leading)
			.clipped()
			.contentShape(Rectangle())
			.cursor(.pointingHand)
			.onTapGesture(count: 2) {
				title = group.name
				heading = group.number
			}
			.onTapGesture {
				if let shot = studio.shown.first(where: { $0.id == group.host }) { select(shot) }
			}
			.tip("Group \(group.number), \(group.name): double click renames it")
			.offset(x: frame.minX + 5, y: frame.minY + 1)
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
		return curves.map { one in
			let size = CGSize(width: one.join.label.isEmpty ? 16 : CGFloat(one.join.label.count) * lettering * 0.6 + 10, height: lettering + 5)
			func box(_ t: CGFloat) -> CGRect {
				let at = one.curve.point(t)
				return CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height)
			}
			let steps: [CGFloat] = [0.5, 0.62, 0.38, 0.74, 0.26, 0.86, 0.14]
			let free = steps.first { t in !screens.contains { $0.intersects(box(t)) } && !taken.contains { $0.intersects(box(t)) } } ?? steps.first { t in !taken.contains { $0.intersects(box(t)) } } ?? 0.5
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
			.cursor(.pointingHand)
			.onTapGesture {
				chosen = join
				label = join.label
			}
			.tip("\(name(join.from)) to \(name(join.to)): click to relabel or remove")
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
				.onAppear { typing = true }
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

	@ViewBuilder func caption(_ shot: Shot, _ spot: CGRect, _ word: String?, _ titled: String?) -> some View {
		let room = Atlas.head * lens.unit
		let size = min(11, max(8, room * 0.65))
		if renaming == shot.id {
			TextField("name", text: $title).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 11)).frame(width: max(170, spot.width))
				.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.lift))
				.focused($typing)
				.onSubmit { keep(shot) }
				.onExitCommand { renaming = 0 }
				.onAppear { typing = true }
		} else if room >= 9, spot.width >= 24 {
			let grouped = word != nil && shot.place == nil
			let short = spot.width < 130
			let brief = grouped ? word ?? "" : Design.base(shot.name)
			let shown = !short ? shot.name : !grouped && brief == titled ? "" : brief
			let text = Text(shown).font(.system(size: size, weight: .semibold)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(grouped ? .head : .tail)
				.onTapGesture(count: 2) { rename(shot) }
			let tie = studio.tied[shot.id]
			let link = Text(tie?.name ?? "").font(.system(size: size - 1, design: .monospaced)).foregroundStyle(Ink.accent).lineLimit(1)
				.contentShape(Rectangle()).cursor(.pointingHand)
				.onTapGesture { if let tie { model.jump(studio.root + "/" + tie.path, tie.line > 0 ? tie.line : nil) } }
				.tip(tie.map { "Drawn by \($0.name) in \($0.path)" } ?? "")
			if room >= 28, spot.width >= 60 {
				VStack(alignment: .leading, spacing: 0) {
					text
					if tie != nil { link }
				}
			} else {
				HStack(spacing: 6) {
					text
					if tie != nil, spot.width >= 190 { link }
				}
			}
		}
	}

	func picture(_ shot: Shot, _ spot: CGRect) -> some View {
		Group {
			if shot.page.isEmpty {
				Plate(db: studio.store, id: shot.id, side: min(960, Plate.side(shot, spot.width)))
			} else if spot.width >= 90, let leaf = studio.leaf(shot, false) {
				Web(view: leaf)
			} else {
				Rectangle().fill(Ink.well).overlay(Image(systemName: "globe").font(.system(size: 11)).foregroundStyle(Ink.dim))
			}
		}
		.frame(width: spot.width, height: spot.height)
		.clipped()
	}

	func node(_ shot: Shot, _ spot: CGRect, _ word: String?, _ spots: [Int: CGRect], _ current: Bool, _ lit: [Design.Flow], _ titled: String?) -> some View {
		let room = Atlas.head * lens.unit
		let head = renaming == shot.id ? max(24, min(room, 34)) : room >= 9 ? max(11, min(room, 34)) : 0
		let pointed = over == shot.id || wire.map { $0.from != shot.id && spot.contains($0.to) } == true
		let handled = (current || over == shot.id || wire?.from == shot.id) && spot.width >= 24
		let numbered = badges(shot.id, lit)
		return VStack(alignment: .leading, spacing: 0) {
			if head > 0 {
				caption(shot, spot, word, titled).frame(width: renaming == shot.id ? max(180, spot.width) : spot.width, height: head, alignment: .leading)
			}
			picture(shot, spot)
				.overlay(Rectangle().strokeBorder(current || pointed ? Ink.accent : Ink.line, lineWidth: current ? 2 : 1))
				.overlay(alignment: .topLeading) {
					if !numbered.isEmpty, spot.width >= 16 {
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
					if !shot.pins.isEmpty, spot.width >= 30 {
						Label("\(shot.pins.count)", systemImage: "pin").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.white)
							.padding(.horizontal, 4).background(Capsule().fill(Color.black.opacity(0.55))).padding(2)
					}
				}
				.contentShape(Rectangle())
				.onHover { over = $0 ? shot.id : over == shot.id ? 0 : over }
				.onTapGesture(count: 2) { open(shot) }
				.onTapGesture { select(shot) }
				.gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("board")).onChanged { drag in
					held = shot.id
					pulled = CGSize(width: drag.translation.width / lens.unit, height: drag.translation.height / lens.unit)
				}.onEnded { drag in
					let at = shot.place ?? CGPoint(x: (spot.minX - lens.pan.width) / lens.unit - pulled.width, y: (spot.minY - lens.pan.height) / lens.unit - pulled.height)
					studio.place(shot.id, CGPoint(x: at.x + drag.translation.width / lens.unit, y: at.y + drag.translation.height / lens.unit))
					held = 0
					pulled = .zero
				}, including: lit.isEmpty ? .all : .subviews)
				.cursor(held == shot.id ? .closedHand : .pointingHand)
				.tip("\(shot.name)  \(shot.width)×\(shot.height)" + (studio.tied[shot.id].map { "\nDrawn by \($0.name)" } ?? "") + (shot.note.isEmpty ? "" : "\n" + shot.note))
				.contextMenu {
					Button("Open") { open(shot) }
					Button("Rename") { rename(shot) }
					Button("Comment on It") { select(shot) }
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
							.tip("Drag to a screen to link \(shot.name) to it; the field below is the label")
					}
				}
		}
		.offset(x: spot.minX, y: spot.minY - head)
	}

	func bar(_ shot: Shot, _ spot: CGRect) -> some View {
		let above = spot.minY - min(Atlas.head * lens.unit, 34) - (studio.clusters.isEmpty ? 0 : max(13, Atlas.crown * lens.unit)) - 14
		return HStack(spacing: 2) {
			Icon(name: "arrow.up.left.and.arrow.down.right", size: 10, tip: "Open \(shot.name) to select or highlight a spot") { open(shot) }
			Icon(name: "pencil", size: 10, tip: "Rename \(shot.name)") { rename(shot) }
			Icon(name: "trash", size: 10, tip: "Remove \(shot.name) from the board") { remove(shot) }
		}
		.padding(2)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.lift))
		.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
		.fixedSize()
		.position(x: spot.midX, y: above > 12 ? above : spot.maxY + 14)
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
		let moved = Set(shots.filter { $0.place != nil || $0.id == held }.map(\.id))
		let chart = studio.chart
		let found = Design.find(studio.query, chart)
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
		func look(_ join: Join) -> (tint: Color, strength: Double) {
			(made.tints[join].map(Legend.tone) ?? Ink.accent, seeking && !warm.contains(join) ? 0.15 : 1)
		}
		let lines = Atlas.curves(plain, spots) + Atlas.curves(states, spots)
		let lit = lines.filter { active.contains($0.join.from) || active.contains($0.join.to) || chosen == $0.join }
		let seen = lines.filter { window.intersects(CGRect(x: min($0.curve.start.x, $0.curve.end.x), y: min($0.curve.start.y, $0.curve.end.y), width: abs($0.curve.end.x - $0.curve.start.x) + 1, height: abs($0.curve.end.y - $0.curve.start.y) + 1)) }
		let tiles = tiles(sheet, shots, spots).filter { window.intersects($0.frame) }
		let titles = Dictionary(tiles.filter { $0.frame.width >= 56 }.compactMap { tile in tile.group.map { ($0.host, $0.name) } }, uniquingKeysWith: { first, _ in first })
		let marks = lens.unit >= 24 || !made.lit.isEmpty && lens.unit >= 12 ? places(lit + seen.filter { one in !lit.contains { $0.join == one.join } }, Array(spots.values) + tiles.filter { $0.group != nil }.map { CGRect(x: $0.frame.minX, y: $0.frame.minY, width: min($0.frame.width, 180), height: max(14, Atlas.crown * lens.unit)) }) : []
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
					renaming = 0
					heading = 0
				}
			frames(tiles)
			strokes(seen.filter { one in !lit.contains { $0.join == one.join } }, false, look)
			ForEach(shots) { shot in
				if let spot = spots[shot.id], window.intersects(spot) || shot.id == held || shot.id == wire?.from {
					node(shot, spot, sheet.words[shot.id], spots, shot.id == selected, made.lit, titles[shot.id])
						.opacity(hot?.contains(shot.id) == false ? 0.2 : 1)
				}
			}
			ForEach(tiles.compactMap { tile in tile.group.map { (group: $0, frame: tile.frame) } }, id: \.group.number) { tile in
				banner(tile.group, tile.frame)
					.opacity(hot.map { found in tile.group.screens.contains { found.contains($0) } } == false ? 0.3 : 1)
			}
			strokes(lit, true, look)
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
			if let shot = shots.first(where: { $0.id == selected }), let spot = spots[shot.id], held == 0, wire == nil, renaming == 0, chosen == nil {
				bar(shot, spot)
			}
			if let chosen, let line = lines.first(where: { $0.join == chosen }) {
				editor(chosen, marks.first { $0.join == chosen }?.at ?? line.curve.point(0.5), size)
			}
			if shots.isEmpty {
				Text(studio.boards.contains { $0.kind == "screens" } ? "Nothing on this panel. Drop images or html files here, or let an agent run slyed design shot." : "No wireframe yet. Make one from the panel menu, or let an agent run slyed design shot.")
					.font(.system(size: 12)).foregroundStyle(Ink.dim).multilineTextAlignment(.center).padding(.horizontal, 20)
					.frame(width: size.width, height: size.height).allowsHitTesting(false)
			}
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
		.onChange(of: dock) { was, _ in if was == 0, !lens.moved { fit(world) } }
		.onChange(of: lens.wanted) { _, _ in fit(world) }
	}

	var body: some View {
		GeometryReader { box in
			ZStack(alignment: .topLeading) {
				board(box.size)
				if side > 0 {
					Legend(studio: studio, chart: studio.chart, selected: studio.at >= 0 && studio.at < studio.shown.count ? studio.shown[studio.at].id : 0, show: reveal, link: point)
						.onHover { reading = $0 }
				}
			}
		}
		.onAppear { wheel = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { wheeled($0) } }
		.onDisappear {
			wheel.map(NSEvent.removeMonitor)
			wheel = nil
			lens.pointer = nil
		}
		.onDrop(of: [.fileURL, .url, .image], isTargeted: nil) { providers in
			studio.drop(providers)
			return true
		}
	}
}
