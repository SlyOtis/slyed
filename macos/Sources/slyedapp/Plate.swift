import AppKit
import SwiftUI

struct Plate: View {
	var db = ""
	var id = 0
	var full = false
	var side = 0
	var url = ""
	var pin = false
	var past = 0
	var revision = 0
	@State private var image: NSImage?
	@State private var shown = ""

	var key: String {
		url.isEmpty ? "\(db)#\(id)#\(full)#\(side)#\(pin)#\(past)#\(revision)" : url
	}

	var body: some View {
		ZStack {
			if let image {
				Image(nsImage: image).resizable().interpolation(.high).antialiased(true).aspectRatio(contentMode: full ? .fit : .fill)
			} else {
				Rectangle().fill(Ink.tile)
			}
		}
		.onAppear { fetch() }
		.onChange(of: key) { _, _ in fetch() }
	}

	static func side(_ shot: Shot, _ wide: Double) -> Int {
		let long = wide * 2 * max(1, Double(shot.height) / Double(max(shot.width, 1)))
		return long <= 480 || !shot.page.isEmpty ? 0 : long <= 960 ? 960 : long <= 1440 ? 1440 : 1920
	}

	func fetch() {
		guard shown != key || image == nil else { return }
		shown = key
		let wanted = key
		let (id, full, side, url, pin, past) = (id, full, side, url, pin, past)
		guard !url.isEmpty || id > 0 else { return }
		Plates.shared.get(wanted, !url.isEmpty, { url.isEmpty ? pin ? portrait(id) : past > 0 ? earlier(past, full) : plate(id, full, side) : URL(string: url).flatMap { Plates.shared.read($0) } }) { found in
			if wanted == key { image = found }
		}
	}
}
