import Foundation
import Testing
@testable import Core
@testable import Kit
import Network

@Suite(.serialized) struct TunnelTests {
	func asked(_ method: String, _ path: String, _ body: Json = [:], token: String = "") -> Tunnel.Request {
		let text = Base.text(body)
		let head = "\(method) \(path) HTTP/1.1\r\nHost: x\r\n" + (token.isEmpty ? "" : "Authorization: Bearer \(token)\r\n") + "Content-Length: \(text.utf8.count)\r\n\r\n"
		return Tunnel.parse(Data((head + text).utf8))!
	}

	func paired(_ state: inout Json) -> String {
		let code = Tunnel.pair(&state, 100)
		return Tunnel.answer(asked("POST", "/login", ["code": code, "name": "phone"]), &state, 101).body["token"] as? String ?? ""
	}

	@Test func aRequestIsReadOnlyWhenItsWholeBodyHasArrived() {
		#expect(Tunnel.parse(Data("POST /cli HTTP/1.1\r\nContent-Length: 20\r\n\r\n{\"a\":".utf8)) == nil)
		let whole = asked("GET", "/prompt?id=ab12", token: "t")
		#expect(whole.path == "/prompt")
		#expect(whole.query["id"] == "ab12")
		#expect(whole.headers["authorization"] == "Bearer t")
	}

	@Test func theCodeLogsOneDeviceInOnceAndTheTokenIsKeptOnlyAsItsHash() {
		var state: Json = [:]
		let code = Tunnel.pair(&state, 100)
		let first = Tunnel.answer(asked("POST", "/login", ["code": code.uppercased(), "name": "phone"]), &state, 101)
		let token = first.body["token"] as? String ?? ""
		#expect(first.code == 200)
		#expect(token.count == 64)
		#expect(!Base.text(state).contains(token))
		#expect((state["devices"] as? [Json])?.first?["name"] as? String == "phone")
		#expect(Tunnel.answer(asked("POST", "/login", ["code": code]), &state, 102).code == 401)
	}

	@Test func aCodeIsRefusedWhenOldAndAfterFiveWrongTries() {
		var state: Json = [:]
		let code = Tunnel.pair(&state, 100)
		#expect(Tunnel.answer(asked("POST", "/login", ["code": code]), &state, 701).code == 401)
		let next = Tunnel.pair(&state, 100)
		for _ in 0..<5 {
			#expect(Tunnel.answer(asked("POST", "/login", ["code": "00000000"]), &state, 101).code == 401)
		}
		#expect(Tunnel.answer(asked("POST", "/login", ["code": next]), &state, 102).code == 401)
	}

	@Test func nothingIsAnsweredWithoutATokenOfALoggedInDeviceAndAForgottenDeviceIsOut() {
		var state: Json = [:]
		#expect(Tunnel.answer(asked("GET", "/state"), &state, 100).code == 401)
		#expect(Tunnel.answer(asked("GET", "/state", token: "nope"), &state, 100).code == 401)
		let token = paired(&state)
		#expect(Tunnel.answer(asked("GET", "/nowhere", token: token), &state, 102).code == 404)
		state["devices"] = [Json]()
		#expect(Tunnel.answer(asked("GET", "/nowhere", token: token), &state, 103).code == 401)
	}

	@Test func theListenerAnswersARealRequestOverTheLoopbackAndRefusesItWithoutAToken() async throws {
		let audit = Tunnel.audit
		Tunnel.audit = NSTemporaryDirectory() + "tunnel-" + UUID().uuidString
		defer {
			try? FileManager.default.removeItem(atPath: Tunnel.audit)
			Tunnel.audit = audit
		}
		let parameters = NWParameters.tcp
		parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
		let listener = try NWListener(using: parameters)
		defer { listener.cancel() }
		let work = DispatchQueue(label: "tunnel.test")
		listener.newConnectionHandler = { connection in
			connection.start(queue: work)
			Tunnel.serve(connection)
		}
		let port: UInt16 = await withCheckedContinuation { ready in
			listener.stateUpdateHandler = { state in
				if case .ready = state { ready.resume(returning: listener.port?.rawValue ?? 0) }
			}
			listener.start(queue: work)
		}
		var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/state")!)
		request.setValue("Bearer nope", forHTTPHeaderField: "Authorization")
		let (data, response) = try await URLSession.shared.data(for: request)
		#expect((response as? HTTPURLResponse)?.statusCode == 401)
		#expect((try JSONSerialization.jsonObject(with: data) as? Json)?["error"] as? String == "log in first")
		request.httpMethod = "POST"
		request.httpBody = Data(repeating: 97, count: Tunnel.most + 1)
		let (_, large) = try await URLSession.shared.data(for: request)
		#expect((large as? HTTPURLResponse)?.statusCode == 413)
		#expect(Base.read(Tunnel.audit).split(separator: "\n").map { $0.split(separator: "\t").dropFirst().joined(separator: " ") } == ["- GET /state 401", "- POST /state 413"])
	}

	@Test func aCommandRunsOnlyInAProjectOfThisMachineAndNeverOneThatIsBarred() {
		let roots = Tunnel.roots
		let ran = Tunnel.ran
		let prompted = Tunnel.prompted
		defer {
			Tunnel.roots = roots
			Tunnel.ran = ran
			Tunnel.prompted = prompted
		}
		var seen: [String] = []
		Tunnel.roots = { ["/work/app"] }
		Tunnel.ran = { args, root in
			seen.append(args.joined(separator: " ") + " in " + root)
			return (0, "board")
		}
		Tunnel.prompted = { _, root, text, _, _ in
			seen.append(text + " in " + root)
			return true
		}
		var state: Json = [:]
		let token = paired(&state)
		#expect(Tunnel.answer(asked("POST", "/cli", ["args": ["tunnel", "pair"], "root": "/work/app"], token: token), &state, 102).code == 403)
		#expect(Tunnel.answer(asked("POST", "/cli", ["args": ["tasks", "board"], "root": "/etc"], token: token), &state, 102).code == 403)
		let done = Tunnel.answer(asked("POST", "/cli", ["args": ["tasks", "board"], "root": "/work/app"], token: token), &state, 102)
		#expect(done.code == 200)
		#expect(done.body["out"] as? String == "board")
		#expect(Tunnel.answer(asked("POST", "/prompt", ["text": "fix it", "root": "/etc"], token: token), &state, 102).code == 403)
		#expect(Tunnel.answer(asked("POST", "/prompt", ["text": "", "root": "/work/app"], token: token), &state, 102).code == 400)
		#expect((Tunnel.answer(asked("POST", "/prompt", ["text": "fix it", "root": "/work/app"], token: token), &state, 102).body["id"] as? String)?.count == 16)
		#expect(seen == ["tasks board in /work/app", "fix it in /work/app"])
	}

	@Test func theBoardIsGivenOnlyForAProjectOfThisMachine() {
		let roots = Tunnel.roots
		let board = Tunnel.board
		defer {
			Tunnel.roots = roots
			Tunnel.board = board
		}
		Tunnel.roots = { ["/work/app"] }
		Tunnel.board = { root in ["tasks": [Json](), "events": [["at": "2026-01-01T00:00:00Z", "text": root] as Json], "waits": ["TOKEN=abc"]] }
		var state: Json = [:]
		let token = paired(&state)
		#expect(Tunnel.answer(asked("GET", "/board?root=/etc", token: token), &state, 102).code == 403)
		#expect(Tunnel.answer(asked("GET", "/board", token: token), &state, 102).code == 403)
		#expect(Tunnel.answer(asked("GET", "/board?root=/work/app"), &state, 102).code == 401)
		let done = Tunnel.answer(asked("GET", "/board?root=%2Fwork%2Fapp", token: token), &state, 102)
		#expect(done.code == 200)
		#expect((done.body["events"] as? [Any])?.compactMap { ($0 as? Json)?["text"] as? String } == ["/work/app"])
		#expect(done.body["waits"] as? [String] == ["TOKEN=[redacted]"])
	}

	@Test func theBoardHoldsTheTasksTheLatestRunsAndTheWaitsOfTheLoop() {
		let ran = Tunnel.ran
		defer { Tunnel.ran = ran }
		Tunnel.ran = { args, _ in
			switch args[1] {
			case "rows":
				return (0, Base.text([["id": "1", "title": "one", "status": "doing", "domain": "data", "tree": "x"], ["id": "2", "title": "two", "status": "done", "domain": "", "tree": ""]]))
			case "runs":
				let early = (0..<30).map { Base.text(["role": "tester", "task": "", "plan": "3", "start": String(format: "2026-01-01T00:00:%02d.000Z", $0), "end": String(format: "2026-01-01T00:01:%02d.000Z", $0), "outcome": "ok"]) }
				return (0, (early + [Base.text(["role": "worker", "task": "1", "start": "2026-01-02T00:00:00.000Z", "end": "", "outcome": ""])]).joined(separator: "\n"))
			default:
				return (0, "loop\t/work/app\ton\nwaits\n  all 2 worker slots are busy\nrunning\n  worker\n")
			}
		}
		let made = Tunnel.board("/work/app")
		let tasks = made["tasks"] as? [Json] ?? []
		#expect(tasks.count == 1)
		#expect(tasks.first as? [String: String] == ["id": "1", "title": "one", "state": "doing", "lane": "data", "agent": "worker"])
		let events = (made["events"] as? [Json] ?? []).compactMap { $0 as? [String: String] }
		#expect(events.count == 40)
		#expect(events.first == ["at": "2026-01-02T00:00:00.000Z", "text": "worker started on task 1"])
		#expect(events.dropFirst().first?["text"] == "tester ended on plan 3: ok")
		#expect(made["waits"] as? [String] == ["all 2 worker slots are busy"])
	}

	@Test func aPromptIsReadOnFromTheOffsetItGaveAndOnlyInWholeLinesWhileItRuns() throws {
		let id = Tunnel.secret(8)
		let log = Tunnel.logs + "/" + id + ".log"
		let done = Tunnel.logs + "/" + id + ".done"
		try FileManager.default.createDirectory(atPath: Tunnel.logs, withIntermediateDirectories: true)
		defer {
			try? FileManager.default.removeItem(atPath: log)
			try? FileManager.default.removeItem(atPath: done)
		}
		var state: Json = [:]
		let token = paired(&state)
		func read(_ from: String) -> Json {
			Tunnel.answer(asked("GET", "/prompt?id=\(id)\(from)", token: token), &state, 102).body
		}
		Base.write(log, "one\nAPI_KEY=ab")
		let first = read("")
		#expect(first["out"] as? String == "one\n")
		#expect(first["next"] as? Int == 4)
		Base.write(log, "one\nAPI_KEY=abcdef\ntwo")
		Base.write(done, "0\n")
		let rest = read("&from=4")
		#expect(rest["out"] as? String == "API_KEY=[redacted]\ntwo")
		#expect(rest["next"] as? Int == 26)
		#expect(read("&from=26")["out"] as? String == "")
		#expect(read("")["out"] as? String == "one\nAPI_KEY=[redacted]\ntwo")
	}

	@Test func secretsLeaveAsRedactedAndOrdinaryTextAsItIs() {
		for secret in ["sk-ant-" + "a1B2c3D4e5F6g7H8", "ghp_" + "a1B2c3D4e5F6g7H8i9J0", "xoxb-" + "1234567890-abcdef", "AKIA" + "ABCDEFGHIJKLMNOP"] {
			#expect(Tunnel.redact("key (\(secret)) here") == "key ([redacted]) here")
		}
		#expect(Tunnel.redact("Authorization: Bearer abc.def-ghi") == "Authorization: Bearer [redacted]")
		#expect(Tunnel.redact("export GITHUB_TOKEN=abc def\nmy_password=x\nPATH=/bin") == "export GITHUB_TOKEN=[redacted]\nmy_password=[redacted]\nPATH=/bin")
		#expect(Tunnel.redact("a\n-----BEGIN RSA PRIVATE KEY-----\nMIIE\n-----END RSA PRIVATE KEY-----\nb") == "a\n[redacted]\nb")
		#expect(Tunnel.redact("-----BEGIN PRIVATE KEY-----\nMIIE") == "[redacted]")
		let plain = "task-0123456789abcdefgh ghost the token is held, let token = secret(32)"
		#expect(Tunnel.redact(plain) == plain)
		let ran = Tunnel.ran
		let roots = Tunnel.roots
		defer {
			Tunnel.ran = ran
			Tunnel.roots = roots
		}
		Tunnel.roots = { ["/work/app"] }
		Tunnel.ran = { _, _ in (0, "SECRET=abc") }
		var state: Json = [:]
		let token = paired(&state)
		#expect(Tunnel.answer(asked("POST", "/cli", ["args": ["tasks"], "root": "/work/app"], token: token), &state, 102).body["out"] as? String == "SECRET=[redacted]")
	}

	@Test func everyRequestIsNotedWithTheDeviceOfItsTokenAndNothingItSaid() throws {
		let audit = Tunnel.audit
		Tunnel.audit = NSTemporaryDirectory() + "tunnel-" + UUID().uuidString
		defer {
			try? FileManager.default.removeItem(atPath: Tunnel.audit)
			Tunnel.audit = audit
		}
		var state: Json = [:]
		let token = paired(&state)
		Tunnel.note(state, asked("POST", "/prompt?id=ab", ["text": "private words", "name": "liar"], token: token), 200, 0)
		Tunnel.note(state, asked("GET", "/state%0Aforged", token: "nope"), 401, 0)
		let held = Base.read(Tunnel.audit)
		#expect(held == "1970-01-01T00:00:00Z\tphone\tPOST\t/prompt\t200\n1970-01-01T00:00:00Z\t-\tGET\t/state_forged\t401\n")
		#expect((try FileManager.default.attributesOfItem(atPath: Tunnel.audit)[.posixPermissions] as? Int) == 0o600)
	}

	@Test func aBodyOverTheLimitIsRefusedBeforeItHasArrived() {
		var state: Json = [:]
		let early = Tunnel.parse(Data("POST /login HTTP/1.1\r\nContent-Length: \(Tunnel.most + 1)\r\n\r\n".utf8))!
		#expect(Tunnel.answer(early, &state, 100).code == 413)
		#expect(String(decoding: Tunnel.reply(413, [:]), as: UTF8.self).hasPrefix("HTTP/1.1 413 Content Too Large\r\n"))
		#expect(Tunnel.parse(Data("POST /login HTTP/1.1\r\nContent-Length: \(Tunnel.most)\r\n\r\n".utf8)) == nil)
	}

	@Test func moreThanTwentyRefusalsInAMinuteShutOneAddressOutForAMinute() {
		var state: Json = [:]
		var counts: [String: Tunnel.Count] = [:]
		let roots = Tunnel.roots
		defer { Tunnel.roots = roots }
		Tunnel.roots = { [] }
		let token = paired(&state)
		func code(_ from: String, _ given: String, _ now: Double) -> Int {
			Tunnel.gated(asked("GET", "/nowhere", token: given), &state, from, &counts, now).code
		}
		for at in 0..<20 {
			#expect(code("10.0.0.2", "nope", 100 + Double(at)) == 401)
		}
		#expect(code("10.0.0.2", token, 120) == 404)
		#expect(code("10.0.0.2", "nope", 121) == 401)
		#expect(code("10.0.0.2", token, 122) == 429)
		#expect(code("10.0.0.3", token, 122) == 404)
		#expect(code("10.0.0.2", token, 182) == 404)
		for at in 0..<40 {
			#expect(code("10.0.0.4", "nope", 1000 + Double(at) * 4) == 401)
		}
		#expect(String(decoding: Tunnel.reply(429, [:]), as: UTF8.self).hasPrefix("HTTP/1.1 429 Too Many Requests\r\n"))
	}

	@Test func theAddressCountedIsTheForwardedOneOnlyWhenItComesThroughThisMachine() {
		#expect(Tunnel.remote("192.168.1.9", "1.2.3.4") == "192.168.1.9")
		#expect(Tunnel.remote("127.0.0.1", "9.9.9.9, 1.2.3.4") == "1.2.3.4")
		#expect(Tunnel.remote("::ffff:127.0.0.1", nil) == "::ffff:127.0.0.1")
		#expect(Tunnel.remote("::1%lo0", "1.2.3.4") == "1.2.3.4")
	}

	@Test func theLocalAddressIsTheFirstEthernetOneAndNeverALoopbackOrSelfGivenOne() {
		#expect(Tunnel.lan([("lo0", "127.0.0.1"), ("bridge0", "10.1.1.1"), ("en5", "169.254.3.4"), ("en1", "192.168.1.3"), ("en0", "192.168.1.2")]) == "192.168.1.2")
		#expect(Tunnel.lan([("bridge0", "10.1.1.1")]) == "10.1.1.1")
		#expect(Tunnel.lan([("lo0", "127.0.0.1")]) == nil)
		#expect(Tunnel.addresses(["local": "http://a:1", "url": "https://b"]) == ["http://a:1", "https://b"])
		#expect(Tunnel.addresses(["local": "http://a:1"]) == ["http://a:1"])
	}

	@Test func theStateNamesTheVersionAndBothAddresses() {
		let roots = Tunnel.roots
		let fed = Tunnel.fed
		defer {
			Tunnel.roots = roots
			Tunnel.fed = fed
		}
		Tunnel.roots = { ["/work/app"] }
		Tunnel.fed = { "" }
		var state: Json = [:]
		let token = paired(&state)
		state["local"] = "http://192.168.1.2:5000"
		let done = Tunnel.answer(asked("GET", "/state", token: token), &state, 102).body
		#expect(done["version"] as? String == Tunnel.version)
		#expect(done["tunnel"] as? [String: String] == ["local": "http://192.168.1.2:5000", "url": ""])
		#expect(done["account"] as? String == "")
		#expect((done["meters"] as? [Any])?.isEmpty == true)
		Tunnel.fed = { Base.text(["accounts": [["active": false, "name": "other"] as Json, ["active": true, "name": "Ann Bo", "email": "a@b.no", "five": ["pct": 41.6], "fable": ["pct": 3.0]] as Json]]) }
		let used = Tunnel.answer(asked("GET", "/state", token: token), &state, 103).body
		#expect(used["account"] as? String == "Ann Bo · a@b.no")
		#expect((used["meters"] as? [Json])?.compactMap { $0["id"] as? String } == ["5h", "fable"])
		#expect((used["meters"] as? [Json])?.compactMap { $0["value"] as? Int } == [42, 3])
	}

	@Test func theOpenQuestionsOfAProjectAreListedAndAnsweredThroughTheTasksCommand() {
		let roots = Tunnel.roots
		let questions = Tunnel.questions
		let replied = Tunnel.replied
		defer {
			Tunnel.roots = roots
			Tunnel.questions = questions
			Tunnel.replied = replied
		}
		var seen: [[String]] = []
		var exit: Int32 = 0
		Tunnel.roots = { ["/work/app"] }
		Tunnel.questions = { _ in
			[["task": "7", "label": "Q1", "kind": "feature", "text": "which?", "shape": "text", "status": "pending", "options": ["a", "b", "c"], "choices": [String]()],
				["task": "abc-def", "label": "Q2", "kind": "session", "text": "TOKEN=abc", "shape": "yes-no", "status": "pending"],
				["task": "7", "label": "Q3", "kind": "feature", "text": "one of", "shape": "choice", "status": "pending", "choices": ["x", "y"]],
				["task": "7", "label": "Q4", "kind": "feature", "text": "old", "shape": "text", "status": "answered"],
				["task": "7", "label": "Q5", "kind": "feature", "text": "later", "shape": "text", "status": "skipped"],
				["task": "7", "label": "T1", "kind": "feature", "text": "run it", "shape": "todo", "status": "pending"]]
		}
		Tunnel.replied = { args, root in
			seen.append(args + [root])
			return (exit, "")
		}
		var state: Json = [:]
		let token = paired(&state)
		let listed = Tunnel.answer(asked("GET", "/questions?root=/work/app", token: token), &state, 102)
		let rows = listed.body["questions"] as? [Json] ?? []
		#expect(listed.code == 200)
		#expect(rows.compactMap { $0["id"] as? String } == ["7:Q1", "abc-def:Q2", "7:Q3"])
		#expect(rows.compactMap { $0["task"] as? String } == ["7", "", "7"])
		#expect(rows.compactMap { $0["options"] as? [String] } == [["a", "b", "c"], ["yes", "no"], ["x", "y"]])
		#expect(rows.dropFirst().first?["text"] as? String == "TOKEN=[redacted]")
		#expect(Tunnel.answer(asked("GET", "/questions?root=/etc", token: token), &state, 102).code == 403)
		func send(_ id: String, _ text: String, _ root: String = "/work/app") -> Int {
			Tunnel.answer(asked("POST", "/answer", ["root": root, "id": id, "text": text], token: token), &state, 102).code
		}
		#expect(send("abc-def:Q2", "yes") == 200)
		#expect(send("7:Q4", "yes") == 404)
		#expect(send("7:T1", "yes") == 404)
		#expect(send("7:Q1", "") == 400)
		#expect(send("7:Q1", "--deleted") == 400)
		#expect(send("7:Q1", "a", "/etc") == 403)
		#expect(seen == [["tasks", "answer", "abc-def", "Q2", "yes", "/work/app"]])
		exit = 3
		#expect(send("7:Q1", "a") == 400)
	}

	@Test func aRunningPromptIsStoppedOnceAndMarkedDoneWithItsExitCode() async throws {
		let id = Tunnel.secret(8)
		let done = Tunnel.logs + "/" + id + ".done"
		try FileManager.default.createDirectory(atPath: Tunnel.logs, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(atPath: done) }
		var state: Json = [:]
		let token = paired(&state)
		let task = Process()
		let held = Pipe()
		task.executableURL = URL(fileURLWithPath: "/bin/cat")
		task.standardInput = held
		task.standardOutput = FileHandle.nullDevice
		var codes: [Int] = []
		await withCheckedContinuation { (ended: CheckedContinuation<Void, Never>) in
			#expect(Tunnel.launch(id, task, ended: { ended.resume() }))
			codes.append(Tunnel.answer(asked("POST", "/stop", ["id": id], token: token), &state, 102).code)
		}
		#expect(codes == [200])
		#expect(Base.read(done) == "15\n")
		#expect(Tunnel.answer(asked("POST", "/stop", ["id": id], token: token), &state, 103).code == 404)
		#expect(Tunnel.answer(asked("POST", "/stop", [:], token: token), &state, 103).code == 404)
	}

	func repository(_ files: [String: String]) throws -> String {
		let made = NSTemporaryDirectory() + "tunnel-repo-" + UUID().uuidString
		try FileManager.default.createDirectory(atPath: made, withIntermediateDirectories: true)
		#expect(Base.run("/usr/bin/git", ["-C", made, "init", "-q"]).code == 0)
		for (name, text) in files {
			Base.write(made + "/" + name, text)
		}
		return made
	}

	func forget(_ ids: [String]) {
		for id in ids {
			for end in [".log", ".json", ".done", ".index"] {
				try? FileManager.default.removeItem(atPath: Tunnel.logs + "/" + id + end)
			}
		}
	}

	func finished(_ id: String) async throws {
		for _ in 0..<600 where Tunnel.ended(id).isEmpty {
			try await Task.sleep(nanoseconds: 50_000_000)
		}
		#expect(Tunnel.ended(id) == "0")
	}

	@Test func theStreamIsReadAsTextAndToolLinesWithItsSessionCostAndTokens() {
		var turn = Turn()
		let lines = [
			Base.text(["type": "system", "subtype": "init", "session_id": "s1"]),
			"warned on the side",
			Base.text(["type": "assistant", "session_id": "s1", "message": ["content": [["type": "thinking", "thinking": "hm"], ["type": "text", "text": "Looking."], ["type": "tool_use", "name": "Bash", "input": ["command": "ls\npwd"]]]]]),
			Base.text(["type": "assistant", "parent_tool_use_id": "t1", "message": ["content": [["type": "text", "text": "inner"]]]]),
			Base.text(["type": "result", "subtype": "success", "is_error": false, "session_id": "s1", "total_cost_usd": 0.25, "result": "Looking.", "usage": ["input_tokens": 1, "cache_creation_input_tokens": 2, "cache_read_input_tokens": 3, "output_tokens": 4]]),
		].joined(separator: "\n")
		let whole = Data(lines.utf8)
		var said = ""
		for at in stride(from: 0, to: whole.count, by: 7) {
			said += turn.read(Data(whole[at..<min(at + 7, whole.count)]))
		}
		said += turn.end()
		#expect(said == "warned on the side\nLooking.\n· Bash ls\n")
		#expect(turn.session == "s1")
		#expect(turn.cost == 0.25)
		#expect(turn.input == 6)
		#expect(turn.output == 4)
	}

	@Test func claudeContinuesOrForksTheSessionItIsGiven() {
		let plain = ["claude", "-p", "go", "--permission-mode", "acceptEdits", "--output-format", "stream-json", "--verbose"]
		#expect(Tunnel.command("go", "", true) == plain)
		#expect(Tunnel.command("go", "s1", false) == plain + ["--resume", "s1"])
		#expect(Tunnel.command("go", "s1", true) == plain + ["--resume", "s1", "--fork-session"])
	}

	@Test func aTurnIsKeptListedContinuedAndUndoneWithoutTouchingTheIndex() async throws {
		let root = try repository([".gitignore": "secret.txt\n", "changed": "before\n", "moved": "gone\n", "secret.txt": "one\n", "staged": "a\n"])
		#expect(Base.run("/usr/bin/git", ["-C", root, "add", "staged"]).code == 0)
		let index = Base.run("/usr/bin/git", ["-C", root, "ls-files", "--stage"]).out
		let roots = Tunnel.roots
		let command = Tunnel.command
		var ids: [String] = []
		defer {
			Tunnel.roots = roots
			Tunnel.command = command
			forget(ids)
			try? FileManager.default.removeItem(atPath: root)
		}
		Tunnel.roots = { [root, "/work/app"] }
		var seen: [[String]] = []
		let stream = [
			Base.text(["type": "system", "subtype": "init", "session_id": "s-9"]),
			Base.text(["type": "assistant", "message": ["content": [["type": "text", "text": "TOKEN=abc"]]]]),
			Base.text(["type": "result", "session_id": "s-9", "total_cost_usd": 0.5, "usage": ["input_tokens": 7, "output_tokens": 8]]),
		].joined(separator: "\n")
		Tunnel.command = { text, session, fork in
			seen.append([text, session, String(fork)])
			return ["/bin/sh", "-c", "echo after > changed; mkdir -p new/deep; test -f moved && mv moved new/deep/created; echo two > secret.txt; printf '%s\\n' \"$0\"", stream]
		}
		var state: Json = [:]
		let token = paired(&state)
		func post(_ path: String, _ body: Json) -> (code: Int, body: Json) {
			Tunnel.answer(asked("POST", path, body, token: token), &state, 102)
		}
		let id = post("/prompt", ["root": root, "text": "PASSWORD=x"]).body["id"] as? String ?? ""
		ids.append(id)
		try await finished(id)
		let got = Tunnel.answer(asked("GET", "/prompt?id=\(id)", token: token), &state, 102).body
		#expect(got["out"] as? String == "TOKEN=[redacted]\n")
		#expect(got["session"] as? String == "s-9")
		#expect(got["cost"] as? Double == 0.5)
		#expect(got["tokens"] as? [String: Int] == ["in": 7, "out": 8])
		#expect(got["undone"] as? Bool == false)
		#expect(got["files"] as? Int == 3)
		#expect(Base.run("/usr/bin/git", ["-C", root, "ls-files", "--stage"]).out == index)
		#expect(!FileManager.default.fileExists(atPath: Tunnel.logs + "/" + id + ".index"))
		#expect(post("/prompt", ["root": root, "text": "more", "resume": "ffff"]).code == 404)
		#expect(post("/prompt", ["root": "/work/app", "text": "more", "resume": id]).code == 403)
		#expect(post("/undo", ["id": "ffff"]).code == 404)
		let undone = post("/undo", ["id": id])
		#expect(undone.code == 200)
		#expect(undone.body["files"] as? Int == 3)
		#expect(Base.read(root + "/changed") == "before\n")
		#expect(Base.read(root + "/moved") == "gone\n")
		#expect(Base.read(root + "/secret.txt") == "two\n")
		#expect(!FileManager.default.fileExists(atPath: root + "/new"))
		#expect(Base.run("/usr/bin/git", ["-C", root, "ls-files", "--stage"]).out == index)
		#expect(post("/undo", ["id": id]).body["reason"] as? String == "it is already undone")
		let next = post("/prompt", ["root": root, "text": "again", "resume": id, "fork": true]).body["id"] as? String ?? ""
		ids.append(next)
		try await finished(next)
		#expect(seen == [["PASSWORD=x", "", "false"], ["again", "s-9", "true"]])
		let listed = Tunnel.answer(asked("GET", "/prompts?root=\(root)", token: token), &state, 102).body["prompts"] as? [Json] ?? []
		#expect(listed.compactMap { $0["id"] as? String } == [next, id])
		#expect(listed.compactMap { $0["text"] as? String } == ["again", "PASSWORD=[redacted]"])
		#expect(listed.compactMap { $0["undone"] as? Bool } == [false, true])
		#expect(listed.compactMap { $0["done"] as? Bool } == [true, true])
		#expect(listed.compactMap { $0["code"] as? Int } == [0, 0])
		#expect(Tunnel.answer(asked("GET", "/prompts?root=/etc", token: token), &state, 102).code == 403)
	}

	@Test func aTurnIsNotUndoneWhileItRunsOrOverLaterWork() throws {
		let root = try repository(["changed": "before\n", "deleted": "gone\n"])
		let roots = Tunnel.roots
		let id = Tunnel.secret(8)
		defer {
			Tunnel.roots = roots
			forget([id])
			try? FileManager.default.removeItem(atPath: root)
		}
		Tunnel.roots = { [root] }
		var state: Json = [:]
		let token = paired(&state)
		func undo() -> (code: Int, body: Json) {
			Tunnel.answer(asked("POST", "/undo", ["id": id], token: token), &state, 102)
		}
		try FileManager.default.createDirectory(atPath: Tunnel.logs, withIntermediateDirectories: true)
		Tunnel.opened(id, root, "go")
		Base.write(root + "/changed", "after\n")
		Base.write(root + "/created", "made\n")
		try FileManager.default.removeItem(atPath: root + "/deleted")
		#expect(undo().body["reason"] as? String == "the prompt is still running")
		Tunnel.closed(id)
		Base.write(Tunnel.logs + "/" + id + ".done", "0\n")
		for (name, later, back) in [("changed", "later\n", "after\n"), ("created", "later\n", "made\n"), ("deleted", "later\n", "")] {
			Base.write(root + "/" + name, later)
			let refused = undo()
			#expect(refused.code == 409)
			#expect(refused.body["reason"] as? String == name + " changed after the turn")
			#expect(Base.read(root + "/" + name) == later)
			if back.isEmpty {
				try FileManager.default.removeItem(atPath: root + "/" + name)
			} else {
				Base.write(root + "/" + name, back)
			}
		}
		Base.write(root + "/elsewhere", "kept\n")
		#expect(undo().body["files"] as? Int == 3)
		#expect(Base.read(root + "/elsewhere") == "kept\n")
		#expect(Base.read(root + "/changed") == "before\n")
		#expect(Base.read(root + "/deleted") == "gone\n")
		#expect(!FileManager.default.fileExists(atPath: root + "/created"))
	}

	@Test func aFolderThatIsNoRepositoryRunsPromptsAndSaysThereIsNothingToUndo() async throws {
		let root = NSTemporaryDirectory() + "tunnel-plain-" + UUID().uuidString
		try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
		let roots = Tunnel.roots
		let command = Tunnel.command
		var ids: [String] = []
		defer {
			Tunnel.roots = roots
			Tunnel.command = command
			forget(ids)
			try? FileManager.default.removeItem(atPath: root)
		}
		Tunnel.roots = { [root] }
		Tunnel.command = { _, _, _ in ["/bin/sh", "-c", "echo plain; echo x > made"] }
		var state: Json = [:]
		let token = paired(&state)
		let id = Tunnel.answer(asked("POST", "/prompt", ["root": root, "text": "go"], token: token), &state, 102).body["id"] as? String ?? ""
		ids.append(id)
		try await finished(id)
		let got = Tunnel.answer(asked("GET", "/prompt?id=\(id)", token: token), &state, 102).body
		#expect(got["out"] as? String == "plain\n")
		#expect(got["session"] as? String == "")
		#expect(got["files"] as? Int == 0)
		let refused = Tunnel.answer(asked("POST", "/undo", ["id": id], token: token), &state, 102)
		#expect(refused.code == 409)
		#expect(refused.body["reason"] as? String == "the project is not a git repository")
		#expect(Tunnel.answer(asked("POST", "/prompt", ["root": root, "text": "on", "resume": id], token: token), &state, 102).code == 409)
	}

	@Test func theRunningSessionsOfAProjectAreListedReadAndTold() {
		let roots = Tunnel.roots
		let sessions = Tunnel.sessions
		let transcript = Tunnel.transcript
		let told = Tunnel.told
		let log = NSTemporaryDirectory() + "tunnel-session-" + UUID().uuidString
		defer {
			Tunnel.roots = roots
			Tunnel.sessions = sessions
			Tunnel.transcript = transcript
			Tunnel.told = told
			try? FileManager.default.removeItem(atPath: log)
		}
		Base.write(log, [
			#"{"type":"user","message":{"content":"start"}}"#,
			#"{"type":"assistant","message":{"content":[{"type":"text","text":"Q1: which?\nTOKEN=abc"},{"type":"tool_use","name":"Read","input":{"file_path":"/a"}}]}}"#,
			#"{"type":"assistant","message":{"content":"#,
		].joined(separator: "\n"))
		Tunnel.roots = { ["/work/app"] }
		Tunnel.sessions = {
			[Agents.One(pid: 1, id: "a", name: "one", socket: "/s/a", dir: "/work/app/sub", status: "busy"),
				Agents.One(pid: 2, id: "b", name: "two", socket: "/s/b", dir: "/work/apple", status: "idle")]
		}
		Tunnel.transcript = { _ in log }
		var seen: [[String]] = []
		Tunnel.told = { socket, text in
			seen.append([socket, text])
			return true
		}
		var state: Json = [:]
		let token = paired(&state)
		func get(_ path: String) -> (code: Int, body: Json) {
			Tunnel.answer(asked("GET", path, token: token), &state, 102)
		}
		let listed = get("/sessions?root=/work/app").body["sessions"] as? [Json] ?? []
		#expect(listed.compactMap { $0["id"] as? String } == ["a"])
		#expect(listed.first?["state"] as? String == "blocked")
		#expect(listed.first?["why"] as? String == "Q1 has no answer, and work still runs in the background")
		#expect(listed.first?["last"] as? String == "Q1: which?\nTOKEN=[redacted]")
		#expect(listed.first?["questions"] as? [[String: String]] == [["label": "Q1", "text": "which?"]])
		#expect(get("/sessions?root=/etc").code == 403)
		#expect(get("/session?id=a").body["lines"] as? [String] == ["Q1: which?\nTOKEN=[redacted]", "· Read /a"])
		#expect(get("/session?id=a&from=1").body["lines"] as? [String] == ["· Read /a"])
		#expect(get("/session?id=a&from=9").body["next"] as? Int == 2)
		#expect(get("/session?id=b").code == 404)
		func tell(_ id: String, _ text: String) -> Int {
			Tunnel.answer(asked("POST", "/tell", ["id": id, "text": text], token: token), &state, 102).code
		}
		#expect(tell("a", "carry on") == 200)
		#expect(tell("b", "carry on") == 404)
		#expect(tell("a", "") == 400)
		#expect(Tunnel.answer(asked("POST", "/tell", ["id": "a", "text": "x"]), &state, 102).code == 401)
		#expect(seen == [["/s/a", "carry on"]])
	}
}
