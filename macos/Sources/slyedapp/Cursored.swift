import AppKit
import SwiftUI

struct Cursored: ViewModifier {
	let cursor: NSCursor
	@Environment(\.isEnabled) private var enabled

	func body(content: Content) -> some View {
		if #available(macOS 15, *) {
			content.pointerStyle(style)
		} else {
			content.background(Zone(cursor: enabled ? cursor : .arrow))
		}
	}

	@available(macOS 15, *)
	private var style: PointerStyle {
		guard enabled else { return .default }
		switch cursor {
		case .pointingHand: return .link
		case .iBeam: return .horizontalText
		case .resizeLeftRight: return .columnResize
		case .resizeUpDown: return .rowResize
		case .openHand: return .grabIdle
		case .closedHand: return .grabActive
		case .crosshair: return .rectSelection
		default: return .default
		}
	}
}
