import AppKit
import SwiftUI

struct Rows: Layout {
	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
		guard let height = proposal.height, height.isFinite else {
			return CGSize(width: width, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.reduce(0, +))
		}
		return CGSize(width: width, height: height)
	}

	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		let width = bounds.width
		let least = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: 0)).height }
		let most = subviews.map { min(max($0.sizeThatFits(ProposedViewSize(width: width, height: .infinity)).height, $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height), bounds.height) }
		var heights = least
		var left = bounds.height - least.reduce(0, +)
		for priority in Set(subviews.map(\.priority)).sorted(by: >) where left > 0 {
			var open = subviews.indices.filter { subviews[$0].priority == priority && most[$0] > heights[$0] }.sorted { most[$0] - heights[$0] < most[$1] - heights[$1] }
			while !open.isEmpty, left > 0.5 {
				let share = left / CGFloat(open.count)
				let at = open.removeFirst()
				let given = min(share, most[at] - heights[at])
				heights[at] += given
				left -= given
			}
		}
		var settled: Set<Int> = []
		var spare: CGFloat = 0
		for at in subviews.indices {
			let real = subviews[at].sizeThatFits(ProposedViewSize(width: width, height: heights[at])).height
			if real < heights[at] - 0.5 {
				spare += heights[at] - real
				heights[at] = real
				settled.insert(at)
			}
		}
		for priority in Set(subviews.map(\.priority)).sorted(by: >) where spare > 0.5 {
			var open = subviews.indices.filter { !settled.contains($0) && subviews[$0].priority == priority && most[$0] > heights[$0] }.sorted { most[$0] - heights[$0] < most[$1] - heights[$1] }
			while !open.isEmpty, spare > 0.5 {
				let share = spare / CGFloat(open.count)
				let at = open.removeFirst()
				let given = min(share, most[at] - heights[at])
				heights[at] += given
				spare -= given
			}
		}
		var y = bounds.minY
		for (view, height) in zip(subviews, heights) {
			view.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: height))
			y += height
		}
	}
}
