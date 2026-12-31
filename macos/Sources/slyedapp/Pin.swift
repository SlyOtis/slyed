import AppKit
import SwiftUI

struct Pin: Identifiable, Equatable {
	let id: Int
	let image: Int
	let n: Int
	let frame: CGRect
	let text: String
	var status: String
	let round: Int
	let tool: String
	let task: Int
	var state = ""
	var after = 0
	var pictured = false

	var whole: Bool {
		frame.width <= 0 || frame.height <= 0 || frame.minX <= 0.001 && frame.minY <= 0.001 && frame.width >= 0.999 && frame.height >= 0.999
	}

	var title: String {
		task > 0 ? "\(n) · #\(task)" + (state.isEmpty ? "" : " " + state) : "\(n)"
	}

	var told: String {
		"\(n) \(status)" + (task > 0 ? ", stored as task \(task)" + (state.isEmpty ? "" : ", " + state) : "") + ": " + text
	}

	var tint: Color {
		status == "resolved" ? Ink.good : status == "present" ? Ink.bad : status == "partial" ? Ink.warn : Ink.dim
	}

	var mark: String {
		status == "resolved" ? "checkmark.circle.fill" : status == "present" ? "xmark.circle.fill" : status == "partial" ? "circle.lefthalf.filled" : "questionmark.circle"
	}
}
