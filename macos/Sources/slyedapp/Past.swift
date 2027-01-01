import Foundation

struct Past: Identifiable, Equatable {
	let id: Int
	let rev: Int
	let task: Int
	let at: String
	let width: Int
	let height: Int

	static func told(_ at: String, _ task: Int) -> String {
		(ISO8601DateFormatter().date(from: at)?.formatted(date: .abbreviated, time: .shortened) ?? String(at.prefix(16))) + (task > 0 ? ", task \(task)" : "")
	}
}
