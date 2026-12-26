import Foundation
import Store

public enum Agents {
	static let promptUsage = "usage: slyed agents prompt <agent> <text>"
	static let marker = "Idle check from Slyed"
	public static let asking = marker + ", not from the user. This session has been idle a while. Answer in one line and nothing else, starting with waiting: and what it waits on from the user, or in use:, or done:."

	public struct Check: Equatable {
		public let asked: Double
		public let state: String
		public let what: String
		public let at: Double

		public var text: String {
			let clock = DateFormatter()
			clock.dateFormat = "HH:mm"
			let when = " · " + clock.string(from: Date(timeIntervalSince1970: state.isEmpty ? asked : at))
			switch state {
			case "waiting": return "waiting on the user" + (what.isEmpty ? "" : ": " + what) + when
			case "in use", "done": return state + (what.isEmpty ? "" : ": " + what) + when
			default: return "asked, no answer yet" + when
			}
		}
	}

	public struct One {
		let pid: Int
		public let id: String
		public let name: String
		public let socket: String
		public let dir: String
		public let status: String
	}

	public static func all() -> [One] {
		let fm = FileManager.default
		var found: [One] = []
		for name in ((try? fm.contentsOfDirectory(atPath: Base.sessions)) ?? []).sorted() where name.hasSuffix(".json") {
			let manifest = Base.json(Base.sessions + "/" + name)
			guard let pid = manifest["pid"] as? Int, Base.alive(pid), let id = manifest["sessionId"] as? String else { continue }
			let dir = manifest["cwd"] as? String ?? ""
			found.append(One(pid: pid, id: id, name: manifest["name"] as? String ?? (dir as NSString).lastPathComponent, socket: manifest["messagingSocketPath"] as? String ?? "", dir: dir, status: manifest["status"] as? String ?? "idle"))
		}
		return found
	}

	public static func check(_ log: String) -> Check? {
		guard let handle = FileHandle(forReadingAtPath: log) else { return nil }
		let size = handle.seekToEndOfFile()
		handle.seek(toFileOffset: size > 600000 ? size - 600000 : 0)
		let lines = String(decoding: handle.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n")
		handle.closeFile()
		let stamp = ISO8601DateFormatter()
		stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		var found: Check?
		for line in lines where line.contains("\"type\":\"assistant\"") || line.contains("\"type\":\"user\"") {
			guard let entry = Base.parse(String(line)), let role = entry["type"] as? String else { continue }
			let at = (entry["timestamp"] as? String).flatMap { stamp.date(from: $0) }?.timeIntervalSince1970 ?? 0
			let message = (entry["message"] as? Json)?["content"]
			let content = message as? [Json] ?? []
			let texts = content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
			if role == "user" {
				let said = message as? String ?? texts.joined(separator: "\n")
				guard !said.isEmpty else { continue }
				found = said.contains(marker) ? Check(asked: at, state: "", what: "", at: 0) : nil
				continue
			}
			guard role == "assistant", let asked = found, asked.state.isEmpty else { continue }
			for row in texts.joined(separator: "\n").split(separator: "\n") {
				let said = row.trimmingCharacters(in: CharacterSet(charactersIn: " \t`*-_>"))
				guard let state = ["waiting", "in use", "done"].first(where: { said.lowercased().hasPrefix($0) }) else { continue }
				let rest = said.dropFirst(state.count)
				let what = (rest.firstIndex(of: ":").map { rest[rest.index(after: $0)...] } ?? rest).trimmingCharacters(in: CharacterSet(charactersIn: " \t`*_"))
				found = Check(asked: asked.asked, state: state, what: String(what.prefix(160)), at: at)
				break
			}
		}
		return found
	}

	public static func state(_ status: String, _ labels: [String]) -> String {
		!labels.isEmpty ? "blocked" : status == "busy" ? "working" : status == "idle" ? "idle" : "blocked"
	}

	public static func why(_ status: String, _ labels: [String]) -> String {
		if !labels.isEmpty { return labels.joined(separator: ", ") + " has no answer" + (status == "busy" ? ", and work still runs in the background" : "") }
		if status == "busy" { return "the session reports busy" }
		return "the session reports " + status
	}

	public static func log(_ id: String) -> String? {
		let projects = Base.claude + "/projects"
		return ((try? FileManager.default.contentsOfDirectory(atPath: projects)) ?? []).lazy.map { projects + "/" + $0 + "/" + id + ".jsonl" }.first { FileManager.default.fileExists(atPath: $0) }
	}

	public static func heard(_ text: String, _ open: inout [(String, String)], _ last: inout String) {
		for line in text.split(separator: "\n") where line.contains("\"type\":\"assistant\"") || line.contains("\"type\":\"user\"") {
			guard let entry = Base.parse(String(line)), let role = entry["type"] as? String else { continue }
			let message = (entry["message"] as? Json)?["content"]
			let content = message as? [Json] ?? []
			if role == "user" {
				let said = (message as? String ?? content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: " ")).lowercased()
				guard !said.isEmpty, !said.hasPrefix("<") else { continue }
				open.removeAll { said.firstMatch(of: try! Regex("\\b" + $0.0.lowercased() + "\\b")) != nil }
				continue
			}
			guard role == "assistant" else { continue }
			var parts: [String] = []
			for block in content {
				if let text = block["text"] as? String, block["type"] as? String == "text" {
					parts.append(text)
				}
				for question in (block["input"] as? Json)?["questions"] as? [Json] ?? [] {
					let options = (question["options"] as? [Json] ?? []).compactMap { $0["label"] as? String }
					parts.append((question["question"] as? String ?? "") + (options.isEmpty ? "" : "\n- " + options.joined(separator: "\n- ")))
				}
			}
			guard !parts.isEmpty else { continue }
			let said = parts.joined(separator: "\n\n")
			last = String(said.suffix(4000))
			for asked in said.matches(of: #/(?m)^(Q\d+)[,:.]?\s*(.*)$/#) {
				open.removeAll { $0.0 == String(asked.1) }
				open.append((String(asked.1), String(asked.2)))
			}
		}
	}

	public static func recent(_ log: String) -> (open: [(String, String)], last: String) {
		var open: [(String, String)] = []
		var last = ""
		guard let handle = FileHandle(forReadingAtPath: log) else { return (open, last) }
		let size = handle.seekToEndOfFile()
		handle.seek(toFileOffset: size > 900000 ? size - 900000 : 0)
		let data = handle.readDataToEndOfFile()
		handle.closeFile()
		heard(String(decoding: data.prefix(data.lastIndex(of: 10).map { $0 - data.startIndex + 1 } ?? 0), as: UTF8.self), &open, &last)
		return (open, last)
	}

	public static func line(_ block: Json) -> String? {
		if block["type"] as? String == "text", let said = block["text"] as? String, !said.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
			return said
		}
		guard block["type"] as? String == "tool_use", let tool = block["name"] as? String else { return nil }
		let input = block["input"] as? Json ?? [:]
		let subject = ["file_path", "notebook_path", "command", "pattern", "description", "url", "query", "prompt", "skill"].lazy.compactMap { input[$0] as? String }.first ?? ""
		return "· " + tool + " " + (subject.split(separator: "\n").first.map(String.init) ?? "").prefix(220)
	}

	public static func said(_ text: String) -> [String] {
		text.split(separator: "\n").filter { $0.contains("\"type\":\"assistant\"") }.flatMap { row in
			(((Base.parse(String(row))?["message"] as? Json)?["content"] as? [Json]) ?? []).compactMap(line)
		}
	}

	static func find(_ key: String) -> One? {
		let agents = all()
		return agents.first { $0.name == key } ?? agents.first { String($0.pid) == key } ?? agents.first { $0.id.hasPrefix(key) }
	}

	public static func post(_ path: String, _ text: String) -> Bool {
		let fd = socket(AF_UNIX, SOCK_STREAM, 0)
		guard fd >= 0 else { return false }
		defer { close(fd) }
		var address = sockaddr_un()
		address.sun_family = sa_family_t(AF_UNIX)
		let bytes = Array(path.utf8)
		guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
		withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
		let joined = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
		guard joined == 0 else { return false }
		let line = Array((text.replacingOccurrences(of: "\n", with: " ⏎ ") + "\n").utf8)
		return write(fd, line, line.count) == line.count
	}

	/// `slyed agents prompt <agent> <text>`: sends the text to a running session by its name, pid or session id.
	public static func run(_ args: [String]) -> Int32 {
		let rest = Array(args.dropFirst())
		guard args.first == "prompt", let key = rest.first else { return Base.fail(promptUsage, 2) }
		guard let one = find(key) else { return Base.fail("agent \(key): no running session has that name, pid or session id", 2) }
		let text = rest.dropFirst().joined(separator: " ")
		guard !text.isEmpty else { return Base.fail(promptUsage, 2) }
		guard !one.socket.isEmpty, post(one.socket, text) else { return Base.fail("agent \(one.name): its session takes no message, nothing sent") }
		Base.say("sent to \(one.name)")
		return 0
	}
}
