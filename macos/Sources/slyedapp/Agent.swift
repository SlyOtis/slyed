import AppKit
import Core
import enum Kit.Agents
import SwiftUI

struct Agent: Identifiable, Equatable {
	let id: Int
	let name: String
	let dir: String
	let status: String
	let files: [String]
	let acts: [String: String]
	let socket: String
	let last: String
	let questions: [String]
	let sid: String
	let logs: [String]
	let since: Double
	let check: Agents.Check?

	var labels: [String] {
		questions.map { $0.components(separatedBy: "\t")[0] }
	}

	var state: String {
		Agents.state(status, labels)
	}

	var why: String {
		Agents.why(status, labels)
	}

	var answer: Agents.Check? {
		status == "idle" ? check : nil
	}

	var color: Color {
		state == "working" ? Ink.busy : state == "idle" ? Color.white.opacity(0.4) : Ink.warn
	}
}
