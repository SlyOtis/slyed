import AppKit
import SwiftUI

struct Toggles<Content: View>: View {
	@ViewBuilder let content: () -> Content

	var body: some View {
		HStack(spacing: 1) { content() }
			.padding(2)
			.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.tile))
			.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(Ink.line, lineWidth: 1))
	}
}
