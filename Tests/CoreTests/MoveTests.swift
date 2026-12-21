import Foundation
import Store
import Testing
@testable import Core
@testable import Kit

/// A temp home with a throwaway cluster standing in for ~/.slycbar/pg, on slycbar's port and user, and Claude Code settings that switch the Slyed plugins under the slycbar marketplace.
private struct Moving {
	let root = NSTemporaryDirectory() + "slyed-move-\(getpid())-\(UInt32.random(in: 0..<1_000_000))"
	var home: String { root + "/home" }
	var claude: String { root + "/claude" }
	var app: String { root + "/app" }
	var places: Move.Places { Move.Places(old: home + "/.slycbar", data: home + "/.slyed", store: home + "/.slyed/slyed.db", pg: home + "/.slyed/pg", claude: claude, config: root + "/claude.json") }
	var old: Cluster { Cluster(home + "/.slycbar/pg#slycbar", port: 5439, user: "slycbar") }
	var new: Cluster { Cluster(home + "/.slyed/pg") }
	var mine: String { Store.schema(home + "/.slycbar/slycbar.db") }

	func seed() {
		let fm = FileManager.default
		for dir in ["/home/.slycbar", "/claude/plugins", "/app/.claude", "/other/.claude"] {
			try? fm.createDirectory(atPath: root + dir, withIntermediateDirectories: true)
		}
		#expect(old.start(), "see \(old.log)")
		#expect(old.sql("CREATE DATABASE slycbar", database: "postgres").code == 0)
		let made = old.sql("""
			CREATE TABLE edges (n int); INSERT INTO edges SELECT generate_series(1, 7);
			CREATE SCHEMA \(mine); CREATE TABLE \(mine).projects (id int PRIMARY KEY, root text); INSERT INTO \(mine).projects VALUES (1, '/a'), (2, '/b');
			CREATE TABLE \(mine).accounts (email text PRIMARY KEY); INSERT INTO \(mine).accounts VALUES ('a@b.c');
			CREATE TABLE \(mine).feeds (name text PRIMARY KEY, body text); INSERT INTO \(mine).feeds VALUES ('state', '{}'), ('pid', '1'), ('scout.started', '');
			CREATE SCHEMA sfeed; CREATE TABLE sfeed.t (x text); INSERT INTO sfeed.t VALUES ('one'), ('two'), ('three')
			""")
		#expect(made.code == 0, "\(made.out)")
		Base.write(old.home + "/store", "postgres\n")
		Base.write(home + "/.slycbar/servers.json", "[]\n")
		Base.write(claude + "/settings.json", Base.text(["enabledPlugins": ["slyed@slycbar": false, "slyed-init@slycbar": true, "slycbar@slycbar": true, "other@market": true]] as Json))
		Base.write(root + "/claude.json", Base.text(["projects": [app: [:] as Json, root + "/other": [:] as Json, root + "/gone": [:] as Json]] as Json))
		Base.write(app + "/.claude/settings.local.json", Base.text(["enabledPlugins": ["slyed-tasks@slycbar": true, "slyed-memory@slycbar": false]] as Json))
		Base.write(root + "/other/.claude/settings.json", Base.text(["enabledPlugins": ["slycbar@slycbar": false]] as Json))
		Base.write(claude + "/plugins/installed_plugins.json", Base.text(["version": 2, "plugins": ["slyed@slycbar": [["scope": "user"] as Json], "slyed-init@slycbar": [["scope": "user"] as Json], "slyed-tasks@slycbar": [["scope": "project", "projectPath": app] as Json], "slycbar@slycbar": [["scope": "user"] as Json]] as Json] as Json))
	}

	func remove() {
		for cluster in [old, new] {
			cluster.stop()
			try? FileManager.default.removeItem(atPath: cluster.socket)
		}
		try? FileManager.default.removeItem(atPath: root)
	}
}

@Test(.enabled(if: Cluster.installed)) func theMoveCopiesTheStoreIntoSlyedsClusterRenamesItsSchemaMovesTheSwitchesAndRunsOnce() throws {
	let x = Moving()
	defer { x.remove() }
	x.seed()
	let before = try #require(x.old.counts())
	var calls: [[String]] = []
	var registered = 0
	var said: [String] = []
	func claude(_ step: [String]) -> String? {
		calls.append(step)
		let file = x.claude + "/plugins/installed_plugins.json"
		var all = Base.json(file)
		var plugins = all["plugins"] as? Json ?? [:]
		plugins[step[1]] = nil
		all["plugins"] = plugins
		Base.write(file, Base.text(all))
		return nil
	}
	#expect(Move.run(x.places, claude: claude, register: { registered += 1; return nil }, say: { said.append($0) }))

	let to = Store.schema(x.places.store)
	#expect(to != x.mine)
	let after = try #require(x.new.counts())
	#expect(after["public.edges"] == 7 && after[to + ".projects"] == 2 && after["sfeed.t"] == 3, "\(after)")
	#expect(after[to + ".accounts"] == 0 && after[to + ".feeds"] == 1 && after[x.mine + ".projects"] == nil)
	#expect(x.new.sql("SELECT root FROM \(to).projects ORDER BY id").out == "/a\n/b\n")
	#expect(FileManager.default.fileExists(atPath: x.new.mark))
	#expect(x.old.counts() == before, "the old store is only read")
	#expect(Base.read(x.home + "/.slyed/servers.json") == "[]\n" && Base.read(x.home + "/.slycbar/servers.json") == "[]\n")

	#expect(Base.json(x.claude + "/settings.json")["enabledPlugins"] as? NSDictionary == ["slyed@slyed": false, "slyed-init@slyed": true, "slycbar@slycbar": true, "other@market": true] as NSDictionary)
	#expect(Base.json(x.app + "/.claude/settings.local.json")["enabledPlugins"] as? NSDictionary == ["slyed-tasks@slyed": true, "slyed-memory@slyed": false] as NSDictionary)
	#expect(Base.json(x.root + "/other/.claude/settings.json")["enabledPlugins"] as? NSDictionary == ["slycbar@slycbar": false] as NSDictionary)
	#expect(calls == [["uninstall", "slyed@slycbar", "--scope", "user"], ["uninstall", "slyed-init@slycbar", "--scope", "user"]])
	#expect(registered == 1)
	#expect(said.contains { $0.hasPrefix("move: copied 3 schemas and 5 tables of \(x.old.home) into \(x.places.pg), the schema \(x.mine) as \(to)") }, "\(said)")
	#expect(said.contains("move: \(x.app)/.claude/settings.local.json: slyed-memory@slycbar false is now slyed-memory@slyed, slyed-tasks@slycbar true is now slyed-tasks@slyed"), "\(said)")
	#expect(said.contains("move: uninstalled slyed@slycbar at user scope"))

	let settings = Base.read(x.claude + "/settings.json")
	said = []
	calls = []
	#expect(Move.run(x.places, claude: claude, register: { registered += 1; return nil }, say: { said.append($0) }))
	#expect(said.contains("move: the store is in \(x.places.pg) already, nothing is copied"), "\(said)")
	#expect(said.contains("move: no settings file switches a Slyed plugin under the slycbar marketplace"))
	#expect(calls.isEmpty && Base.read(x.claude + "/settings.json") == settings)
	#expect(x.new.counts() == after)
}

@Test(.enabled(if: Cluster.installed)) func aMoveThatFailsLeavesNoClusterBehindAndTheOldStoreAsItWas() throws {
	let x = Moving()
	defer { x.remove() }
	x.seed()
	// The old cluster already holds a schema under the new name, so the rename inside the one transaction fails and nothing of the copy is kept.
	#expect(x.old.sql("CREATE SCHEMA \(Store.schema(x.places.store)); CREATE TABLE \(Store.schema(x.places.store)).t (n int)").code == 0)
	let before = try #require(x.old.counts())
	var said: [String] = []
	#expect(!Move.run(x.places, claude: { _ in nil }, register: { nil }, say: { said.append($0) }))
	#expect(!FileManager.default.fileExists(atPath: x.places.pg), "\(said)")
	#expect(x.old.counts() == before)
	#expect(said.last?.contains("is removed and the next slyed install tries again") == true, "\(said)")
	#expect(Base.json(x.claude + "/settings.json")["enabledPlugins"] as? NSDictionary == ["slyed@slycbar": false, "slyed-init@slycbar": true, "slycbar@slycbar": true, "other@market": true] as NSDictionary)
}

@Test func aHomeWithoutTheOldFolderMovesNothingAndStillRegistersTheMarketplace() {
	let root = NSTemporaryDirectory() + "slyed-move-none-\(getpid())-\(UInt32.random(in: 0..<1_000_000))"
	defer { try? FileManager.default.removeItem(atPath: root) }
	let places = Move.Places(old: root + "/.slycbar", data: root + "/.slyed", store: root + "/.slyed/slyed.db", pg: root + "/.slyed/pg", claude: root + "/claude", config: root + "/claude.json")
	var said: [String] = []
	var registered = 0
	#expect(Move.run(places, claude: { _ in "never" }, register: { registered += 1; return nil }, say: { said.append($0) }))
	#expect(said.first == "move: no store under \(root)/.slycbar, Slyed starts with its own")
	#expect(registered == 1 && !FileManager.default.fileExists(atPath: root + "/.slyed/pg"))
}
