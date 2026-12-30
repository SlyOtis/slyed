import CoreGraphics
import Foundation

final class Lens: ObservableObject {
	static let reach = 4.0...900.0
	@Published var unit = 100.0
	@Published var pan = CGSize.zero
	@Published var wanted = 0
	var stage = CGSize.zero
	var framed = ""
	var moved = false
	var pointer: CGPoint?

	func screen(_ rect: CGRect) -> CGRect {
		CGRect(x: rect.minX * unit + pan.width, y: rect.minY * unit + pan.height, width: rect.width * unit, height: rect.height * unit)
	}

	func zoom(_ next: Double, _ at: CGPoint? = nil) {
		let spot = at ?? CGPoint(x: stage.width / 2, y: stage.height / 2)
		let now = min(Lens.reach.upperBound, max(Lens.reach.lowerBound, next))
		pan = CGSize(width: spot.x - (spot.x - pan.width) * now / unit, height: spot.y - (spot.y - pan.height) * now / unit)
		unit = now
		moved = true
	}

	func slide(_ by: CGSize) {
		pan = CGSize(width: pan.width + by.width, height: pan.height + by.height)
		moved = true
	}

	func show(_ bounds: CGRect, _ dock: CGFloat, _ side: CGFloat = 0) {
		let edge: CGFloat = 12
		let wide = max(40, stage.width - side - edge * 2)
		let tall = max(40, stage.height - dock - edge * 2)
		unit = min(320, max(Lens.reach.lowerBound, min(wide / max(bounds.width, 0.1), tall / max(bounds.height, 0.1))))
		pan = CGSize(width: side + edge + (wide - bounds.width * unit) / 2 - bounds.minX * unit, height: edge + (tall - bounds.height * unit) / 2 - bounds.minY * unit)
		moved = false
	}

	func centre(_ bounds: CGRect, _ dock: CGFloat, _ side: CGFloat) {
		let wide = max(40, stage.width - side)
		let tall = max(40, stage.height - dock)
		let whole = min(wide / max(bounds.width, 0.1), tall / max(bounds.height, 0.1)) * 0.85
		unit = max(Lens.reach.lowerBound, min(320, whole, max(unit, 170)))
		pan = CGSize(width: side + wide / 2 - bounds.midX * unit, height: tall / 2 - bounds.midY * unit)
		moved = true
	}
}
