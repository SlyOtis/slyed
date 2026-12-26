import AppKit
import SwiftUI

struct Pill: View {
	let title: String
	let on: Bool
	let action: () -> Void
	@State private var over = false

	var body: some View {
		Button(action: action) {
			Text(title).font(.system(size: 11))
				.foregroundStyle(on || over ? Ink.fg : Ink.dim)
				.padding(.horizontal, 9).padding(.vertical, 2)
				.background(Capsule().fill(on ? Ink.chosen : over ? Ink.tile : Color.clear))
				.overlay(Capsule().strokeBorder(on ? Ink.accent.opacity(0.75) : Ink.line, lineWidth: 1))
				.contentShape(Capsule())
		}
		.buttonStyle(.plain).focusable(false).cursor(.pointingHand)
		.onHover { over = $0 }
	}
}
