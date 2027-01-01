import AppKit
import SwiftUI

struct DesignTools: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio

	var divider: some View {
		Rectangle().fill(Ink.line).frame(width: 1, height: 14).padding(.horizontal, 3)
	}

	func entry(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
		Button(action: action) { Label(title, systemImage: icon).labelStyle(.titleAndIcon) }
	}

	var body: some View {
		HStack(spacing: 6) {
			Toggles {
				Icon(name: "square.grid.3x3", on: studio.part == "grid", tip: "The images and pages of the panel as a grid") { studio.part = "grid"; studio.opened = 0; studio.at = studio.shown.isEmpty ? -1 : 0 }
				Icon(name: "arrow.triangle.branch", on: studio.part == "flow", tip: "The panel as a board: every image a node to drag, with the links between them") { studio.enter("flow") }
				Icon(name: "rectangle.center.inset.filled", on: studio.part == "gallery", tip: "The panel as a gallery: one screen at a time, large and in order, with ← and → to step through them") { studio.enter("gallery") }
				Icon(name: "pin", on: studio.part == "findings", tip: "The findings pinned on the board, numbered across rounds") { studio.part = "findings"; studio.at = studio.pins.isEmpty ? -1 : 0 }
			}
			if studio.part == "flow" {
				Toggles {
					Icon(name: "square.stack.3d.down.right", on: studio.states, tip: studio.states ? "Hide the states: only the main screen of each group, a clean map of the app" : "Show the states of each group under its main screen") { studio.states.toggle() }
					Icon(name: "textformat", on: studio.labels, tip: studio.labels ? "Hide the names on the links" : "Show the names on the links") { studio.labels.toggle() }
				}
			}
			if studio.part == "grid", !studio.picked.isEmpty {
				Text("\(studio.picked.count) selected").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
				Icon(name: "trash", tip: "Take the selected images off the board") { studio.remove() }
			}
			if studio.count > 0, studio.at >= 0 {
				Text("\(studio.at + 1) of \(studio.count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
			}
			if let current = studio.current {
				Label(current.name, systemImage: "rectangle.stack").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).layoutPriority(-1).tip("The concept an accepted image goes into")
			}
			Menu {
				entry("photo.badge.plus", "Add image files…") { studio.files() }
				entry("doc.on.clipboard", "Paste an image, files or a url") { studio.paste() }
				entry("link.badge.plus", "Add the url of an image to the board…") { model.urlDesign() }
				entry("globe", "Add a url or .html file as a page, or pick .html files…") { studio.page() }
				entry("plus.rectangle.on.rectangle", "Make a new concept…") { studio.make() }
			} label: {
				Image(systemName: "plus").font(.system(size: 13)).foregroundStyle(Ink.dim)
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().cursor(.pointingHand).tip("Add: image files, a paste, an image url, a page or a concept").accessibilityLabel("Add")
		}
	}
}

struct Scale: View {
	@Binding var value: Double
	let range: ClosedRange<Double>
	let tip: String
	let out: () -> Void
	let into: () -> Void
	var fit: (() -> Void)? = nil
	@State private var over = false

	var body: some View {
		HStack(spacing: 4) {
			Icon(name: "minus", size: 10, tip: "Zoom out") { out() }
			Slider(value: $value, in: range).frame(width: 110).controlSize(.mini).cursor(.pointingHand).tip(tip)
			Icon(name: "plus", size: 10, tip: "Zoom in") { into() }
			if let fit {
				Rectangle().fill(Ink.line).frame(width: 1, height: 12)
				Icon(name: "arrow.up.left.and.down.right.magnifyingglass", size: 10, tip: "Fit the whole board to the page") { fit() }
			}
		}
		.padding(.horizontal, 6).padding(.vertical, 2)
		.background(Capsule().fill(Ink.slab.opacity(0.9)))
		.overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
		.opacity(over ? 1 : 0.6)
		.onHover { over = $0 }
	}
}

struct Magnifier: View {
	@ObservedObject var lens: Lens

	var body: some View {
		Scale(value: Binding(get: { log(lens.unit) }, set: { lens.zoom(exp($0)) }), range: log(Lens.reach.lowerBound)...log(Lens.reach.upperBound), tip: "Zoom the board", out: { lens.zoom(lens.unit / 1.25) }, into: { lens.zoom(lens.unit * 1.25) }, fit: { lens.wanted += 1 })
	}
}
