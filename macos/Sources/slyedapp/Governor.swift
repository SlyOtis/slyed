import AppKit
import Core
import SwiftUI

final class Governor: ObservableObject {
	static let shared = Governor()
	@Published var load = Load()
	@Published var level = "full"
	@Published var seen = true
	@Published var own = 0.0
	@Published var footprint = 0.0
	var limits = Load.Limits(cpu: 85, memory: 90, power: 20)
	private var ticks: Load.Ticks?
	private var spent: (at: Date, time: Double)?
	private var rounds = 0

	var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
	var still: Bool { !seen || level == "saving" || calm }
	var frame: Double { level == "full" ? 1.0 / 30 : 1.0 / 10 }
	var rate: Int { level == "full" ? 30 : level == "eased" ? 15 : 5 }
	var why: [String] { load.over(limits) }

	func due() -> Bool {
		rounds += 1
		return rounds % (level == "saving" ? 3 : level == "eased" ? 2 : 1) == 0
	}

	func read() {
		let before = ticks
		let earlier = spent
		let limits = limits
		DispatchQueue.global(qos: .utility).async {
			let now = Load.ticks()
			let load = before.map { Load.read(since: $0) } ?? Load()
			var used = rusage()
			getrusage(RUSAGE_SELF, &used)
			let time = Double(used.ru_utime.tv_sec + used.ru_stime.tv_sec) + Double(used.ru_utime.tv_usec + used.ru_stime.tv_usec) / 1_000_000
			let at = Date()
			let own = earlier.map { max(0, (time - $0.time) / max(0.001, at.timeIntervalSince($0.at)) * 100) } ?? 0
			var info = task_vm_info_data_t()
			var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
			let got = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
			let footprint = got == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
			DispatchQueue.main.async {
				self.ticks = now
				self.spent = (at, time)
				guard before != nil else { return }
				var load = load
				load.cpu = (self.load.cpu + load.cpu) / 2
				let level = load.level(limits)
				if self.load != load { self.load = load }
				if self.level != level { self.level = level }
				if abs(self.own - own) >= 1 { self.own = own }
				if abs(self.footprint - footprint) >= 1 { self.footprint = footprint }
			}
		}
	}
}
