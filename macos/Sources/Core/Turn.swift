import Foundation
import Kit

struct Turn {
	var session = ""
	var cost = 0.0
	var input = 0
	var output = 0
	var rest = Data()
	var last = ""

	var known: Json {
		["session": session, "cost": cost, "tokens": ["in": input, "out": output] as Json]
	}

	mutating func read(_ data: Data) -> String {
		rest += data
		var said = ""
		while let cut = rest.firstIndex(of: 10) {
			said += line(String(decoding: rest[..<cut], as: UTF8.self))
			rest = Data(rest[rest.index(after: cut)...])
		}
		return said
	}

	mutating func end() -> String {
		let said = line(String(decoding: rest, as: UTF8.self))
		rest = Data()
		return said
	}

	mutating func line(_ text: String) -> String {
		guard !text.isEmpty else { return "" }
		guard let event = Base.parse(text), let type = event["type"] as? String else { return text + "\n" }
		session = event["session_id"] as? String ?? session
		if type == "assistant", event["parent_tool_use_id"] as? String == nil {
			let blocks = (event["message"] as? Json)?["content"] as? [Json] ?? []
			let lines = blocks.compactMap(Agents.line)
			last = lines.last ?? last
			return lines.map { $0 + "\n" }.joined()
		}
		guard type == "result" else { return "" }
		cost = event["total_cost_usd"] as? Double ?? 0
		let usage = event["usage"] as? Json ?? [:]
		input = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"].reduce(0) { $0 + (usage[$1] as? Int ?? 0) }
		output = usage["output_tokens"] as? Int ?? 0
		let failed = event["result"] as? String ?? event["subtype"] as? String ?? ""
		return event["is_error"] as? Bool == true && failed != last ? failed + "\n" : ""
	}
}
