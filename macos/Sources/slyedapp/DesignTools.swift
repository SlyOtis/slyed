import AppKit
import SwiftUI

struct DesignTools: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio

	var body: some View {
		HStack(spacing: 4) {
			Toggles {
				Icon(name: "point.3.connected.trianglepath.dotted", on: studio.part == "canvas", tip: "The canvas: the screens and components of this project as a graph, with the inspiration images beside it") { studio.part = "canvas"; studio.at = -1; studio.opened = 0 }
				Icon(name: "square.grid.3x3", on: studio.part == "grid", tip: "The images and pages of the panel as a grid") { studio.part = "grid"; studio.opened = 0; studio.at = studio.shown.isEmpty ? -1 : 0 }
				Icon(name: "arrow.triangle.branch", on: studio.part == "flow", tip: "The panel as a wireframe: every screen a node to drag, with the links between them") { studio.part = "flow"; studio.opened = 0; studio.at = -1 }
				Icon(name: "pin", on: studio.part == "findings", tip: "The findings pinned on the board, numbered across rounds") { studio.part = "findings"; studio.at = studio.pins.isEmpty ? -1 : 0 }
				Icon(name: "rectangle.split.3x1", on: studio.part == "concepts", tip: "The concepts side by side, two to four compared") { studio.part = "concepts"; studio.at = studio.concepts.isEmpty ? -1 : 0 }
				Icon(name: "textformat.size", on: studio.part == "spec", tip: "The spec built from the chosen concept, live") { studio.part = "spec" }
			}
			if studio.part == "grid" || studio.part == "flow" {
				Slider(value: $studio.zoom, in: 80...360).frame(minWidth: 40, maxWidth: 90).controlSize(.mini).cursor(.pointingHand).tip("Zoom the grid")
			}
			if studio.part == "grid", !studio.picked.isEmpty {
				Text("\(studio.picked.count) selected").font(.system(size: 11)).foregroundStyle(Ink.dim)
				Icon(name: "trash", tip: "Take the selected images off the board") { studio.remove() }
			}
			if let mood = studio.mood, mood.kind == "screens", studio.part != "spec" {
				Icon(name: "arrow.clockwise.circle", tip: "New round: every finding not resolved becomes unverified, round \(mood.round + 1)") { studio.round() }
			}
			Icon(name: "photo.badge.plus", tip: "Add image files") { studio.files() }
			Icon(name: "doc.on.clipboard", tip: "Paste an image, files or a url") { studio.paste() }
			Icon(name: "link.badge.plus", tip: "Add the url of an image in the field to the board") { model.urlDesign() }
			Icon(name: "globe", tip: "Add the url or .html file in the field as a page, or pick .html files") { studio.page() }
			Icon(name: "plus.rectangle.on.rectangle", tip: "Make a concept named by the field") { studio.make() }
		}
	}
}
