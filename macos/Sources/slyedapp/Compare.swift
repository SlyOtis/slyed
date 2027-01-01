import AppKit
import SwiftUI

struct Compare: View {
	@ObservedObject var studio: Studio
	let pin: Pin

	func side(_ title: String, _ image: Int, _ marked: Pin?) -> some View {
		let shot = studio.shots.first { $0.id == image }
		let ratio = Double(shot?.width ?? 1) / Double(max(shot?.height ?? 1, 1))
		return VStack(alignment: .leading, spacing: 6) {
			Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.dim)
			GeometryReader { box in
				let wide = min(box.size.width, box.size.height * ratio)
				let tall = wide / ratio
				ZStack(alignment: .topLeading) {
					if let marked, marked.pictured {
						Plate(db: studio.store, id: marked.id, full: true, pin: true).frame(width: wide, height: tall)
					} else if shot?.page.isEmpty == false {
						Text("No picture of the page was kept for this comment").font(.system(size: 11)).foregroundStyle(Ink.dim).multilineTextAlignment(.center).padding(8)
							.frame(width: wide, height: tall).background(Ink.well)
					} else {
						Plate(db: studio.store, id: image, full: true, revision: studio.revision(image)).frame(width: wide, height: tall)
					}
					if let marked, !marked.whole {
						Rectangle().strokeBorder(marked.tint, lineWidth: marked.tool == "marker" ? 0 : 2)
							.background(marked.tool == "marker" ? Ink.warn.opacity(0.35) : marked.tint.opacity(0.12))
							.frame(width: max(8, marked.frame.width * wide), height: max(8, marked.frame.height * tall))
							.offset(x: marked.frame.minX * wide, y: marked.frame.minY * tall)
					}
				}
				.frame(width: wide, height: tall)
				.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
			}
		}
		.padding(8)
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
		.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.tile))
		.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(Ink.line, lineWidth: 1))
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			HStack(alignment: .firstTextBaseline, spacing: 6) {
				Text(pin.title).font(.system(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(pin.tint).fixedSize()
				Text(pin.text).font(.system(size: 12)).lineLimit(3)
				Spacer(minLength: 4)
				Icon(name: "xmark", size: 10, tip: "Close the comparison, Escape") { studio.against = 0 }
			}
			HStack(alignment: .top, spacing: 8) {
				side("As commented", pin.image, pin)
				side("As task \(pin.task) left it", pin.after, nil)
			}
		}
		.padding(10)
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
		.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.slab))
		.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(Ink.line, lineWidth: 1))
	}
}
