import SwiftUI
import Chrome

struct DesignBar: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio

	func label(_ icon: String, _ text: String, _ on: Bool) -> some View {
		Label(text, systemImage: icon).labelStyle(.titleAndIcon).font(.system(size: 11, weight: on ? .medium : .regular)).foregroundStyle(on ? Ink.accent : Ink.dim).lineLimit(1)
	}

	func tab(_ icon: String, _ text: String, _ on: Bool, _ tip: String, _ action: @escaping () -> Void) -> some View {
		Button(action: action) {
			label(icon, text, on).padding(.horizontal, 7).padding(.vertical, 2)
				.background(RoundedRectangle(cornerRadius: Ink.row).fill(on ? Ink.chosen : Color.clear))
				.contentShape(Rectangle())
		}
		.buttonStyle(.plain).focusable(false).cursor(.pointingHand).fixedSize().tip(tip).accessibilityLabel(tip)
	}

	var body: some View {
		let panel = studio.boards.first { $0.id == studio.board && ["grid", "flow", "findings", "gallery"].contains(studio.part) }
		HStack(spacing: 9) {
			if !studio.busy.isEmpty {
				ProgressView().controlSize(.small)
				Text(studio.busy).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).layoutPriority(-1)
			}
			Menu {
				ForEach(studio.boards) { board in
					Button((board.kind == "screens" ? "Wireframe " : "Mood board ") + board.name + ", \(board.images) images") { studio.pick(board) }
				}
				Divider()
				Button("New Wireframe…") { studio.panel("", "wireframe") }
				Button("New Mood Board…") { studio.panel("", "mood") }
				if let panel {
					Divider()
					Button("Make It a Wireframe") { studio.panel(panel.name, "wireframe") }.disabled(panel.kind == "screens")
					Button("Make It a Mood Board") { studio.panel(panel.name, "mood") }.disabled(panel.kind != "screens")
				}
				if let mood = studio.mood, mood.kind == "screens", studio.part != "spec" {
					if panel == nil { Divider() }
					Button("New Round \(mood.round + 1): every finding not resolved becomes unverified") { studio.round() }
				}
			} label: {
				label(panel?.kind == "screens" ? "rectangle.connected.to.line.below" : "photo.on.rectangle", panel?.name ?? "panel", panel != nil)
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().cursor(.pointingHand)
			.tip("Panel: a wireframe of the app's screens or a mood board; a new one, and a new round of a wireframe")
			Toggles {
				tab("rectangle.connected.to.line.below", "Wireframe", studio.wired, "Wireframe: the app's screens as a board, with the labelled links between them") { studio.wireframe() }
				tab("square.on.square", "Concepts", studio.part == "concepts", "Concepts: side by side, two to four compared") {
					studio.part = "concepts"
					studio.opened = 0
					studio.at = studio.concepts.isEmpty ? -1 : 0
				}
				tab("paintbrush", "Design", studio.part == "spec", "Design: colours, type, radius and spacing built from the chosen concept, live") {
					studio.part = "spec"
					studio.opened = 0
				}
			}
		}
	}
}
