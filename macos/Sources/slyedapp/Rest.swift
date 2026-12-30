import AppKit
import SwiftUI

struct Rest: View {
	@ObservedObject var model: Model
	let paths: [String]
	@State private var open = false
	@State private var over = false

	var body: some View {
		HStack(spacing: 6) {
			Image(systemName: "ellipsis").font(.system(size: 10 * model.scale, weight: .semibold))
			Text("\(paths.count) more projects…").font(.system(size: 10.5 * model.scale)).lineLimit(1)
			Spacer(minLength: 0)
		}
		.foregroundStyle(over || open ? Ink.fg : Ink.dim)
		.padding(.horizontal, 10).padding(.vertical, 5)
		.background(RoundedRectangle(cornerRadius: Ink.card).fill(over || open ? Ink.hover : Ink.pane))
		.overlay(RoundedRectangle(cornerRadius: Ink.card).strokeBorder(Ink.line, lineWidth: 1))
		.contentShape(Rectangle())
		.cursor(.pointingHand)
		.onHover { over = $0 }
		.onTapGesture { open = true }
		.tip("The projects there is no room for")
		.padding(.bottom, 4)
		.popover(isPresented: $open, arrowEdge: .trailing) {
			ScrollView {
				VStack(spacing: 4) {
					ForEach(paths, id: \.self) { path in
						Project(model: model, path: path)
							.background(RoundedRectangle(cornerRadius: Ink.card).fill(Ink.pane))
							.overlay(RoundedRectangle(cornerRadius: Ink.card).strokeBorder(Ink.line, lineWidth: 1))
							.simultaneousGesture(TapGesture().onEnded { open = false })
					}
				}
				.padding(8)
			}
			.frame(width: model.width + 16).frame(maxHeight: 520)
		}
	}
}
