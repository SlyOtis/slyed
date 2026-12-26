import AppKit
import SwiftUI

final class Handle: NSView {
	var across = true
	var moved: (CGPoint, Bool) -> Void = { _, _ in }

	override var mouseDownCanMoveWindow: Bool { false }

	override func updateTrackingAreas() {
		super.updateTrackingAreas()
		trackingAreas.forEach(removeTrackingArea)
		addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
	}

	func point(_ event: NSEvent) {
		if topmost(event.locationInWindow) {
			(across ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
		}
	}

	override func mouseEntered(with event: NSEvent) {
		point(event)
	}

	override func mouseMoved(with event: NSEvent) {
		point(event)
	}

	override func mouseExited(with event: NSEvent) {
		NSCursor.arrow.set()
	}

	override func mouseUp(with event: NSEvent) {
		point(event)
	}

	override func mouseDown(with event: NSEvent) {
		if event.clickCount == 2 {
			moved(.zero, true)
		}
	}

	override func mouseDragged(with event: NSEvent) {
		guard let window else { return }
		moved(CGPoint(x: event.locationInWindow.x, y: window.contentLayoutRect.height - event.locationInWindow.y + (window.frame.height - window.contentLayoutRect.height)), false)
	}
}
