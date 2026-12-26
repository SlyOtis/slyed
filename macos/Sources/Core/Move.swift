import Foundation
import Kit
import Store

/// The one-time move of Slyed out of ~/.slycbar into ~/.slyed: its store into its own cluster, its own files, the plugin switches under the old marketplace and the old plugin entries. It reads ~/.slycbar and never changes it.
public enum Move {
	/// The Slyed plugins, by the folder name both marketplaces give them.
	public static let ids = ["slyed", "slyed-init", "slyed-graphs", "slyed-memory", "slyed-tasks"]
	/// The tables only slycbar writes: they come along empty and their rows stay in the old store.
	static let theirs = ["accounts", "account_usage", "account_switches", "statusline_sessions", "statusline_files", "statusline_messages", "statusline_background", "transcript_tallies"]
	/// The feeds only slycbar writes, the tray's state, its scans and their pids: their rows are left out of the copy.
	static let feeds = ["state", "resources", "space", "doctor", "pid", "space.pid", "doctor.pid", "subscriptions.usage"]
	/// The files of the old folder that hold Slyed's own choices.
	static let kept = ["servers.json", "pipelines.json"]

	public struct Places {
		/// The shared folder of old, ~/.slycbar, with its cluster under pg on port 5439 as user and database slycbar.
		public var old: String
		/// Slyed's own folder, ~/.slyed.
		public var data: String
		/// The store Slyed opens now and the folder of its cluster.
		public var store: String
		public var pg: String
		public var claude: String
		public var config: String

		public init(old: String, data: String, store: String, pg: String, claude: String, config: String) {
			self.old = old
			self.data = data
			self.store = store
			self.pg = pg
			self.claude = claude
			self.config = config
		}

		var former: Cluster { Cluster(old + "/pg#slycbar", port: 5439, user: "slycbar") }
		var formerStore: String { old + "/slycbar.db" }
	}

	public static var live: Places {
		Places(old: Base.home + "/.slycbar", data: Base.data, store: Index.database, pg: GraphStore.home(Index.database) ?? Base.data + "/pg", claude: Base.claude, config: Base.config)
	}

	/// Whether `slyed install` still owes the move: Slyed's cluster folder does not exist yet.
	public static var owed: Bool { !FileManager.default.fileExists(atPath: live.pg) }

	/// Runs every step and says what each did; a step already done says so and changes nothing. `claude` runs one `claude plugin` step and `register` installs the slyed marketplace, each returning what failed or nil. False when the store was not moved.
	public static func run(_ at: Places, claude: ([String]) -> String?, register: () -> String?, say: (String) -> Void) -> Bool {
		guard store(at, say) else { return false }
		files(at, say)
		switches(at, say)
		plugins(at, claude, register, say)
		return true
	}

	static func store(_ at: Places, _ say: (String) -> Void) -> Bool {
		let fm = FileManager.default
		let new = Cluster(at.pg)
		let old = at.former
		guard !fm.fileExists(atPath: new.mark), !new.created else {
			say("move: the store is in \(at.pg) already, nothing is copied")
			return true
		}
		var marked = false
		if old.created {
			guard Cluster.installed else {
				say("move: PostgreSQL 18 is not at \(Cluster.prefix), brew install postgresql@18 pgvector, and the store stays in \(old.home)")
				return false
			}
			let started = !old.ready
			if started {
				guard old.wake() else {
					say("move: the old cluster at \(old.home) did not start, see \(old.log)")
					return false
				}
			}
			defer {
				if started { old.stop() }
			}
			func undo(_ why: String) -> Bool {
				new.stop()
				try? fm.removeItem(atPath: at.pg)
				say("move: \(why); \(at.pg) is removed and the next slyed install tries again, \(old.home) is as it was")
				return false
			}
			guard let before = old.counts() else { return undo("the old cluster at \(old.home) did not answer") }
			guard new.start() else { return undo("the cluster at \(at.pg) did not start, see \(new.log)") }
			let from = Store.schema(at.formerStore), to = Store.schema(at.store)
			let rename = before.keys.contains { $0.hasPrefix(from + ".") } && from != to ? [from: to] : [:]
			let named = feeds.map { "'" + $0 + "'" }.joined(separator: ", ")
			let fed = before[from + ".feeds"] == nil ? 0 : Int(old.sql("SELECT count(*) FROM \(from).feeds WHERE name IN (\(named))").out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
			let then = fed == 0 ? "" : "DELETE FROM \(rename[from] ?? from).feeds WHERE name IN (\(named));"
			if let failed = old.copy(into: new, rename: rename, bare: theirs, then: then) { return undo(failed) }
			guard let after = new.counts() else { return undo("the copy in \(at.pg) does not answer") }
			let differ = before.filter { key, rows in
				let parts = key.split(separator: ".", maxSplits: 1).map(String.init)
				let moved = (rename[parts[0]] ?? parts[0]) + "." + parts[1]
				return after[moved] != (theirs.contains(parts[1]) ? 0 : key == from + ".feeds" ? rows - fed : rows)
			}.keys.sorted()
			guard differ.isEmpty else { return undo("the copy differs from the old store in " + differ.joined(separator: ", ")) }
			marked = fm.fileExists(atPath: old.home + "/store")
			if marked { Base.write(new.mark, "postgres\n") }
			let schemas = Set(before.keys.map { String($0.split(separator: ".").first ?? "") })
			say("move: copied \(schemas.count) schemas and \(before.count) tables of \(old.home) into \(at.pg)" + (rename.isEmpty ? "" : ", the schema \(from) as \(to)") + "; the rows of \(theirs.joined(separator: ", ")) and the feeds \(feeds.joined(separator: ", ")) stay with slycbar")
		}
		if !marked, fm.fileExists(atPath: at.formerStore), !fm.fileExists(atPath: at.store) {
			try? fm.createDirectory(atPath: (at.store as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
			for suffix in ["", "-wal", "-shm"] where fm.fileExists(atPath: at.formerStore + suffix) {
				do {
					try fm.copyItem(atPath: at.formerStore + suffix, toPath: at.store + suffix)
				} catch {
					say("move: \(at.formerStore + suffix) was not copied to \(at.store + suffix), \(error.localizedDescription)")
					return false
				}
			}
			say("move: copied the SQLite store \(at.formerStore) to \(at.store); slyed store cutover moves it into PostgreSQL")
		} else if !old.created {
			say("move: no store under \(at.old), Slyed starts with its own")
		}
		return true
	}

	static func files(_ at: Places, _ say: (String) -> Void) {
		let fm = FileManager.default
		for name in kept where fm.fileExists(atPath: at.old + "/" + name) && !fm.fileExists(atPath: at.data + "/" + name) {
			try? fm.createDirectory(atPath: at.data, withIntermediateDirectories: true)
			guard (try? fm.copyItem(atPath: at.old + "/" + name, toPath: at.data + "/" + name)) != nil else {
				say("move: \(at.old)/\(name) was not copied")
				continue
			}
			say("move: copied \(at.old)/\(name) to \(at.data)/\(name)")
		}
	}

	/// The settings files that can switch a plugin: the user's, and the shared and local ones of every project Claude Code knows.
	static func settings(_ at: Places) -> [String] {
		let projects = (Base.json(at.config)["projects"] as? Json)?.keys.sorted() ?? []
		return [at.claude + "/settings.json"] + projects.flatMap { [$0 + "/.claude/settings.json", $0 + "/.claude/settings.local.json"] }
	}

	static func switches(_ at: Places, _ say: (String) -> Void) {
		var touched = 0
		for file in settings(at) where FileManager.default.fileExists(atPath: file) {
			let plugins = Base.parse(Base.read(file))?["enabledPlugins"] as? Json ?? [:]
			let moved = ids.filter { plugins[$0 + "@slycbar"] != nil }
			guard !moved.isEmpty else { continue }
			let merged = Tools.merge(file) { all in
				var held = all["enabledPlugins"] as? Json ?? [:]
				for id in moved {
					if held[id + "@slyed"] == nil { held[id + "@slyed"] = held[id + "@slycbar"] }
					held[id + "@slycbar"] = nil
				}
				all["enabledPlugins"] = held
			}
			guard merged else {
				say("move: \(file) is not json and is left as it is")
				continue
			}
			touched += 1
			say("move: \(file): " + moved.map { id in "\(id)@slycbar \(plugins[id + "@slycbar"].map { ($0 as? Bool).map { $0 ? "true" : "false" } ?? "\($0)" } ?? "") is now \(id)@slyed" }.joined(separator: ", "))
		}
		if touched == 0 { say("move: no settings file switches a Slyed plugin under the slycbar marketplace") }
	}

	static func plugins(_ at: Places, _ claude: ([String]) -> String?, _ register: () -> String?, _ say: (String) -> Void) {
		let installed = Base.json(at.claude + "/plugins/installed_plugins.json")["plugins"] as? Json ?? [:]
		let old = ids.map { $0 + "@slycbar" }.filter { id in (installed[id] as? [Json] ?? []).contains { $0["scope"] as? String == "user" } }
		for id in old {
			if let failed = claude(["uninstall", id, "--scope", "user"]) {
				say("move: " + failed)
			} else {
				say("move: uninstalled \(id) at user scope")
			}
		}
		if let failed = register() {
			say("move: the slyed marketplace is not registered, " + failed + "; slyed plugin install --claude registers it")
		} else {
			say("move: the slyed marketplace is registered with " + ids.map { $0 + "@slyed" }.joined(separator: ", "))
		}
	}
}
