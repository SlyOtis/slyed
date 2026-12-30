import AppKit
import SwiftUI
import Chrome

struct Flow: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio
	@State private var held = 0
	@State private var pulled = CGSize.zero

	var nodes: [Shot] {
		studio.shown
	}

	func frames(_ shots: [Shot], _ wide: Double) -> [Int: CGRect] {
		let ids = Set(shots.map(\.id))
		let joins = studio.joins.filter { ids.contains($0.from) && ids.contains($0.to) }
		let into = Set(joins.map(\.to))
		var depth: [Int: Int] = [:]
		var queue: [Int] = []
		for seed in shots.filter({ !into.contains($0.id) }) + shots where depth[seed.id] == nil {
			depth[seed.id] = 0
			queue = [seed.id]
			while !queue.isEmpty {
				let id = queue.removeFirst()
				for join in joins where join.from == id && depth[join.to] == nil {
					depth[join.to] = depth[id, default: 0] + 1
					queue.append(join.to)
				}
			}
		}
		let joined = Set(joins.flatMap { [$0.from, $0.to] })
		let loose = shots.filter { !joined.contains($0.id) }
		let across = max(1, Int(Double(loose.count).squareRoot().rounded(.up)) + 1)
		let first = (shots.filter { joined.contains($0.id) }.map { depth[$0.id, default: 0] }.max() ?? -1) + 1
		for (n, shot) in loose.enumerated() { depth[shot.id] = first + n % across }
		var bottom: [Int: Double] = [:]
		var out: [Int: CGRect] = [:]
		for shot in shots {
			let column = depth[shot.id, default: 0]
			let tall = wide * Double(shot.height) / Double(max(shot.width, 1)) + 24
			let top = bottom[column, default: 8]
			out[shot.id] = CGRect(x: 8 + Double(column) * (wide + 90), y: top, width: wide, height: tall)
			bottom[column] = top + tall + 40
		}
		for shot in shots {
			guard var spot = out[shot.id] else { continue }
			if let place = shot.place { spot.origin = CGPoint(x: place.x * wide, y: place.y * wide) }
			if shot.id == held { spot.origin = CGPoint(x: max(0, spot.minX + pulled.width), y: max(0, spot.minY + pulled.height)) }
			out[shot.id] = spot
		}
		return out
	}

	func ends(_ from: CGRect, _ to: CGRect) -> (start: CGPoint, first: CGPoint, second: CGPoint, end: CGPoint) {
		if to.minX > from.maxX {
			let pull = (to.minX - from.maxX) / 2
			return (CGPoint(x: from.maxX, y: from.midY), CGPoint(x: from.maxX + pull, y: from.midY), CGPoint(x: to.minX - pull, y: to.midY), CGPoint(x: to.minX, y: to.midY))
		}
		let low = max(from.maxY, to.maxY) + 36
		return (CGPoint(x: from.midX + 12, y: from.maxY), CGPoint(x: from.midX + 12, y: low), CGPoint(x: to.midX - 12, y: low), CGPoint(x: to.midX - 12, y: to.maxY))
	}

	func middle(_ from: CGRect, _ to: CGRect) -> CGPoint {
		let line = ends(from, to)
		return CGPoint(x: (line.start.x + 3 * line.first.x + 3 * line.second.x + line.end.x) / 8, y: (line.start.y + 3 * line.first.y + 3 * line.second.y + line.end.y) / 8)
	}

	func lines(_ spots: [Int: CGRect]) -> some View {
		Canvas { context, _ in
			for join in studio.joins {
				guard let from = spots[join.from], let to = spots[join.to] else { continue }
				let line = ends(from, to)
				var path = Path()
				path.move(to: line.start)
				path.addCurve(to: line.end, control1: line.first, control2: line.second)
				context.stroke(path, with: .color(Ink.accent), lineWidth: 1.5)
				let angle = atan2(line.end.y - line.second.y, line.end.x - line.second.x)
				var head = Path()
				head.move(to: line.end)
				head.addLine(to: CGPoint(x: line.end.x - 9 * cos(angle - 0.45), y: line.end.y - 9 * sin(angle - 0.45)))
				head.addLine(to: CGPoint(x: line.end.x - 9 * cos(angle + 0.45), y: line.end.y - 9 * sin(angle + 0.45)))
				head.closeSubpath()
				context.fill(head, with: .color(Ink.accent))
			}
		}
	}

	func node(_ shot: Shot, _ spot: CGRect) -> some View {
		let current = studio.shown.firstIndex { $0.id == shot.id } == studio.at
		return VStack(alignment: .leading, spacing: 3) {
			HStack(spacing: 4) {
				Image(systemName: shot.page.isEmpty ? "photo" : "globe").font(.system(size: 10)).foregroundStyle(Ink.dim)
				Text(shot.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
				Spacer(minLength: 2)
				if let tie = studio.tied[shot.id] {
					Text(tie.name).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(Ink.accent).lineLimit(1)
						.contentShape(Rectangle()).cursor(.pointingHand).onTapGesture { model.jump(studio.root + "/" + tie.path, tie.line > 0 ? tie.line : nil) }
						.tip("Drawn by \(tie.name) in \(tie.path)")
				}
				if !shot.pins.isEmpty {
					Label("\(shot.pins.count)", systemImage: "pin").font(.system(size: 9.5)).foregroundStyle(Ink.dim)
				}
				Icon(name: "arrow.right.circle", on: studio.linking == shot.id, size: 10, tip: "Link from \(shot.name): then click the page it leads to, the field is the label") { studio.linking = studio.linking == shot.id ? 0 : shot.id }
			}
			.frame(height: 21)
			Group {
				if shot.page.isEmpty {
					Plate(db: studio.store, id: shot.id, side: min(960, Plate.side(shot, spot.width)))
				} else if let leaf = studio.leaf(shot, false) {
					Web(view: leaf)
				}
			}
			.frame(width: spot.width, height: spot.height - 24)
			.clipped()
			.overlay(Rectangle().strokeBorder(studio.linking == shot.id || current ? Ink.accent : Ink.line, lineWidth: studio.linking == shot.id ? 2 : 1))
		}
		.frame(width: spot.width, height: spot.height, alignment: .topLeading)
		.contentShape(Rectangle())
		.onTapGesture(count: 2) {
			studio.opened = shot.id
			studio.region = nil
		}
		.cursor(.pointingHand).onTapGesture {
			if studio.linking != 0, studio.linking != shot.id {
				studio.join(studio.linking, shot.id, false)
				studio.linking = 0
			} else {
				studio.at = studio.shown.firstIndex { $0.id == shot.id } ?? -1
			}
		}
		.gesture(DragGesture(minimumDistance: 6).onChanged { drag in
			held = shot.id
			pulled = drag.translation
		}.onEnded { drag in
			studio.place(shot.id, CGPoint(x: max(0, spot.minX + drag.translation.width - pulled.width) / spot.width, y: max(0, spot.minY + drag.translation.height - pulled.height) / spot.width))
			held = 0
			pulled = .zero
		})
		.contextMenu {
			ForEach(studio.joins.filter { $0.from == shot.id }, id: \.to) { join in
				Button("Unlink from " + (studio.shots.first { $0.id == join.to }?.name ?? String(join.to))) { studio.join(join.from, join.to, true) }
			}
		}
	}

	var body: some View {
		let shots = nodes
		let spots = frames(shots, studio.zoom * 1.5)
		return ScrollView([.horizontal, .vertical]) {
			if shots.isEmpty {
				Text("Nothing on this panel. Write a url or an .html file in the field and press the globe, drop html files here, or let an agent run slyed design page.").font(.system(size: 12)).foregroundStyle(Ink.dim)
			}
			ZStack(alignment: .topLeading) {
				lines(spots)
				ForEach(shots) { shot in
					if let spot = spots[shot.id] {
						node(shot, spot).offset(x: spot.minX, y: spot.minY)
					}
				}
				ForEach(Array(studio.joins.enumerated()), id: \.offset) { _, join in
					if let from = spots[join.from], let to = spots[join.to], !join.label.isEmpty {
						Text(join.label).font(.system(size: 10)).padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(Ink.lift)).fixedSize().position(middle(from, to))
					}
				}
			}
			.frame(width: (spots.values.map(\.maxX).max() ?? 0) + 8, height: (spots.values.map(\.maxY).max() ?? 0) + 48, alignment: .topLeading)
			.background(Thin())
		}
		.scrollIndicators(.visible)
		.onDrop(of: [.fileURL, .url, .image], isTargeted: nil) { providers in
			studio.drop(providers)
			return true
		}
	}
}
