import Foundation
import Testing
@testable import Core

@Suite struct LoadTests {
	let limits = Load.Limits(cpu: 85, memory: 90, power: 20)

	@Test func aCalmPluggedMachineIsOverNothingAndRunsFull() {
		let load = Load(cpu: 30, memory: 60)
		#expect(load.over(limits).isEmpty)
		#expect(load.level(limits) == "full")
	}

	@Test func eachLimitReachedIsNamedWithItsNumbers() {
		#expect(Load(cpu: 91, memory: 60).over(limits) == ["cpu at 91%, the limit is 85%"])
		#expect(Load(cpu: 10, memory: 95).over(limits) == ["memory at 95%, the limit is 90%"])
		#expect(Load(cpu: 10, memory: 50, pressure: 4).over(limits) == ["memory pressure is critical"])
		#expect(Load(battery: 12, plugged: false).over(limits) == ["battery at 12% and not plugged in, the limit is 20%"])
		#expect(Load(heat: 2).over(limits) == ["the machine is hot, thermal state serious"])
		#expect(Load(cpu: 91).level(limits) == "saving")
	}

	@Test func aLowBatteryThatChargesIsNotOverThePowerLimit() {
		#expect(Load(battery: 5, plugged: true).over(limits).isEmpty)
	}

	@Test func aLimitOfZeroIsNoLimit() {
		#expect(Load(cpu: 100, memory: 100, pressure: 4, battery: 1, plugged: false, heat: 3).over(Load.Limits(cpu: 0, memory: 0, power: 0)).isEmpty)
	}

	@Test func batteryLowPowerModeWarmthAndNearnessEase() {
		#expect(Load(battery: 80, plugged: false).level(limits) == "eased")
		#expect(Load(saving: true).level(limits) == "eased")
		#expect(Load(heat: 1).level(limits) == "eased")
		#expect(Load(cpu: 70).level(limits) == "eased")
		#expect(Load(memory: 50, pressure: 2).level(limits) == "eased")
	}

	@Test func theShareOfTwoTickReadsIsThePercentBusyBetweenThem() {
		#expect(Load.share(Load.Ticks(busy: 100, all: 1000), Load.Ticks(busy: 150, all: 1200)) == 25)
		#expect(Load.share(Load.Ticks(busy: 100, all: 1000), Load.Ticks(busy: 100, all: 1000)) == 0)
	}

	@Test func aReadOfThisMachineIsWithinItsRanges() {
		let load = Load.read()
		#expect(load.cpu >= 0 && load.cpu <= 100)
		#expect(load.memory > 0 && load.memory <= 100)
		#expect([1, 2, 4].contains(load.pressure))
	}
}
