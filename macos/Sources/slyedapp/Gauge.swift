import AppKit
import SwiftUI

struct Gauge: View {
	@ObservedObject var governor = Governor.shared

	var tint: Color { governor.level == "saving" ? Ink.bad : governor.level == "eased" ? Ink.warn : Ink.good }

	var said: String {
		let load = governor.load
		var lines = ["The machine: cpu \(Int(load.cpu))% of a limit of \(Int(governor.limits.cpu))%, memory \(Int(load.memory))% of a limit of \(Int(governor.limits.memory))%" + (load.pressure >= 4 ? ", pressure critical" : load.pressure >= 2 ? ", pressure rising" : "")]
		lines.append(load.battery.map { "Power: battery \(Int($0))%, " + (load.plugged ? "plugged in" : "on battery, the limit is \(Int(governor.limits.power))%") } ?? "Power: plugged in, no battery")
		if load.saving { lines.append("Low power mode is on") }
		if load.heat > 0 { lines.append("Thermal state " + ["nominal", "fair", "serious", "critical"][min(load.heat, 3)]) }
		lines.append("Slyed itself: cpu \(Int(governor.own))%, memory \(Int(governor.footprint)) MB")
		switch governor.level {
		case "saving": lines.append("Saving: " + governor.why.joined(separator: "; ") + ". The loop starts no agent, animations stand still and polling runs at a third")
		case "eased": lines.append("Eased: animations run at a third of the frames and polling at half")
		default: lines.append("Full: nothing is held back")
		}
		return lines.joined(separator: "\n")
	}

	var body: some View {
		HStack(spacing: 7) {
			Circle().fill(tint).frame(width: 6, height: 6)
			if governor.level != "full" {
				Text(governor.level).foregroundStyle(tint)
			}
			Text("cpu \(Int(governor.load.cpu))%")
			Text("mem \(Int(governor.load.memory))%")
			if let battery = governor.load.battery {
				Label("\(Int(battery))%", systemImage: governor.load.plugged ? "bolt.fill" : "battery.50").labelStyle(.titleAndIcon)
			}
		}
		.tip(said)
	}
}
