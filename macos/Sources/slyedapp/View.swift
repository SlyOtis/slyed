import AppKit
import SwiftUI

extension View {
	func tip(_ text: String) -> some View {
		modifier(Tipped(text: text))
	}

	func movable() -> some View {
		modifier(Movable())
	}

	func cursor(_ cursor: NSCursor) -> some View {
		modifier(Cursored(cursor: cursor))
	}
}

extension NSView {
	func topmost(_ location: NSPoint) -> Bool {
		window?.contentView?.hitTest(location)?.isDescendant(of: self) == true
	}
}
