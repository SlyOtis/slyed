import AppKit
import SwiftUI

struct Shot: Identifiable, Equatable {
	let id: Int
	let board: Int
	let name: String
	let source: String
	let width: Int
	let height: Int
	let palette: [String]
	var note: String
	let round: Int
	let pins: [Pin]
	let page: String
	var place: CGPoint?
	var tags: [String] = []
	var number = 0
	var revision = 1
	var task = 0
	var at = ""
	var history: [Past] = []
}
