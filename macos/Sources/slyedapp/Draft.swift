import AppKit
import SwiftUI

struct Draft: View {
	@ObservedObject var pulse: Pulse
	@FocusState private var typing: Bool
	let hint: String
	let deep: Double
	var now = false

	var body: some View {
		TextField("", text: $pulse.draft, axis: .vertical)
			.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 13)).lineLimit(1...(deep > 0 ? max(6, Int((deep - 160) / 17)) : 6))
			.background(alignment: .topLeading) {
				if pulse.draft.isEmpty {
					Text(hint).font(.system(size: 13)).foregroundStyle(Ink.dim).lineLimit(1).allowsHitTesting(false)
				}
			}
			.padding(.horizontal, 4).padding(.top, 4)
			.frame(maxHeight: deep > 0 ? .infinity : nil, alignment: .topLeading)
			.focused($typing)
			.onAppear { if now { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } } }
			.onKeyPress(keys: [.return]) { press in
				guard press.modifiers.isEmpty else { return .ignored }
				NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
				return .handled
			}
			.onChange(of: pulse.focus) { _, _ in typing = true }
	}
}
