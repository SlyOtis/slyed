import Foundation
@testable import Store
import Testing
@testable import Kit

@Test func byteaIsWrittenAsHexAndReadBackTheSame() {
	let bytes = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
	#expect(GraphStore.hex(Data([0, 15, 255, 16])) == "\\x000fff10")
	#expect(GraphStore.hex(Data()) == "\\x")
	#expect(Reply.bytes(GraphStore.hex(bytes)) == bytes)
}

private func awaited(_ what: () -> Bool) -> Bool {
	for _ in 0..<100 {
		if what() { return true }
		Thread.sleep(forTimeInterval: 0.1)
	}
	return false
}

@Suite(.serialized) struct GraphStoreTests {
	@Test func ownerServesOtherProcessesOverItsSocket() throws {
		let home = clusterHome(alone: true)
		defer { clusterDiscard(home) }
		let owner = GraphStore.Owner(home, links: nil)
		owner.start()
		let cluster = Cluster(home)
		#expect(awaited { FileManager.default.fileExists(atPath: cluster.owner) })
		let client = try #require(GraphStore(home))
		#expect(client.remote)

		let hard = "a\tb\nc\\d \u{e5}\u{f8} \\N"
		let echoed = client.rows("SELECT $1::text, $2::text, $3::int, $4::float8, $5::bool", [hard, nil, 7, 1.5, true]).first
		#expect(echoed?.text(0) == hard && echoed?.has(1) == false && echoed?.int(2) == 7 && echoed?.real(3) == 1.5 && echoed?.int(4) == 1)
		#expect(client.write(add: [GraphEdge(7001, "task", 1, "depends", "task", 2), GraphEdge(7001, "task", 1, "names", "file", "12", path: "core/a.go")]))
		#expect(client.rows("SELECT count(*) FROM edges WHERE project = 7001").first?.int(0) == 2)
		#expect(client.write(put: [GraphNode(7001, "task", "1", attrs: "{\"title\": \"line\\none\"}")]))
		#expect(client.rows("SELECT attrs->>'title' FROM nodes WHERE project = 7001 AND kind = 'task' AND id = '1'").first?.text(0) == "line\none")

		#expect(!client.exec("SELECT nothing FROM nowhere"))
		#expect(!client.error.isEmpty)
		let before = client.counts()
		#expect(!client.batch([("INSERT INTO nodes (project, kind, id) VALUES (7002, 'task', '1')", []), ("INSERT INTO nodes (project, kind, id) VALUES (7002, 'task', '1')", [])]))
		#expect(client.counts().nodes == before.nodes)

		let threads = (0..<8).map { n in
			Thread { _ = GraphStore(home)?.write(add: [GraphEdge(7003, "task", n, "depends", "task", n + 1)]) }
		}
		threads.forEach { $0.start() }
		#expect(awaited { client.rows("SELECT count(*) FROM edges WHERE project = 7003").first?.int(0) == 8 })

		owner.stop()
		#expect(!cluster.ready && !FileManager.default.fileExists(atPath: cluster.owner))
		let alone = try #require(GraphStore(home))
		#expect(!alone.remote && cluster.ready)
		#expect(alone.rows("SELECT count(*) FROM edges WHERE project = 7001").first?.int(0) == 2)
	}

	@Test func ownerRefillsItsPoolWhenTheServerDropsItsConnections() throws {
		let home = clusterHome(alone: true)
		defer { clusterDiscard(home) }
		let owner = GraphStore.Owner(home, links: nil)
		owner.start()
		let cluster = Cluster(home)
		#expect(awaited { FileManager.default.fileExists(atPath: cluster.owner) })
		let client = try #require(GraphStore(home))
		#expect(client.remote)
		let direct = try #require(GraphStore(home, remote: false))
		#expect(direct.exec("SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE pid <> pg_backend_pid() AND datname = '\(cluster.database)'"))
		let started = Date()
		for _ in 0..<8 { _ = client.rows("SELECT 1") }
		#expect(client.rows("SELECT 1").first?.int(0) == 1)
		#expect(Date().timeIntervalSince(started) < 10)
		owner.stop()
	}

	@Test func migrationsBuildTheTablesOnceAndRevisionsOnlyGrow() throws {
		let home = clusterHome()
		defer { clusterDiscard(home) }
		let graph = try #require(GraphStore(home, remote: false))
		#expect(graph.rows("SELECT n FROM version").first?.int(0) == GraphStore.migrations.count)
		let tables = Set(graph.rows("SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'").map { $0.text(0) })
		#expect(["nodes", "edges", "revisions", "blobs", "file_revisions", "names", "texts", "vectors", "version", "imports"].allSatisfy(tables.contains))
		#expect(graph.vectors)
		#expect(graph.rows("SELECT count(*) FROM pg_indexes WHERE tablename = 'edges'").first?.int(0) == 4)
		#expect(graph.rows("SELECT count(*) FROM pg_indexes WHERE tablename = 'texts' AND indexdef LIKE '%gin%'").first?.int(0) == 1)
		#expect(graph.rows("SELECT count(*) FROM pg_indexes WHERE tablename = 'names' AND indexdef LIKE '%gin_trgm_ops%'").first?.int(0) == 1)

		#expect(graph.write(add: [GraphEdge(1, "task", 4, "depends", "task", 3, commit: "abc")], who: "tester"))
		let made = graph.rows("SELECT kind, id, who, change->>'edge', commit_sha FROM revisions ORDER BY rev")
		#expect(made.count == 3)
		#expect(made.last?.text(2) == "tester" && made.last?.text(3) == "add" && made.last?.text(4) == "abc")
		#expect(!graph.exec("UPDATE revisions SET who = 'someone'"))
		#expect(!graph.exec("DELETE FROM revisions"))
		#expect(!graph.exec("TRUNCATE revisions"))
		#expect(graph.counts().revisions == 3)

		#expect(!graph.exec("INSERT INTO edges (project, source_kind, source, rel, target_kind, target) VALUES (1, 'task', '8', 'depends', 'task', '9')"))
		#expect(graph.write(drop: [Drop(1, sourceKind: "task", sources: [4])]))
		#expect(graph.counts().edges == 0 && graph.counts().revisions == 4)
		#expect(graph.write(drop: [Drop(1)]) && graph.counts().revisions == 4)

		#expect(graph.exec("INSERT INTO blobs (hash, content) VALUES ('h1', $1::bytea)", [Data([0, 1, 255])]))
		#expect(graph.exec("INSERT INTO file_revisions (project, path, commit_sha, at, hash) VALUES (1, 'a.go', 'c1', now(), 'h1')"))
		#expect(graph.rows("SELECT content FROM blobs WHERE hash = 'h1'").first?.data(0) == Data([0, 1, 255]))
		#expect(graph.exec("INSERT INTO texts (project, kind, id, body) VALUES (1, 'task', '4', 'the running dogs')"))
		#expect(graph.rows("SELECT count(*) FROM texts WHERE search @@ plainto_tsquery('english', 'run dog')").first?.int(0) == 1)
		#expect(graph.exec("INSERT INTO vectors (project, kind, id, model, embedding) VALUES (1, 'task', '4', 'm', '[1,2,3]')"))
		#expect(graph.rows("SELECT embedding <-> '[1,2,4]' FROM vectors").first?.real(0) == 1)

		let second = try #require(GraphStore(home, remote: false))
		#expect(second.rows("SELECT count(*) FROM version").first?.int(0) == 1 && second.rows("SELECT n FROM version").first?.int(0) == GraphStore.migrations.count)
	}

	@Test func theChurnStepRemovesOnlyPairsOfTheSameEdgeDroppedAndAddedInOneWrite() throws {
		let home = clusterHome()
		defer { clusterDiscard(home) }
		let graph = try #require(GraphStore(home, remote: false))
		let edge = { (what: String, target: String, at: String, commit: String) in
			"(1, 'symbol', 'a.go#main', '\(at)', 'index', jsonb_build_object('edge', '\(what)', 'rel', 'references', 'kind', 'symbol', 'id', '\(target)'), '\(commit)')"
		}
		let rows = [edge("drop", "b.go#run", "2026-12-01T10:00:00Z", ""), edge("add", "b.go#run", "2026-12-01T10:00:00Z", ""),
			edge("drop", "c.go#old", "2026-12-01T10:00:00Z", ""), edge("add", "d.go#new", "2026-12-01T10:00:00Z", ""),
			edge("drop", "e.go#moved", "2026-12-02T10:00:00Z", "c1"), edge("add", "e.go#moved", "2026-12-02T10:00:00Z", "c2"),
			edge("add", "f.go#late", "2026-12-03T10:00:00Z", ""), edge("drop", "f.go#late", "2026-12-04T10:00:00Z", "")]
		#expect(graph.exec("INSERT INTO revisions (project, kind, id, at, who, change, commit_sha) VALUES " + rows.joined(separator: ", ")))
		#expect(graph.exec(GraphStore.migrations[GraphStore.migrations.count - 1]))
		let left = graph.rows("SELECT change->>'edge', change->>'id' FROM revisions WHERE project = 1 AND kind = 'symbol' ORDER BY rev").map { $0.text(0) + " " + $0.text(1) }
		#expect(left == ["drop c.go#old", "add d.go#new", "drop e.go#moved", "add e.go#moved", "add f.go#late", "drop f.go#late"])
		#expect(!graph.exec("DELETE FROM revisions"))
	}

	@Test func anEdgeDroppedAndAddedAgainUnchangedWritesNoRevision() throws {
		let home = clusterHome()
		defer { clusterDiscard(home) }
		let graph = try #require(GraphStore(home, remote: false))
		let kept = GraphEdge(1, "symbol", "a.go#main", "references", "symbol", "b.go#run", path: "a.go")
		let gone = GraphEdge(1, "symbol", "a.go#main", "references", "symbol", "c.go#old", path: "a.go")
		#expect(graph.write(add: [kept, gone]))
		let before = graph.counts().revisions
		let drop = Drop(1, sourceKind: "symbol", sources: ["a.go#main"], rels: ["references"])
		#expect(graph.write(drop: [drop], add: [kept]))
		let made = graph.rows("SELECT change->>'edge', change->>'id' FROM revisions WHERE rev > (SELECT max(rev) FROM revisions) - $1::int ORDER BY rev", [graph.counts().revisions - before])
		#expect(made.map { $0.text(0) + " " + $0.text(1) } == ["drop a.go#c.go#old"])
		#expect(graph.rows("SELECT target FROM edges WHERE project = 1 ORDER BY target").map { $0.text(0) } == ["a.go#b.go#run"])
		let moved = GraphEdge(1, "symbol", "a.go#main", "references", "symbol", "b.go#run", path: "a.go", commit: "c2")
		#expect(graph.write(drop: [drop], add: [moved]))
		#expect(graph.rows("SELECT commit_sha FROM edges WHERE project = 1").map { $0.text(0) } == ["c2"])
	}

	@Test func linksOfTheOldStoreAreImportedOnceAsEdgesWithTheirEnds() throws {
		let home = clusterHome()
		defer { clusterDiscard(home) }
		let file = NSTemporaryDirectory() + "slycbar-links-\(getpid())-\(UInt32.random(in: 0..<1_000_000))/slycbar.db"
		defer { try? FileManager.default.removeItem(atPath: (file as NSString).deletingLastPathComponent) }
		let old = try #require(Store(file, postgres: false))
		#expect(old.exec("INSERT INTO projects (id, root, state, at) VALUES (1, '/r', 'on', '2026-01-01T00:00:00Z')"))
		let rows: [[Any?]] = [
			[1, "task", 5, "depends", "task", "4", "", "", "2026-12-09T10:00:00Z"],
			[1, "task", 5, "changes", "file", "core/a.go", "core/a.go", "abc", "2026-12-09T10:00:01Z"],
			[1, "question", 9, "names", "file", "12", "core/a.go", "", "2026-12-09T10:00:02Z"],
			[1, "record", 3, "mentions", "symbol", "Start", "core/a.go", "", "2026-12-09T10:00:03Z"],
			[1, "concept", 2, "takes", "image", "8", "palette,type", "", "not a time"],
		]
		for row in rows {
			#expect(old.exec("INSERT INTO links (project_id, source_kind, source_id, rel, target_kind, target, path, commit_sha, at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", row))
		}
		let graph = try #require(GraphStore(home, remote: false))
		#expect(graph.importLinks(from: old) == 5)
		let counts = graph.counts()
		#expect(counts.edges == 5 && counts.nodes == 8)
		#expect(graph.rows("SELECT rel, target_kind, target, path, commit_sha FROM edges WHERE source_kind = 'record' AND source = '3'").first?.text(2) == "core/a.go#Start")
		#expect(graph.rows("SELECT target FROM edges WHERE source_kind = 'question'").first?.text(0) == "core/a.go")
		#expect(graph.rows("SELECT path FROM edges WHERE source_kind = 'concept'").first?.text(0) == "palette,type")
		#expect(graph.rows("SELECT to_char(at AT TIME ZONE 'UTC', 'HH24:MI:SS') FROM edges WHERE source_kind = 'task' AND rel = 'changes'").first?.text(0) == "10:00:01")
		#expect(graph.rows("SELECT count(*) FROM revisions WHERE change->>'edge' = 'add' AND who = 'import'").first?.int(0) == 5)
		#expect(graph.importLinks(from: old) == 0)
		#expect(graph.importLinks(from: old, force: true) == 5)
		#expect(graph.counts().edges == 5 && graph.counts().nodes == 8 && graph.counts().revisions == counts.revisions)
		#expect(graph.rows("SELECT rows FROM imports WHERE name = 'links'").first?.int(0) == 5)
	}

}
