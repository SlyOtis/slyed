import Foundation

public struct Cluster {
	public static let prefix = "/opt/homebrew/opt/postgresql@18"
	public static let port = 5440
	public static let user = "slyed"
	public static let database = "slyed"

	public let home: String
	public let database: String
	public let socket: String
	public let port: Int
	public let user: String

	/// A cluster at `named`, a folder with an optional `#database`; Slyed's own port and user unless another owner's cluster is named.
	public init(_ named: String, port: Int = Cluster.port, user: String = Cluster.user) {
		let parts = named.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
		home = parts[0]
		self.port = port
		self.user = user
		database = parts.count > 1 && !parts[1].isEmpty ? parts[1] : Cluster.database
		let near = home + "/s"
		var hash: UInt64 = 14695981039346656037
		for byte in home.utf8 {
			hash = (hash ^ UInt64(byte)) &* 1099511628211
		}
		socket = (near + "/.s.PGSQL.\(port)").utf8.count <= 103 ? near : "/tmp/slyed-" + String(hash >> 32, radix: 16)
	}

	public var data: String { home + "/data" }
	public var log: String { home + "/postgres.log" }
	public var mark: String { home + "/store" }
	public var owner: String { socket + (database == Cluster.database ? "/owner" : "/owner-" + database) }
	public var info: String { "host=\(socket) port=\(port) user=\(user) dbname=\(database) connect_timeout=5 options='-c client_min_messages=warning -c TimeZone=UTC'" }
	public static var installed: Bool { FileManager.default.isExecutableFile(atPath: prefix + "/bin/initdb") }
	public var created: Bool { FileManager.default.fileExists(atPath: data + "/PG_VERSION") }
	public var held: Bool { FileManager.default.fileExists(atPath: home + "/stopped") }
	public var ready: Bool { Cluster.run("pg_isready", ["-h", socket, "-p", String(port), "-U", user, "-d", database]).code == 0 }

	public func hold(_ stopped: Bool) {
		if stopped {
			try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
			FileManager.default.createFile(atPath: home + "/stopped", contents: Data())
		} else {
			try? FileManager.default.removeItem(atPath: home + "/stopped")
		}
	}

	@discardableResult
	public func start() -> Bool {
		guard Cluster.installed, !held else { return false }
		let fm = FileManager.default
		try? fm.createDirectory(atPath: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
		try? fm.createDirectory(atPath: socket, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
		let lock = open(home + "/lock", O_CREAT | O_RDWR, 0o600)
		guard lock >= 0 else { return false }
		flock(lock, LOCK_EX)
		defer {
			flock(lock, LOCK_UN)
			close(lock)
		}
		if ready { return true }
		if !created {
			let made = Cluster.run("initdb", ["-D", data, "-U", user, "--auth-local=trust", "--auth-host=reject", "-E", "UTF8", "--locale-provider=builtin", "--locale=C.UTF-8"])
			guard made.code == 0 else { return false }
			let conf = "\nlisten_addresses = ''\nport = \(port)\nunix_socket_directories = '\(socket)'\nunix_socket_permissions = 0700\nmax_connections = 200\n" + Cluster.wal
			guard let handle = FileHandle(forWritingAtPath: data + "/postgresql.conf") else { return false }
			handle.seekToEndOfFile()
			handle.write(Data(conf.utf8))
			handle.closeFile()
		}
		return Cluster.run("pg_ctl", ["-D", data, "-l", log, "-w", "-t", "30", "start"]).code == 0 || ready
	}

	// The write ahead log a cluster keeps between checkpoints: small enough that an idle store holds little of it on disk.
	public static let wal = "min_wal_size = 32MB\nmax_wal_size = 256MB\n"

	/// Starts a cluster that exists, as it was made and whoever holds it stopped: no initdb and no change to its settings.
	public func wake() -> Bool {
		guard Cluster.installed, created else { return false }
		return ready || Cluster.run("pg_ctl", ["-D", data, "-l", log, "-w", "-t", "30", "start"]).code == 0 || ready
	}

	@discardableResult
	public func drop() -> Bool {
		guard let admin = Connection(info.replacingOccurrences(of: "dbname=" + database, with: "dbname=postgres")) else { return false }
		return admin.script("DROP DATABASE IF EXISTS \(database) WITH (FORCE)").error == nil
	}

	@discardableResult
	public func stop() -> Bool {
		guard created else { return true }
		return Cluster.run("pg_ctl", ["-D", data, "-m", "fast", "-w", "-t", "30", "stop"]).code == 0 || !ready
	}

	static func run(_ tool: String, _ args: [String]) -> (code: Int32, out: String) {
		let task = Process()
		task.executableURL = URL(fileURLWithPath: prefix + "/bin/" + tool)
		task.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C", "LANG": "C"]) { _, new in new }
		task.arguments = args
		let pipe = Pipe()
		task.standardOutput = pipe
		task.standardError = pipe
		do {
			try task.run()
		} catch {
			return (127, "\(error)")
		}
		let out = pipe.fileHandleForReading.readDataToEndOfFile()
		task.waitUntilExit()
		return (task.terminationStatus, String(decoding: out, as: UTF8.self))
	}
}

extension Cluster {
	/// One statement run by psql against this cluster, its database unless another is named, with the rows as text separated by tabs.
	public func sql(_ statement: String, database other: String? = nil) -> (code: Int32, out: String) {
		Cluster.run("psql", ["-X", "-q", "-A", "-t", "-F", "\t", "-v", "ON_ERROR_STOP=1", "-h", socket, "-p", String(port), "-U", user, "-d", other ?? database, "-c", statement])
	}

	/// The rows of every table outside the system schemas, keyed schema.table.
	public func counts() -> [String: Int]? {
		let ran = sql("SELECT table_schema || '.' || table_name, (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM %I.%I', table_schema, table_name), false, true, '')))[1]::text FROM information_schema.tables WHERE table_type = 'BASE TABLE' AND table_schema NOT IN ('pg_catalog', 'information_schema') AND table_schema NOT LIKE 'pg_%'")
		guard ran.code == 0 else { return nil }
		var found: [String: Int] = [:]
		for line in ran.out.split(separator: "\n") {
			let cells = line.split(separator: "\t").map(String.init)
			if cells.count == 2, let rows = Int(cells[1]) { found[cells[0]] = rows }
		}
		return found
	}

	/// Copies the whole database of this cluster into `target`, which must be running: pg_dump of this cluster piped into psql in one transaction, each schema named in `rename` renamed on the way, and the rows of the tables in `bare` left behind while the tables themselves come along. `then` is SQL run last in the same transaction. It only reads this cluster. Returns what failed, or nil.
	public func copy(into target: Cluster, rename: [String: String], bare: [String], then: String = "") -> String? {
		let present = target.sql("SELECT 1 FROM pg_database WHERE datname = '\(target.database)'", database: "postgres")
		guard present.code == 0 else { return "the cluster at \(target.home) does not answer, " + present.out.trimmingCharacters(in: .whitespacesAndNewlines) }
		if present.out.trimmingCharacters(in: .whitespacesAndNewlines) != "1" {
			let made = target.sql("CREATE DATABASE \(target.database)", database: "postgres")
			guard made.code == 0 else { return "the database \(target.database) was not made, " + made.out.trimmingCharacters(in: .whitespacesAndNewlines) }
		}
		func quote(_ word: String) -> String { "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'" }
		let dump = [Cluster.prefix + "/bin/pg_dump", "-h", socket, "-p", String(port), "-U", user, "-d", database, "--no-owner", "--no-privileges"] + bare.map { "--exclude-table-data=*." + $0 }
		let load = [Cluster.prefix + "/bin/psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", "-1", "-h", target.socket, "-p", String(target.port), "-U", target.user, "-d", target.database]
		let renames = rename.sorted { $0.key < $1.key }.map { "ALTER SCHEMA \($0.key) RENAME TO \($0.value);" }.joined(separator: "\n") + (then.isEmpty ? "" : "\n" + then)
		let line = "set -o pipefail; { " + dump.map(quote).joined(separator: " ") + " && printf '%s\\n' " + quote(renames) + "; } | " + load.map(quote).joined(separator: " ") + " 2>&1 >/dev/null"
		let ran = Cluster.shell(line)
		return ran.code == 0 ? nil : "pg_dump into psql exited \(ran.code), " + ran.out.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	static func shell(_ line: String) -> (code: Int32, out: String) {
		let task = Process()
		task.executableURL = URL(fileURLWithPath: "/bin/bash")
		task.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C", "LANG": "C"]) { _, new in new }
		task.arguments = ["-c", line]
		let pipe = Pipe()
		task.standardOutput = pipe
		task.standardError = pipe
		do {
			try task.run()
		} catch {
			return (127, "\(error)")
		}
		let out = pipe.fileHandleForReading.readDataToEndOfFile()
		task.waitUntilExit()
		return (task.terminationStatus, String(decoding: out, as: UTF8.self))
	}
}
