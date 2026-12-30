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

	var divider: some View {
		Rectangle().fill(Ink.line).frame(width: 1, height: 14)
	}

	var body: some View {
		let panel = studio.boards.first { $0.id == studio.board && ["grid", "flow", "findings", "canvas"].contains(studio.part) }
		HStack(spacing: 9) {
			Menu {
				ForEach(studio.boards) { board in
					Button((board.kind == "screens" ? "Wireframe " : "Mood board ") + board.name + ", \(board.images) images") { studio.pick(board) }
				}
				Divider()
				Button("New Wireframe Named by the Filter") { studio.panel("", "wireframe") }
				Button("New Mood Board Named by the Filter") { studio.panel("", "mood") }
				if let panel {
					Divider()
					Button("Make It a Wireframe") { studio.panel(panel.name, "wireframe") }.disabled(panel.kind == "screens")
					Button("Make It a Mood Board") { studio.panel(panel.name, "mood") }.disabled(panel.kind != "screens")
				}
			} label: {
				label(panel?.kind == "screens" ? "rectangle.connected.to.line.below" : "photo.on.rectangle", panel?.name ?? "panel", panel != nil)
			}
			.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().cursor(.pointingHand)
			.tip("Panel: a wireframe of the app's screens or a mood board; a new one is named by the filter")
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
			divider
			TextField("Filter", text: $studio.filter).onSubmit {
				if let first = studio.shown.first { studio.step(first.id) }
			}
			.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 11)).frame(width: 120)
			.tip("Show only the images whose name or screen holds these words; return opens the first")
			if studio.count > 0, studio.at >= 0 {
				divider
				Text("\(studio.at + 1) of \(studio.count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).fixedSize()
			}
			if let current = studio.current {
				Label(current.name, systemImage: "rectangle.stack").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).layoutPriority(-1).tip("The concept an accepted image goes into")
			}
			if !studio.busy.isEmpty {
				ProgressView().controlSize(.small)
				Text(studio.busy).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).layoutPriority(-1)
			}
		}
	}
}
