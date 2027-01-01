import AppKit
import SwiftUI

struct Card: Identifiable, Equatable {
	let id: String
	let repo: String
	let number: String
	let title: String
	let kind: String
	let domain: String
	let status: String
	let tree: String
	let session: String
	let updated: Date
	let questions: Int
	let priority: Int
	let wave: Int
	let depends: [String]

	static let keys = ["title", "type", "domain", "status", "tree", "session", "updated_at", "priority", "wave", "depends"]

	// Every task of the repo as a card, read from the store through `taskRows`.
	static func rows(_ repo: String, _ stamp: ISO8601DateFormatter = ISO8601DateFormatter()) -> [Card] {
		taskRows(repo, keys).map { task in
			let number = task["id"] ?? ""
			let updated = stamp.date(from: task["updated_at"] ?? "") ?? .distantPast
			return Card(id: repo + "#" + number, repo: repo, number: number, title: task["title"] ?? "", kind: task["type"] ?? "", domain: task["domain"] ?? "", status: task["status"].flatMap { $0.isEmpty ? nil : $0 } ?? "draft",
				tree: task["tree"] ?? "", session: task["session"] ?? "", updated: updated, questions: Int(task["asked"] ?? "") ?? 0, priority: Int(task["priority"] ?? "") ?? 0, wave: Int(task["wave"] ?? "") ?? 0, depends: (task["depends"] ?? "").split { !$0.isNumber }.map(String.init))
		}
	}
}
