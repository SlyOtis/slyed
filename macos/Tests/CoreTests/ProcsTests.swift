import Foundation
import Testing
@testable import Core

private let table = Procs.parse("""
  10     1   2.5  20480   1:02.50 Fri Dec 25 18:00:00 2026     /usr/local/bin/claude
  11    10   0.0   1024   0:00.10 Fri Dec 25 18:00:01 2026     /bin/sh
  12    11  40.0  51200   0:03.00 Fri Dec 25 18:00:02 2026     /Applications/My Tools/node
  13     1   0.0   2048   0:00.00 Fri Dec 25 18:00:03 2026     postgres
  20     1   9.0   4096   0:09.00 Fri Dec 25 17:00:00 2026     other
""")

private func run(_ attrs: [String: Any]) -> Run {
	Run(id: "r", project: 1, attrs: attrs)
}

@Test func theProcessTableReadsTimesMemoryAndNamesWithSpaces() {
	#expect(table.count == 5 && table[0].spent == 62.5 && table[0].memory == 20480 && table[0].started == "Fri Dec 25 18:00:00 2026" && table[2].name == "node" && table[3].name == "postgres" && table[2].parent == 11)
}

@Test func theTreeOfAPidHoldsItsDescendantsAndNothingElse() {
	#expect(Procs.tree(10, table).map(\.pid) == [10, 11, 12])
	#expect(Procs.tree(99, table).isEmpty)
}

@Test func theListeningPortsOfLsofAreGroupedByPid() {
	#expect(Procs.ports("p12\nf5\nn*:3000\nf6\nn[::1]:3000\nf7\nn127.0.0.1:5173\np13\nf3\nn*:5432\n") == [12: [3000, 5173], 13: [5432]])
}

@Test func onlyRecordedProcessesStillTheSameAreLeftAndTheSparedOnesStay() {
	let held = Set(table.map(\.key).filter { !$0.hasPrefix("20|") } + ["20|Fri Dec 25 16:00:00 2026"])
	#expect(Procs.left(held, table, root: 10, sparing: []).map(\.pid) == [11, 12])
	#expect(Procs.left(held, table, root: 10, sparing: [12]).map(\.pid) == [11])
}

@Test func cpuUsedSinceTheLastBusyLookIsBusyAndAQuietLookKeepsTheBaseline() {
	let first = Procs.measured([:], Procs.tree(10, table), over: 1)
	#expect(first.busy && first.changed && first.held.count == 3)
	let quiet = Procs.measured(first.held, Procs.tree(10, table), over: 60)
	#expect(!quiet.busy && !quiet.changed && quiet.held == first.held)
}

@Test func anAgentWithNoOutputAndNoCpuForTheLimitIsIdle() {
	let now = Date()
	let past = ISO8601DateFormatter()
	past.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
	let began = past.string(from: now.addingTimeInterval(-3630))
	#expect(Procs.idle(run(["start": began, "log": "/nothing"]), now: now, limit: 30) == 60)
	#expect(Procs.idle(run(["start": began, "active": past.string(from: now.addingTimeInterval(-60)), "log": "/nothing"]), now: now, limit: 30) == nil)
	#expect(Procs.idle(run(["start": began, "log": "/nothing"]), now: now, limit: 0) == nil)
}
