import AppKit
import SwiftUI

struct Signal: Identifiable, Equatable {
	let id: String
	let kind: String
	let text: String
	let from: String
	let to: String
	let at: Date
	var born = Date.distantPast
	static let kinds: [(String, Color)] = [("starts", Ink.busy), ("reads", Ink.info), ("edits", Ink.accent), ("runs", Ink.fg), ("commits", Ink.good), ("lands", Ink.good), ("moves", Ink.dim), ("waits", Ink.warn)]

	var tint: Color {
		Signal.kinds.first { $0.0 == kind }?.1 ?? Ink.dim
	}
}
