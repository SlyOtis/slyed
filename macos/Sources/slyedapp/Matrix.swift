import CoreImage.CIFilterBuiltins
import SwiftUI

struct Matrix: View {
	let url: String
	let local: String
	let code: String

	static let context = CIContext()

	var image: CGImage? {
		guard let data = try? JSONSerialization.data(withJSONObject: ["url": url, "local": local, "code": code], options: [.sortedKeys, .withoutEscapingSlashes]) else { return nil }
		let filter = CIFilter.qrCodeGenerator()
		filter.message = data
		filter.correctionLevel = "M"
		guard let drawn = filter.outputImage else { return nil }
		let framed = drawn.composited(over: CIImage(color: .white).cropped(to: drawn.extent.insetBy(dx: -3, dy: -3)))
		return Matrix.context.createCGImage(framed, from: framed.extent)
	}

	var body: some View {
		if let image {
			Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
				.frame(width: 160, height: 160)
				.clipShape(RoundedRectangle(cornerRadius: Ink.row))
				.tip("Scan with the Android app to log in")
				.accessibilityLabel("QR code with the addresses and the pairing code")
		}
	}
}
