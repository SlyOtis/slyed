import Foundation
import IOKit.ps
import Kit

public struct Load: Equatable {
	public struct Ticks: Equatable {
		public var busy: UInt64
		public var all: UInt64
	}

	public struct Limits: Equatable {
		public var cpu: Double
		public var memory: Double
		public var power: Double

		public init(cpu: Double, memory: Double, power: Double) {
			self.cpu = cpu
			self.memory = memory
			self.power = power
		}
	}

	public var cpu = 0.0
	public var memory = 0.0
	public var pressure = 1
	public var battery: Double?
	public var plugged = true
	public var saving = false
	public var heat = 0

	public init(cpu: Double = 0, memory: Double = 0, pressure: Int = 1, battery: Double? = nil, plugged: Bool = true, saving: Bool = false, heat: Int = 0) {
		self.cpu = cpu
		self.memory = memory
		self.pressure = pressure
		self.battery = battery
		self.plugged = plugged
		self.saving = saving
		self.heat = heat
	}

	public static var limits: Limits { Limits(cpu: Tools.number("limit.cpu"), memory: Tools.number("limit.memory"), power: Tools.number("limit.power")) }

	public static func ticks() -> Ticks? {
		var info = host_cpu_load_info()
		var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
		let read = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) } }
		guard read == KERN_SUCCESS else { return nil }
		let busy = UInt64(info.cpu_ticks.0) + UInt64(info.cpu_ticks.1) + UInt64(info.cpu_ticks.3)
		return Ticks(busy: busy, all: busy + UInt64(info.cpu_ticks.2))
	}

	public static func share(_ before: Ticks, _ after: Ticks) -> Double {
		guard after.all > before.all, after.busy >= before.busy else { return 0 }
		return min(100, Double(after.busy - before.busy) / Double(after.all - before.all) * 100)
	}

	static func used() -> Double {
		var stats = vm_statistics64()
		var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
		let read = withUnsafeMutablePointer(to: &stats) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) } }
		let total = Double(ProcessInfo.processInfo.physicalMemory)
		guard read == KERN_SUCCESS, total > 0 else { return 0 }
		let pages = Double(stats.internal_page_count) - Double(stats.purgeable_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
		return min(100, max(0, pages * Double(vm_kernel_page_size) / total * 100))
	}

	static func pressed() -> Int {
		var level: Int32 = 1
		var size = MemoryLayout<Int32>.size
		return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? Int(level) : 1
	}

	static func powered() -> (battery: Double?, plugged: Bool) {
		guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return (nil, true) }
		for source in list {
			guard let held = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any], held[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
				let now = held[kIOPSCurrentCapacityKey] as? Double, let full = held[kIOPSMaxCapacityKey] as? Double, full > 0 else { continue }
			return (now / full * 100, held[kIOPSPowerSourceStateKey] as? String != kIOPSBatteryPowerValue)
		}
		return (nil, true)
	}

	public static func read(since before: Ticks? = nil) -> Load {
		var first = before
		if first == nil {
			first = ticks()
			Thread.sleep(forTimeInterval: 1)
		}
		let power = powered()
		return Load(cpu: first.flatMap { before in ticks().map { share(before, $0) } } ?? 0, memory: used(), pressure: pressed(), battery: power.battery, plugged: power.plugged,
			saving: ProcessInfo.processInfo.isLowPowerModeEnabled, heat: ProcessInfo.processInfo.thermalState.rawValue)
	}

	public static func over() -> [String] {
		let limits = Load.limits
		return read(since: limits.cpu > 0 ? nil : ticks()).over(limits)
	}

	public func over(_ limits: Limits) -> [String] {
		var said: [String] = []
		if limits.cpu > 0, cpu >= limits.cpu { said.append("cpu at \(Int(cpu))%, the limit is \(Int(limits.cpu))%") }
		if limits.memory > 0, memory >= limits.memory { said.append("memory at \(Int(memory))%, the limit is \(Int(limits.memory))%") }
		if limits.memory > 0, pressure >= 4 { said.append("memory pressure is critical") }
		if limits.power > 0, let battery, !plugged, battery <= limits.power { said.append("battery at \(Int(battery))% and not plugged in, the limit is \(Int(limits.power))%") }
		if limits.power > 0, heat >= 2 { said.append("the machine is hot, thermal state " + (heat == 2 ? "serious" : "critical")) }
		return said
	}

	public func level(_ limits: Limits) -> String {
		if !over(limits).isEmpty { return "saving" }
		let near = (limits.cpu > 0 && cpu >= limits.cpu * 0.8) || (limits.memory > 0 && (memory >= limits.memory * 0.9 || pressure >= 2))
		return near || saving || !plugged || heat >= 1 ? "eased" : "full"
	}
}
