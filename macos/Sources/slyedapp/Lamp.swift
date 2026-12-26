import SwiftUI

struct Lamp: View {
	let tint: Color
	var lit = true

	var body: some View {
		ZStack {
			if lit {
				Circle().fill(tint.opacity(0.22)).frame(width: 12, height: 12)
			}
			Circle().fill(tint).frame(width: 6, height: 6)
		}
		.frame(width: 8, height: 8)
	}
}
