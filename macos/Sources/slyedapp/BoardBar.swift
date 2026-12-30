import AppKit
import SwiftUI

struct BoardBar: View {
	@ObservedObject var lanes = BoardLanes.shared

	var body: some View {
		Toggles {
			Icon(name: "rectangle.split.3x1", on: !lanes.graphed, tip: "Lanes: the tasks by status") { lanes.graphed = false }
			Icon(name: "point.3.connected.trianglepath.dotted", on: lanes.graphed, tip: "Order: the open tasks as a graph, a column a wave, the highest priority on top") { lanes.graphed = true }
		}
	}
}
