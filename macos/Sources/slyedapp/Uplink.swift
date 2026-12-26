import AppKit
import CryptoKit
import Kit

final class Uplink: ObservableObject {
	static let shared = Uplink()

	@Published var url = ""
	@Published var local = ""
	@Published var live = false
	@Published var starting = false
	@Published var code = ""
	@Published var until = 0.0
	@Published var devices: [Paired] = []
	@Published var fault = ""
	@Published var busy = false
	private var child: Process?

	private init() {
		NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { [unowned self] _ in child?.terminate() }
	}

	func read() {
		let state = Base.json(Base.data + "/tunnel.json")
		let at = state["url"] as? String ?? ""
		let near = state["local"] as? String ?? ""
		let on = !(at + near).isEmpty && (state["pid"] as? Int).map { kill(pid_t($0), 0) == 0 } == true
		let open = state["code"] as? [String: Any]
		let end = open?["until"] as? Double ?? 0
		let held = SHA256.hash(data: Data(code.utf8)).map { String(format: "%02x", $0) }.joined()
		let valid = on && held == open?["hash"] as? String && end > Date().timeIntervalSince1970 && (open?["tries"] as? Int ?? 0) < 5
		let dates = ISO8601DateFormatter()
		let found = (state["devices"] as? [[String: Any]] ?? []).map { device in
			let name = device["name"] as? String ?? ""
			let at = device["at"] as? String ?? ""
			return Paired(id: device["hash"] as? String ?? name + at, name: name, at: dates.date(from: at))
		}
		if url != at { url = at }
		if local != near { local = near }
		if live != on { live = on }
		if on, starting { starting = false }
		if valid, until != end { until = end }
		if !valid, !code.isEmpty { code = "" }
		if devices != found { devices = found }
	}

	func start() {
		guard child == nil else { return }
		let task = Process()
		let out = Pipe()
		let err = Pipe()
		task.executableURL = URL(fileURLWithPath: slyedCli)
		task.arguments = ["tunnel", "on"]
		task.environment = tools()
		task.standardOutput = out
		task.standardError = err
		do {
			try task.run()
		} catch {
			fault = "slyed tunnel on did not start"
			return
		}
		child = task
		starting = true
		fault = ""
		DispatchQueue.global().async {
			var held = ""
			while true {
				let data = out.fileHandleForReading.availableData
				if data.isEmpty { break }
				held += String(decoding: data, as: UTF8.self)
				let found = Uplink.given(held)
				if !found.isEmpty {
					held = ""
					DispatchQueue.main.async {
						self.code = found
						self.read()
					}
				}
			}
			let said = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
			task.waitUntilExit()
			DispatchQueue.main.async {
				self.child = nil
				self.starting = false
				if task.terminationReason == .exit, task.terminationStatus != 0 {
					self.fault = said.isEmpty ? "slyed tunnel on ended, exit \(task.terminationStatus)" : said
				}
				self.read()
			}
		}
	}

	func stop() {
		let task = child
		run(["off"], failed: { task?.terminate() }) { _ in }
	}

	func pair() {
		run(["pair"]) { self.code = Uplink.given($0) }
	}

	func forget(_ name: String) {
		run(["forget", name]) { _ in }
	}

	func login(_ token: String) {
		run(["login", token]) { _ in }
	}

	private func run(_ args: [String], failed: (() -> Void)? = nil, _ done: @escaping (String) -> Void) {
		busy = true
		DispatchQueue.global().async {
			let ran = call(slyedCli, ["tunnel"] + args)
			let said = String(decoding: ran.err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
			DispatchQueue.main.async {
				self.busy = false
				if ran.code == 0 {
					self.fault = ""
					done(String(decoding: ran.out, as: UTF8.self))
				} else if let failed, self.child != nil {
					failed()
				} else {
					self.fault = said.isEmpty ? "slyed tunnel \(args[0]) failed, exit \(ran.code)" : said
				}
				self.read()
			}
		}
	}

	static func given(_ text: String) -> String {
		text.range(of: "(?<=the code )[0-9a-f]+(?= within)", options: .regularExpression).map { String(text[$0]) } ?? ""
	}
}
