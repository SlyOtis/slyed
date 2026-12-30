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
		Toggles {
			Icon(name: "square.grid.3x3", on: studio.part == "grid", tip: "The images and pages of the panel as a grid") { studio.part = "grid"; studio.opened = 0; studio.at = studio.shown.isEmpty ? -1 : 0 }
			Icon(name: "arrow.triangle.branch", on: studio.part == "flow", tip: "The panel as a board: every image a node to drag, with the links between them") { studio.part = "flow"; studio.opened = 0; studio.at = -1 }
			Icon(name: "pin", on: studio.part == "findings", tip: "The findings pinned on the board, numbered across rounds") { studio.part = "findings"; studio.at = studio.pins.isEmpty ? -1 : 0 }
			Icon(name: "point.3.connected.trianglepath.dotted", on: studio.part == "canvas", tip: "Code: the screens and components of this project as a graph, with the mood board images beside it") { studio.part = "canvas"; studio.opened = 0; studio.at = -1 }
			if studio.part == "grid" {
				divider
				Slider(value: $studio.zoom, in: 80...360).frame(minWidth: 40, maxWidth: 90).controlSize(.mini).cursor(.pointingHand).tip("Zoom the grid")
				if !studio.picked.isEmpty {
					Text("\(studio.picked.count) selected").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).fixedSize().padding(.horizontal, 3)
					Icon(name: "trash", tip: "Take the selected images off the board") { studio.remove() }
				}
			} else if studio.part == "flow" {
				divider
				Magnifier(lens: studio.lens)
			}
			if studio.count > 0, studio.at >= 0 {
				Text("\(studio.at + 1) of \(studio.count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).fixedSize().padding(.horizontal, 3)
			}
			if let current = studio.current {
				Label(current.name, systemImage: "rectangle.stack").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).padding(.horizontal, 3).layoutPriority(-1).tip("The concept an accepted image goes into")
			}
			divider
			Menu {
				entry("photo.badge.plus", "Add image files…") { studio.files() }
				entry("doc.on.clipboard", "Paste an image, files or a url") { studio.paste() }
				entry("link.badge.plus", "Add the url of an image to the board…") { model.urlDesign() }
				entry("globe", "Add a url or .html file as a page, or pick .html files…") { studio.page() }
				entry("plus.rectangle.on.rectangle", "Make a new concept…") { studio.make() }
			} label: {
				Image(systemName: "plus").font(.system(size: 13)).foregroundStyle(Ink.dim)
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.horizontal, 4).cursor(.pointingHand).tip("Add: image files, a paste, an image url, a page or a concept").accessibilityLabel("Add")
		}
	}
}

struct Magnifier: View {
	@ObservedObject var lens: Lens

	var body: some View {
		Slider(value: Binding(get: { log(lens.unit) }, set: { lens.zoom(exp($0)) }), in: log(Lens.reach.lowerBound)...log(Lens.reach.upperBound)).frame(minWidth: 40, maxWidth: 90).controlSize(.mini).cursor(.pointingHand).tip("Zoom the board")
		Icon(name: "arrow.up.left.and.down.right.magnifyingglass", tip: "Fit the whole board to the page") { lens.wanted += 1 }
	}
}
