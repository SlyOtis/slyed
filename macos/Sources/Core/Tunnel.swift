import CryptoKit
import Foundation
import Kit
import Network

enum Tunnel {
	struct Request {
		let method: String
		let path: String
		let query: [String: String]
		let headers: [String: String]
		let body: Json
		let over: Bool
	}

	struct Count {
		var at: [Double] = []
		var until = 0.0
	}

	static let usage = "usage: slyed tunnel login <authtoken>|on [--local]|off|status|pair|forget <device>\na logged in device prompts, resumes and undoes turns, reads and tells the running sessions and reads the account and its meters"
	static let barred = ["tunnel", "install", "uninstall", "pack", "mcp", "guard", "edit", "warp", "changes", "server", "store"]
	static var file: String { Base.data + "/tunnel.json" }
	static var logs: String { Base.data + "/tunnel" }
	static var audit = Base.data + "/tunnel.log"
	static let most = 256 * 1024
	static var counts: [String: Count] = [:]
	static var live: [String: Process] = [:]
	static let lock = NSLock()
	static var version: String {
		Base.packed ? Base.json(Base.here + "/version.json")["version"] as? String ?? "0.0.0" : Install.version
	}

	static var roots: () -> [String] = {
		Index.open()?.rows("SELECT root FROM projects ORDER BY root").map { $0.text(0) } ?? []
	}
	static var ran: (_ args: [String], _ root: String) -> (code: Int32, out: String) = { args, root in
		Base.run(Bundle.main.executablePath ?? Base.bin, args, dir: root)
	}
	static var command: (_ text: String, _ session: String, _ fork: Bool) -> [String] = { text, session, fork in
		[Tasks.program, "-p", text, "--permission-mode", "acceptEdits", "--output-format", "stream-json", "--verbose"] + (session.isEmpty ? [] : ["--resume", session] + (fork ? ["--fork-session"] : []))
	}
	static var prompted: (_ id: String, _ root: String, _ text: String, _ session: String, _ fork: Bool) -> Bool = { id, root, text, session, fork in
		try? FileManager.default.createDirectory(atPath: logs, withIntermediateDirectories: true)
		let log = logs + "/" + id + ".log"
		guard FileManager.default.createFile(atPath: log, contents: nil, attributes: [.posixPermissions: 0o600]), let out = FileHandle(forWritingAtPath: log) else { return false }
		let task = Process()
		let said = Pipe()
		let drained = DispatchSemaphore(value: 0)
		task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
		task.arguments = command(text, session, fork)
		task.environment = Base.tools()
		task.currentDirectoryURL = URL(fileURLWithPath: root)
		task.standardInput = FileHandle.nullDevice
		task.standardOutput = said
		task.standardError = said
		opened(id, root, text)
		guard launch(id, task, last: {
			drained.wait()
			closed(id)
		}) else {
			for end in [".log", ".json", ".index"] {
				try? FileManager.default.removeItem(atPath: logs + "/" + id + end)
			}
			return false
		}
		Thread.detachNewThread {
			follow(id, task, said.fileHandleForReading, out)
			drained.signal()
		}
		return true
	}
	static var stopped: (_ id: String) -> Bool = { id in
		lock.lock()
		defer { lock.unlock() }
		guard let task = live[id], task.isRunning else { return false }
		task.terminate()
		return true
	}
	static var questions: (_ root: String) -> [Json] = { root in
		Index.open().map { Tasks.listed($0, root) } ?? []
	}
	static var replied: (_ args: [String], _ root: String) -> (code: Int32, out: String) = { args, root in
		Base.run(Bundle.main.executablePath ?? Base.bin, args, dir: root, env: Base.tools().merging(["SLYED_FROM": "slyed"]) { _, set in set })
	}
	static var sessions: () -> [Agents.One] = { Agents.all() }
	static var transcript: (_ id: String) -> String = { Agents.log($0) ?? "" }
	static var told: (_ socket: String, _ text: String) -> Bool = { Agents.post($0, $1) }
	static var fed: () -> String = { State.feed("state").body }
	static var board: (_ root: String) -> Json = { root in
		let rows = (try? JSONSerialization.jsonObject(with: Data(ran(["tasks", "rows", "--json", "--keys", "title,status,domain,tree"], root).out.utf8))) as? [Json] ?? []
		let runs = ran(["loop", "runs", "--here", "--json"], root).out.split(separator: "\n").compactMap { Base.parse(String($0)) }
		let said = ran(["loop", "status", "--here"], root).out.components(separatedBy: "\n")
		func word(_ one: Json, _ key: String) -> String { one[key] as? String ?? "" }
		let tasks = rows.filter { word($0, "status") != "done" || !word($0, "tree").isEmpty }.map { row in
			["id": word(row, "id"), "title": word(row, "title"), "state": word(row, "status"), "lane": word(row, "domain"),
				"agent": runs.last { word($0, "task") == word(row, "id") && word($0, "end").isEmpty }.map { word($0, "role") } ?? ""] as Json
		}
		let events = runs.flatMap { run -> [(at: String, text: String)] in
			let on = " on " + (word(run, "task").isEmpty ? "plan " + word(run, "plan") : "task " + word(run, "task"))
			let started = (word(run, "start"), word(run, "role") + " started" + on)
			guard !word(run, "end").isEmpty else { return [started] }
			return [started, (word(run, "end"), word(run, "role") + " ended" + on + ": " + word(run, "outcome"))]
		}.sorted { $0.at > $1.at }.prefix(40).map { ["at": $0.at, "text": $0.text] as Json }
		let waits = said.drop { $0 != "waits" }.dropFirst().prefix { $0.hasPrefix("  ") }.map { String($0.dropFirst(2)) }
		return ["tasks": tasks, "events": events, "waits": waits]
	}

	static func launch(_ id: String, _ task: Process, ended: (() -> Void)? = nil, last: @escaping () -> Void = {}) -> Bool {
		task.terminationHandler = {
			last()
			Base.write(logs + "/" + id + ".done", "\($0.terminationStatus)\n")
			lock.lock()
			live[id] = nil
			lock.unlock()
			ended?()
		}
		lock.lock()
		defer { lock.unlock() }
		guard (try? task.run()) != nil else { return false }
		live[id] = task
		return true
	}

	static func follow(_ id: String, _ task: Process, _ said: FileHandle, _ out: FileHandle) {
		var turn = Turn()
		var held = Base.text(turn.known)
		var ready = pollfd(fd: said.fileDescriptor, events: Int16(POLLIN), revents: 0)
		while true {
			let found = poll(&ready, 1, 200)
			if found == 0, task.isRunning { continue }
			guard found > 0 else { break }
			let data = said.availableData
			guard !data.isEmpty else { break }
			let text = turn.read(data)
			if Base.text(turn.known) != held {
				held = Base.text(turn.known)
				save(id, turn.known)
			}
			try? out.write(contentsOf: Data(text.utf8))
		}
		try? out.write(contentsOf: Data(turn.end().utf8))
		save(id, turn.known)
	}

	static func record(_ id: String) -> Json {
		let id = id.filter { $0.isHexDigit }
		return id.isEmpty ? [:] : Base.json(logs + "/" + id + ".json")
	}

	static func save(_ id: String, _ change: Json) {
		let path = logs + "/" + id + ".json"
		let all = Base.json(path).merging(change) { _, set in set }
		FileManager.default.createFile(atPath: path + ".next", contents: Data(Base.text(all).utf8), attributes: [.posixPermissions: 0o600])
		rename(path + ".next", path)
	}

	static func opened(_ id: String, _ root: String, _ text: String) {
		let stamp = ISO8601DateFormatter()
		stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		save(id, ["id": id, "root": root, "text": text, "at": stamp.string(from: Date()), "before": Trees.before(root, logs + "/" + id + ".index") ?? ""])
	}

	static func closed(_ id: String) {
		let one = record(id)
		let index = logs + "/" + id + ".index"
		defer { try? FileManager.default.removeItem(atPath: index) }
		guard let root = one["root"] as? String, let before = one["before"] as? String, !before.isEmpty,
			let after = Trees.take(root, index), let changes = Trees.changes(root, before, after) else { return }
		save(id, ["after": after, "files": changes.count])
	}

	static func ended(_ id: String) -> String {
		Base.read(logs + "/" + id + ".done").trimmingCharacters(in: .whitespacesAndNewlines)
	}

	static func known(_ one: Json) -> Json {
		["session": one["session"] as? String ?? "", "cost": one["cost"] as? Double ?? 0, "undone": one["undone"] as? Bool ?? false, "files": one["files"] as? Int ?? 0]
	}

	static func history(_ root: String) -> [Json] {
		((try? FileManager.default.contentsOfDirectory(atPath: logs)) ?? []).filter { $0.hasSuffix(".json") }
			.map { record(String($0.dropLast(5))) }
			.filter { $0["root"] as? String == root }
			.sorted { $0["at"] as? String ?? "" > $1["at"] as? String ?? "" }
			.map { one in
				let id = one["id"] as? String ?? ""
				let done = ended(id)
				return known(one).merging(["id": id, "text": redact(one["text"] as? String ?? ""), "at": one["at"] as? String ?? "", "done": !done.isEmpty, "code": Int(done) ?? 0]) { _, set in set }
			}
	}

	static func within(_ roots: [String]) -> [Agents.One] {
		sessions().filter { one in roots.contains { one.dir == $0 || one.dir.hasPrefix($0 + "/") } }
	}

	static func shown(_ one: Agents.One) -> Json {
		let heard = Agents.recent(transcript(one.id))
		let labels = heard.open.map { $0.0 }
		return ["id": one.id, "name": redact(one.name), "state": Agents.state(one.status, labels), "why": Agents.why(one.status, labels), "last": redact(heard.last),
			"questions": heard.open.map { ["label": $0.0, "text": redact($0.1)] as Json }]
	}

	static func pending(_ rows: [Json]) -> [(ref: String, label: String, shown: Json)] {
		rows.compactMap { row in
			func word(_ key: String) -> String { row[key] as? String ?? "" }
			let shape = word("shape")
			guard word("status") == "pending", !["todo", "decision"].contains(shape) else { return nil }
			let options = shape == "yes-no" ? ["yes", "no"] : row[shape == "choice" ? "choices" : "options"] as? [String] ?? []
			return (word("task"), word("label"), ["id": word("task") + ":" + word("label"), "text": word("text"), "options": options, "task": word("kind") == "session" ? "" : word("task")])
		}
	}

	static func redact(_ text: String) -> String {
		Secrets.redact(text)
	}

	static func near(_ text: String, _ root: String) -> String {
		root.isEmpty ? text : text.replacingOccurrences(of: root + "/", with: "")
	}

	static func scrub(_ value: Any) -> Any {
		switch value {
		case let text as String: return redact(text)
		case let map as Json: return map.mapValues(scrub)
		case let list as [Any]: return list.map(scrub)
		default: return value
		}
	}

	static func hash(_ text: String) -> String {
		SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
	}

	static func secret(_ bytes: Int) -> String {
		(0..<bytes).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
	}

	static func held() -> Json {
		Base.json(file)
	}

	static func keep(_ state: Json) {
		try? FileManager.default.createDirectory(atPath: Base.data, withIntermediateDirectories: true)
		FileManager.default.createFile(atPath: file + ".next", contents: Data(Base.text(state, pretty: true).utf8), attributes: [.posixPermissions: 0o600])
		rename(file + ".next", file)
	}

	static func pair(_ state: inout Json, _ now: Double) -> String {
		let code = secret(4)
		state["code"] = ["hash": hash(code), "until": now + 600, "tries": 0] as Json
		return code
	}

	static func login(_ state: inout Json, _ code: String, _ name: String, _ now: Double) -> String? {
		guard var open = state["code"] as? Json, let until = open["until"] as? Double, until > now, let tries = open["tries"] as? Int, tries < 5 else { return nil }
		guard hash(code.lowercased()) == open["hash"] as? String else {
			open["tries"] = tries + 1
			state["code"] = open
			return nil
		}
		let token = secret(32)
		let devices = state["devices"] as? [Json] ?? []
		state["devices"] = devices + [["name": name.isEmpty ? "device \(devices.count + 1)" : name, "hash": hash(token), "at": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: now))]]
		state["code"] = nil
		return token
	}

	static func device(_ state: Json, _ request: Request) -> String? {
		guard let given = request.headers["authorization"], given.hasPrefix("Bearer ") else { return nil }
		let hashed = hash(String(given.dropFirst(7)))
		return (state["devices"] as? [Json] ?? []).first { $0["hash"] as? String == hashed }.map { $0["name"] as? String ?? "" }
	}

	static func refuse(_ counts: inout [String: Count], _ from: String, _ now: Double) {
		counts = counts.filter { $0.value.until > now || ($0.value.at.last ?? 0) > now - 60 }
		var one = counts[from] ?? Count()
		one.at = one.at.filter { $0 > now - 60 } + [now]
		if one.at.count > 20 {
			one = Count(until: now + 60)
		}
		counts[from] = one
	}

	static func remote(_ host: String, _ forwarded: String?) -> String {
		let bare = String(host.prefix { $0 != "%" })
		guard bare == "::1" || bare.hasSuffix("127.0.0.1"), let last = forwarded?.split(separator: ",").last else { return bare }
		return last.trimmingCharacters(in: .whitespaces)
	}

	static func gated(_ request: Request, _ state: inout Json, _ from: String, _ counts: inout [String: Count], _ now: Double) -> (code: Int, body: Json) {
		if let one = counts[from], one.until > now { return (429, ["error": "too many refused requests; try again in a minute"]) }
		let said = answer(request, &state, now)
		if said.code == 401 {
			refuse(&counts, from, now)
		}
		return said
	}

	static func lan(_ faces: [(name: String, address: String)]) -> String? {
		faces.filter { !$0.address.hasPrefix("127.") && !$0.address.hasPrefix("169.254.") }
			.min { ($0.name.hasPrefix("en") ? 0 : 1, $0.name) < ($1.name.hasPrefix("en") ? 0 : 1, $1.name) }?.address
	}

	static func faces() -> [(name: String, address: String)] {
		var first: UnsafeMutablePointer<ifaddrs>?
		guard getifaddrs(&first) == 0 else { return [] }
		defer { freeifaddrs(first) }
		return sequence(first: first, next: { $0?.pointee.ifa_next }).compactMap { one in
			guard let face = one?.pointee, let held = face.ifa_addr, held.pointee.sa_family == UInt8(AF_INET) else { return nil }
			let flags = Int32(face.ifa_flags)
			guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & (IFF_LOOPBACK | IFF_POINTOPOINT) == 0 else { return nil }
			var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
			guard getnameinfo(held, socklen_t(held.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
			return (String(cString: face.ifa_name), String(cString: host))
		}
	}

	static func addresses(_ state: Json) -> [String] {
		[state["local"] as? String, state["url"] as? String].compactMap { $0 }
	}

	static func note(_ state: Json, _ request: Request, _ code: Int, _ now: Double) {
		func flat(_ text: String) -> String { String(String.UnicodeScalarView(text.unicodeScalars.map { $0.properties.isWhitespace || $0.properties.generalCategory == .control ? "_" : $0 }.prefix(200))) }
		let line = [ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: now)), device(state, request).map(flat) ?? "-", flat(request.method), flat(redact(request.path)), String(code)].joined(separator: "\t") + "\n"
		try? FileManager.default.createDirectory(atPath: (audit as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
		let file = open(audit, O_WRONLY | O_APPEND | O_CREAT, 0o600)
		guard file >= 0 else { return }
		fchmod(file, 0o600)
		try? FileHandle(fileDescriptor: file, closeOnDealloc: true).write(contentsOf: Data(line.utf8))
	}

	static func parse(_ data: Data) -> Request? {
		guard let cut = data.range(of: Data("\r\n\r\n".utf8)), let head = String(data: data[..<cut.lowerBound], encoding: .utf8) else { return nil }
		let lines = head.components(separatedBy: "\r\n")
		let first = lines[0].split(separator: " ").map(String.init)
		guard first.count >= 2 else { return nil }
		var headers: [String: String] = [:]
		for line in lines.dropFirst() {
			guard let colon = line.firstIndex(of: ":") else { continue }
			headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
		}
		let rest = data[cut.upperBound...]
		let length = Int(headers["content-length"] ?? "0") ?? 0
		let over = max(length, rest.count) > most
		guard over || rest.count >= length else { return nil }
		let parts = URLComponents(string: first[1])
		var query: [String: String] = [:]
		for item in parts?.queryItems ?? [] {
			query[item.name] = item.value ?? ""
		}
		return Request(method: first[0], path: parts?.path ?? first[1], query: query, headers: headers, body: over ? [:] : (try? JSONSerialization.jsonObject(with: rest)) as? Json ?? [:], over: over)
	}

	static func reply(_ code: Int, _ body: Json) -> Data {
		let text = Base.text(body)
		let said = [200: "OK", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 413: "Content Too Large", 429: "Too Many Requests"][code] ?? "Error"
		return Data("HTTP/1.1 \(code) \(said)\r\nContent-Type: application/json\r\nContent-Length: \(text.utf8.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n\(text)".utf8)
	}

	static func machine() -> Json {
		let load = Load.read()
		let limits = Load.limits
		return ["name": Host.current().localizedName ?? "Mac", "cpu": Int(load.cpu), "memory": Int(load.memory), "battery": load.battery.map { Int($0) } ?? -1, "plugged": load.plugged,
			"level": load.level(limits), "over": load.over(limits), "projects": roots().map { ["root": $0, "name": ($0 as NSString).lastPathComponent] as Json }]
	}

	static func answer(_ request: Request, _ state: inout Json, _ now: Double) -> (code: Int, body: Json) {
		if request.over { return (413, ["error": "the request is larger than 256 KB"]) }
		if request.method == "POST", request.path == "/login" {
			guard let token = login(&state, request.body["code"] as? String ?? "", request.body["name"] as? String ?? "", now) else { return (401, ["error": "the code is wrong, used or older than ten minutes; slyed tunnel pair makes a new one"]) }
			return (200, ["token": token])
		}
		guard device(state, request) != nil else { return (401, ["error": "log in first"]) }
		let root = request.body["root"] as? String ?? ""
		switch (request.method, request.path) {
		case ("GET", "/state"):
			let used = Accounts.usage(fed())
			return (200, machine().merging(["account": redact(used.account), "meters": used.meters.map { ["id": $0.id, "value": Int($0.pct.rounded())] as Json }, "version": version, "tunnel": ["local": state["local"] as? String ?? "", "url": state["url"] as? String ?? ""] as Json]) { _, set in set })
		case ("POST", "/cli"):
			let args = request.body["args"] as? [String] ?? []
			guard let command = args.first, !barred.contains(command) else { return (403, ["error": "that command is not run from a device"]) }
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			let done = ran(args, root)
			return (200, ["code": Int(done.code), "out": redact(done.out)])
		case ("GET", "/board"):
			let root = request.query["root"] ?? ""
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			return (200, board(root).mapValues(scrub))
		case ("POST", "/prompt"):
			let text = request.body["text"] as? String ?? ""
			guard !text.isEmpty else { return (400, ["error": "the prompt is empty"]) }
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			var session = ""
			if let resume = request.body["resume"] as? String {
				let earlier = record(resume)
				guard !earlier.isEmpty else { return (404, ["error": "no such prompt"]) }
				guard earlier["root"] as? String == root else { return (403, ["error": "that prompt is of another project"]) }
				session = earlier["session"] as? String ?? ""
				guard !session.isEmpty else { return (409, ["error": "that prompt has no Claude session to continue"]) }
			}
			let id = secret(8)
			guard prompted(id, root, text, session, request.body["fork"] as? Bool ?? false) else { return (400, ["error": "claude did not start"]) }
			return (200, ["id": id])
		case ("POST", "/stop"):
			let id = request.body["id"] as? String ?? ""
			guard stopped(id) else { return (404, ["error": "no running prompt with that id"]) }
			return (200, ["ok": true])
		case ("GET", "/questions"):
			let root = request.query["root"] ?? ""
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			return (200, ["questions": pending(questions(root)).map { scrub($0.shown) }])
		case ("POST", "/answer"):
			let text = request.body["text"] as? String ?? ""
			guard !text.isEmpty, !["--withdrawn", "--done", "--dismissed", "--deleted"].contains(text) else { return (400, ["error": "the answer is empty or a flag"]) }
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			let id = request.body["id"] as? String ?? ""
			guard let asked = pending(questions(root)).first(where: { $0.shown["id"] as? String == id }) else { return (404, ["error": "no open question with that id"]) }
			let done = replied(["tasks", "answer", asked.ref, asked.label, text], root)
			guard done.code == 0 else { return (400, ["error": done.out.isEmpty ? "the answer was not recorded" : redact(done.out)]) }
			return (200, ["ok": true])
		case ("GET", "/prompt"):
			let id = (request.query["id"] ?? "").filter { $0.isHexDigit }
			guard !id.isEmpty, FileManager.default.fileExists(atPath: logs + "/" + id + ".log") else { return (404, ["error": "no such prompt"]) }
			let done = ended(id)
			let one = record(id)
			let raw = (try? Data(contentsOf: URL(fileURLWithPath: logs + "/" + id + ".log"))) ?? Data()
			let whole = done.isEmpty ? raw.prefix(raw.lastIndex(of: 10).map { $0 + 1 } ?? 0) : raw
			let text = Data(near(redact(String(decoding: whole, as: UTF8.self)), one["root"] as? String ?? "").utf8)
			let from = min(max(Int(request.query["from"] ?? "") ?? 0, 0), text.count)
			return (200, known(one).merging(["out": String(decoding: text.dropFirst(from), as: UTF8.self), "next": text.count, "done": !done.isEmpty, "code": Int(done) ?? 0, "tokens": one["tokens"] as? Json ?? ["in": 0, "out": 0] as Json]) { _, set in set })
		case ("GET", "/prompts"):
			let root = request.query["root"] ?? ""
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			return (200, ["prompts": history(root)])
		case ("POST", "/undo"):
			let id = (request.body["id"] as? String ?? "").filter { $0.isHexDigit }
			let one = record(id)
			guard let root = one["root"] as? String else { return (404, ["error": "no such prompt"]) }
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			guard Trees.top(root) != nil else { return (409, ["reason": "the project is not a git repository"]) }
			guard !ended(id).isEmpty else { return (409, ["reason": "the prompt is still running"]) }
			guard one["undone"] as? Bool != true else { return (409, ["reason": "it is already undone"]) }
			guard let before = one["before"] as? String, let after = one["after"] as? String, !before.isEmpty else { return (409, ["reason": "the trees of that turn were not kept"]) }
			let done = Trees.undo(root, before, after, logs + "/" + id + ".index")
			if let reason = done.reason { return (409, ["reason": redact(reason)]) }
			save(id, ["undone": true])
			return (200, ["files": done.files])
		case ("GET", "/sessions"):
			let root = request.query["root"] ?? ""
			guard roots().contains(root) else { return (403, ["error": "that folder is not a project on this machine"]) }
			return (200, ["sessions": within([root]).map(shown)])
		case ("GET", "/session"):
			guard let one = within(roots()).first(where: { $0.id == request.query["id"] }) else { return (404, ["error": "no running session with that id"]) }
			let raw = (try? Data(contentsOf: URL(fileURLWithPath: transcript(one.id)))) ?? Data()
			let lines = Agents.said(String(decoding: raw.prefix(raw.lastIndex(of: 10).map { $0 + 1 } ?? 0), as: UTF8.self))
			let from = min(max(Int(request.query["from"] ?? "") ?? 0, 0), lines.count)
			return (200, ["lines": lines.dropFirst(from).map { near(redact($0), one.dir) }, "next": lines.count])
		case ("POST", "/tell"):
			let text = request.body["text"] as? String ?? ""
			guard !text.isEmpty else { return (400, ["error": "the text is empty"]) }
			guard let one = within(roots()).first(where: { $0.id == request.body["id"] as? String }) else { return (404, ["error": "no running session with that id"]) }
			guard !one.socket.isEmpty, told(one.socket, text) else { return (400, ["error": "that session takes no message, nothing sent"]) }
			return (200, ["ok": true])
		default:
			return (404, ["error": "no such path"])
		}
	}

	static func serve(_ connection: NWConnection, _ got: Data = Data()) {
		connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, ended, failed in
			let all = got + (data ?? Data())
			guard let request = parse(all) else {
				if ended || failed != nil || all.count > 1 << 22 {
					connection.cancel()
				} else {
					serve(connection, all)
				}
				return
			}
			var state = held()
			let before = Base.text(state)
			var host = ""
			if case .hostPort(let from, _) = connection.endpoint {
				host = "\(from)"
			}
			let said = gated(request, &state, remote(host, request.headers["x-forwarded-for"]), &counts, Base.now)
			if Base.text(state) != before {
				keep(state)
			}
			note(state, request, said.code, Base.now)
			connection.send(content: reply(said.code, said.body), completion: .contentProcessed { _ in connection.cancel() })
		}
	}

	static func on(_ only: Bool) -> Int32 {
		let remote = !only && Base.run("ngrok", ["version"]).code == 0 && Base.run("ngrok", ["config", "check"]).code == 0
		let wanted = NWEndpoint.Port(rawValue: UInt16(exactly: Tools.number("tunnel.port")) ?? 0) ?? .any
		let parameters = NWParameters.tcp
		parameters.allowLocalEndpointReuse = true
		guard let listener = try? NWListener(using: parameters, on: wanted) else { return Base.fail("tunnel: no local port to listen on") }
		let work = DispatchQueue(label: "no.slytech.slyed.tunnel")
		let ngrok = Process()
		var ready = false
		var code = ""
		var last = ""
		func offer() {
			Base.say("tunnel: a device logs in with the code \(code) within ten minutes")
		}
		func forward(_ port: UInt16) {
			let out = Pipe()
			ngrok.executableURL = URL(fileURLWithPath: "/usr/bin/env")
			ngrok.arguments = ["ngrok", "http", "\(port)", "--log", "stdout", "--log-format", "json"]
			ngrok.environment = Base.tools()
			ngrok.standardOutput = out
			ngrok.standardError = FileHandle.nullDevice
			ngrok.terminationHandler = { _ in
				work.async {
					var state = held()
					let shown = state["url"] != nil
					state["url"] = nil
					keep(state)
					Base.say("tunnel: ngrok stopped" + (last.isEmpty ? "" : ": " + last) + "; this Mac is reachable on this network only")
					if !shown {
						offer()
					}
				}
			}
			guard (try? ngrok.run()) != nil else {
				Base.say("tunnel: ngrok did not start; this Mac is reachable on this network only")
				return offer()
			}
			Thread.detachNewThread {
				var held = Data()
				while true {
					let data = out.fileHandleForReading.availableData
					guard !data.isEmpty else { return }
					held += data
					while let cut = held.firstIndex(of: 10) {
						let line = (try? JSONSerialization.jsonObject(with: held[..<cut])) as? Json ?? [:]
						held = Data(held[held.index(after: cut)...])
						work.async {
							if let said = line["err"] as? String, said != "<nil>" {
								last = said
							}
							guard let url = line["url"] as? String, url.hasPrefix("https://") else { return }
							var state = Tunnel.held()
							guard state["url"] as? String != url else { return }
							state["url"] = url
							keep(state)
							Base.say("tunnel: this machine is at \(url)")
							offer()
						}
					}
				}
			}
		}
		func leave() {
			if ngrok.isRunning {
				ngrok.terminationHandler = nil
				ngrok.terminate()
			}
			var state = held()
			state["url"] = nil
			state["local"] = nil
			state["pid"] = nil
			keep(state)
		}
		listener.newConnectionHandler = { connection in
			connection.start(queue: work)
			serve(connection)
		}
		listener.stateUpdateHandler = { update in
			switch update {
			case .ready:
				guard !ready, let port = listener.port?.rawValue else { return }
				ready = true
				let local = "http://\(lan(faces()) ?? "127.0.0.1"):\(port)"
				var state = held()
				state["url"] = nil
				state["local"] = local
				state["pid"] = Int(ProcessInfo.processInfo.processIdentifier)
				code = pair(&state, Base.now)
				keep(state)
				Base.say("tunnel: this machine is at \(local) on this network")
				if remote {
					forward(port)
				} else {
					if !only {
						Base.say("tunnel: ngrok is not logged in, so this Mac is reachable on this network only")
					}
					offer()
				}
			case .failed(let error), .waiting(let error):
				if ready {
					leave()
				}
				exit(Base.fail("tunnel: the port is not to be had: \(error)"))
			default:
				break
			}
		}
		signal(SIGINT, SIG_IGN)
		signal(SIGTERM, SIG_IGN)
		let stops = [SIGINT, SIGTERM].map { DispatchSource.makeSignalSource(signal: $0, queue: work) }
		for stop in stops {
			stop.setEventHandler {
				leave()
				exit(0)
			}
			stop.resume()
		}
		listener.start(queue: work)
		dispatchMain()
	}

	static func run(_ args: [String]) -> Int32 {
		var state = held()
		switch args.first ?? "" {
		case "login":
			guard args.count == 2 else { return Base.fail(usage, 2) }
			let done = Base.run("ngrok", ["config", "add-authtoken", args[1]])
			guard done.code == 0 else { return Base.fail("tunnel: ngrok did not take the authtoken") }
			Base.say("tunnel: ngrok is logged in")
			return 0
		case "on":
			let flags = Array(args.dropFirst())
			guard flags.isEmpty || flags == ["--local"] else { return Base.fail(usage, 2) }
			if let pid = state["pid"] as? Int, kill(pid_t(pid), 0) == 0 { return Base.fail("tunnel: already on at " + addresses(state).joined(separator: " and ")) }
			return on(!flags.isEmpty)
		case "off":
			guard let pid = state["pid"] as? Int, kill(pid_t(pid), SIGTERM) == 0 else { return Base.fail("tunnel: not on") }
			Base.say("tunnel: off")
			return 0
		case "pair":
			guard let pid = state["pid"] as? Int, kill(pid_t(pid), 0) == 0 else { return Base.fail("tunnel: not on; slyed tunnel on") }
			let code = pair(&state, Base.now)
			keep(state)
			Base.say("tunnel: a device logs in at \(addresses(state).joined(separator: " or ")) with the code \(code) within ten minutes")
			return 0
		case "forget":
			guard args.count == 2 else { return Base.fail(usage, 2) }
			let devices = state["devices"] as? [Json] ?? []
			guard devices.contains(where: { $0["name"] as? String == args[1] }) else { return Base.fail("tunnel: no device named \(args[1])") }
			state["devices"] = devices.filter { $0["name"] as? String != args[1] }
			keep(state)
			Base.say("tunnel: \(args[1]) is logged out")
			return 0
		case "status", "":
			let live = (state["pid"] as? Int).map { kill(pid_t($0), 0) == 0 } ?? false
			Base.say("tunnel: " + (live ? "on at " + addresses(state).joined(separator: " and ") : "off"))
			for device in state["devices"] as? [Json] ?? [] {
				Base.say("device: \(device["name"] as? String ?? "") since \(device["at"] as? String ?? "")")
			}
			return 0
		default:
			return Base.fail(usage, 2)
		}
	}
}
