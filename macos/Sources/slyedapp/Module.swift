import AppKit
import SwiftUI
import Chrome

struct Module: View {
	static let width: CGFloat = 220
	let title: String
	let word: String
	let tint: Color
	var note = ""
	let tip: String
	var slim = false
	var action: (() -> Void)?

	var body: some View {
		let layout = slim ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
		Hover { over in
			layout {
				HStack(spacing: 5) {
					Lamp(tint: tint, lit: tint != Ink.dim)
					Text(word).font(.system(size: 9.5, weight: .medium)).foregroundStyle(tint).lineLimit(1)
				}
				Text(title).font(.system(size: 11, weight: .medium)).monospacedDigit().lineLimit(2)
				if !note.isEmpty {
					Text(note).font(.system(size: 10)).foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.middle)
				}
			}
			.padding(6)
			.frame(width: slim ? nil : Module.width, alignment: .leading)
			.fixedSize(horizontal: slim, vertical: true)
			.background(RoundedRectangle(cornerRadius: Ink.row).fill(over && action != nil ? Ink.hover : Ink.tile))
			.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(tint == Ink.dim ? Ink.line : tint.opacity(0.35), lineWidth: 1))
			.contentShape(Rectangle())
			.cursor(action == nil ? .arrow : .pointingHand).onTapGesture { action?() }
		}
		.tip(tip)
	}
}
