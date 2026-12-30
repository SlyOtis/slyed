import AppKit
import SwiftUI

struct Tagger: View {
	@ObservedObject var studio: Studio
	let on: Tagging
	@State private var word = ""
	@FocusState private var typing: Bool

	func pills(_ tags: [String], _ held: Bool) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: 4) {
				ForEach(tags, id: \.self) { tag in
					Pill(title: held ? tag + "  ×" : "+ " + tag, on: held) { studio.tag(!held, tag, on) }
						.tip(held ? "Remove the tag " + tag : "Add the tag " + tag)
				}
			}
		}
	}

	var body: some View {
		let held = studio.tags(on)
		let wanted = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		let offered = studio.offered.filter { !held.contains($0) && (wanted.isEmpty || $0.contains(wanted)) }
		VStack(alignment: .leading, spacing: 4) {
			HStack(spacing: 4) {
				TextField("tag", text: $word).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12))
					.padding(.horizontal, 5).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
					.focused($typing)
					.onSubmit {
						if !wanted.isEmpty { studio.tag(true, wanted, on) }
						word = ""
						typing = true
					}
					.onExitCommand { studio.tagging = nil }
					.onAppear { typing = true }
				Icon(name: "xmark", size: 10, tip: "Close, Escape") { studio.tagging = nil }
			}
			if !held.isEmpty { pills(held, true) }
			if !offered.isEmpty { pills(offered, false) }
		}
		.padding(6)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.lift))
		.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
	}
}
