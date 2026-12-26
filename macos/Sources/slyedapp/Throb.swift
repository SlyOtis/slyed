import SwiftUI

struct Throb<Content: View>: View {
	@ObservedObject private var governor = Governor.shared
	let period: Double
	@ViewBuilder let content: (Double) -> Content

	var body: some View {
		if governor.still {
			content(1)
		} else {
			TimelineView(.animation(minimumInterval: governor.frame)) { time in
				content((sin(time.date.timeIntervalSinceReferenceDate * .pi / period) + 1) / 2)
			}
		}
	}
}
