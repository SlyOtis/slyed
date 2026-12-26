import Foundation
import Kit
import Store

struct Proc {
	let pid: Int
	let parent: Int
	let cpu: Double
	let memory: Int
	let spent: Double
	let started: String
	let name: String
	var key: String { "\(pid)|\(started)" }
}

enum Procs {
	static let spared = ["postgres", "pg_ctl", "ollama"]
	static let patience = 2.0

	static func parse(_ text: String) -> [Proc] {
		text.split(separator: "\n").compactMap { line in
			let cut = line.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: true).map(String.init)
			guard cut.count == 11, let pid = Int(cut[0]), let parent = Int(cut[1]), let cpu = Double(cut[2]), let memory = Int(cut[3]) else { return nil }
			let spent = cut[4].split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
			return Proc(pid: pid, parent: parent, cpu: cpu, memory: memory, spent: spent, started: cut[5..<10].joined(separator: " "), name: (cut[10].trimmingCharacters(in: .whitespaces) as NSString).lastPathComponent)
		}
	}

	static func table() -> [Proc] {
		parse(Base.run("/bin/ps", ["-axo", "pid=,ppid=,pcpu=,rss=,time=,lstart=,comm="], env: Base.tools().merging(["LC_ALL": "C"]) { $1 }).out)
	}

	static func tree(_ root: Int, _ table: [Proc]) -> [Proc] {
		let children = Dictionary(grouping: table, by: \.parent)
		var found = table.filter { $0.pid == root }
		var seen: Set<Int> = [root]
		var at = 0
		while at < found.count {
			for child in children[found[at].pid] ?? [] where seen.insert(child.pid).inserted {
				found.append(child)
			}
			at += 1
		}
		return found
	}

	static func ports(_ text: String) -> [Int: [Int]] {
		var found: [Int: [Int]] = [:]
		var pid = 0
		for line in text.split(separator: "\n") {
			if line.hasPrefix("p") {
				pid = Int(line.dropFirst()) ?? 0
			} else if line.hasPrefix("n"), let port = line.split(separator: ":").last.flatMap({ Int($0) }), found[pid]?.contains(port) != true {
				found[pid, default: []].append(port)
			}
		}
		return found
	}

	static func listening(_ pids: [Int]) -> [Int: [Int]] {
		guard !pids.isEmpty else { return [:] }
		return ports(Base.run("/usr/sbin/lsof", ["-nP", "-a", "-p", pids.map(String.init).joined(separator: ","), "-iTCP", "-sTCP:LISTEN", "-Fpn"]).out)
	}

	static func left(_ held: Set<String>, _ table: [Proc], root: Int, sparing: Set<Int>) -> [Proc] {
		table.filter { one in held.contains(one.key) && one.pid != root && one.pid > 1 && !sparing.contains(one.pid) && !spared.contains { one.name.hasPrefix($0) } }
	}

	static func measured(_ held: [String: Double], _ tree: [Proc], over: Double) -> (held: [String: Double], busy: Bool, changed: Bool) {
		let used = tree.reduce(0) { $0 + max(0, $1.spent - (held[$1.key] ?? 0)) }
		let busy = used > max(1, over / 100)
		var next = held
		for one in tree where busy || next[one.key] == nil { next[one.key] = one.spent }
		return (next, busy, busy || next.count != held.count)
	}

	static func idle(_ run: Run, now: Date = Date(), limit: Double) -> Int? {
		guard limit > 0, let began = Roles.moment(run.start) else { return nil }
		let last = max(Roles.moment(run.text("active")) ?? began, Date(timeIntervalSince1970: Base.modified(run.log)))
		let minutes = now.timeIntervalSince(last) / 60
		return minutes >= limit ? Int(minutes) : nil
	}

	static func recorded(_ run: Run) -> [String: Double] {
		(run.attrs["tree"] as? [String: NSNumber] ?? [:]).mapValues(\.doubleValue)
	}

	static func watch(_ graph: GraphStore) {
		let live = Roles.runs(graph, Tasks.project).filter { $0.open && Base.alive($0.pid) }
		guard !live.isEmpty else { return }
		let table = table()
		for run in live {
			let found = tree(run.pid, table)
			let held = recorded(run)
			guard let root = found.first, !held.keys.contains(where: { $0.hasPrefix("\(run.pid)|") && $0 != root.key }) else { continue }
			let since = Roles.moment(run.text("active")) ?? Roles.moment(run.start) ?? Date()
			let next = measured(held, found, over: Date().timeIntervalSince(since))
			guard next.changed else { continue }
			_ = Roles.put(graph, run, ["tree": next.held].merging(next.busy ? ["active": Roles.now()] : [:]) { $1 })
		}
	}

	static func reap(_ graph: GraphStore, _ run: Run) -> String {
		let held = Set(recorded(run).keys)
		guard Tools.number("loop.reap") > 0, !held.isEmpty else { return "" }
		let others = Set(Roles.runs(graph).filter { $0.id != run.id && $0.open }.map(\.pid) + [Int(getpid())])
		let found = left(held, table(), root: run.pid, sparing: others)
		guard !found.isEmpty else { return "" }
		let ports = listening(found.map(\.pid))
		found.forEach { kill(pid_t($0.pid), SIGTERM) }
		let end = Date().addingTimeInterval(patience)
		while Date() < end, found.contains(where: { Base.alive($0.pid) }) {
			Thread.sleep(forTimeInterval: 0.05)
		}
		let stubborn = Set(table().map(\.key))
		for one in found where stubborn.contains(one.key) { kill(pid_t(one.pid), SIGKILL) }
		let said = "ended what it left running: " + found.map { one in "\(one.name) \(one.pid)" + (ports[one.pid].map { " (port " + $0.map(String.init).joined(separator: " ") + ")" } ?? "") }.joined(separator: ", ")
		if let file = FileHandle(forWritingAtPath: run.log) {
			_ = try? file.seekToEnd()
			try? file.write(contentsOf: Data((said + "\n").utf8))
			try? file.close()
		}
		return said
	}

	static func line(_ run: Run, _ found: [Proc], _ ports: [Int: [Int]]) -> Json {
		["run": run.id, "role": run.role, "task": run.task, "plan": run.plan, "pids": found.map(\.pid), "cpu": (found.reduce(0) { $0 + $1.cpu } * 10).rounded() / 10, "memory_mb": found.reduce(0) { $0 + $1.memory } / 1024, "ports": Set(found.flatMap { ports[$0.pid] ?? [] }).sorted()]
	}

	static func shown(_ args: [String]) -> Int32 {
		guard args.allSatisfy({ ["--here", "--json"].contains($0) }) else { return Base.fail(Loop.usage, 2) }
		let here = args.contains("--here")
		guard let store = here ? Tasks.store() : Index.open(), let graph = Boxes.opened(store) else { return Base.fail("loop: the stores of \(Index.database) do not open", 4) }
		let names = Dictionary(store.rows("SELECT id, root FROM projects").map { ($0.int(0), ($0.text(1) as NSString).lastPathComponent) }) { $1 }
		let open = Roles.runs(graph, here ? Tasks.project : nil).filter { $0.open && $0.pid > 0 }
		let table = open.isEmpty ? [] : table()
		for run in open {
			let live = Base.alive(run.pid) ? tree(run.pid, table) : []
			let pids = Set(live.map(\.pid))
			let found = live + left(Set(recorded(run).keys), table, root: run.pid, sparing: pids)
			var one = line(run, found, listening(found.map(\.pid)))
			one["project"] = names[run.project] ?? ""
			if args.contains("--json") {
				Base.say(Base.text(one))
				continue
			}
			let list = { (key: String) in (one[key] as? [Int] ?? []).map(String.init).joined(separator: ",") }
			Base.say((here ? "" : "\(names[run.project] ?? "")\t") + "\(run.role)\t\(run.task.isEmpty ? "plan " + run.plan : "task " + run.task)\tpids \(found.isEmpty ? "-" : list("pids"))\tcpu \(one["cpu"] ?? 0)%\t\(one["memory_mb"] ?? 0) MB\tports \(list("ports").isEmpty ? "-" : list("ports"))")
		}
		if open.isEmpty, !args.contains("--json") { Base.say("procs: none") }
		return 0
	}
}
