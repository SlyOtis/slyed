import Foundation
import Kit

enum Secrets {
	static let rules: [(pattern: String, template: String)] = [
		(#"-----BEGIN [A-Z ]*PRIVATE KEY[A-Z ]*-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY[A-Z ]*-----|\z)"#, "[redacted]"),
		(#"(?<![A-Za-z0-9])(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{20,}|xox[abposr]-[A-Za-z0-9-]{10,}|(AKIA|ASIA)[0-9A-Z]{16}(?![0-9A-Z]))"#, "[redacted]"),
		(#"(?i)(authorization["']?[ \t]*[:=][ \t]*["']?bearer[ \t]+)[^\s"',]+"#, "$1[redacted]"),
		(#"(?im)^([ \t]*(export[ \t]+)?[A-Z0-9_.-]*(SECRET|TOKEN|PASSWORD|API_KEY|PRIVATE)[A-Z0-9_.-]*=)[^\s][^\r\n]*"#, "$1[redacted]"),
	]
	static let stands = ["example", "placeholder", "changeme", "change_me", "change-me", "dummy", "redacted", "your_", "your-", "xxxx", "****", "...", "<", "${", "$(", "\\(", "{{"]
	static let empties: Set<String> = ["", "true", "false", "none", "null", "nil", "undefined", "token", "password", "secret", "key", "value"]
	static let samples: Set<String> = ["example", "sample", "template", "dist", "defaults"]

	static func redact(_ text: String, _ spare: (String, Bool) -> Bool = { _, _ in false }) -> String {
		rules.reduce(text) { held, rule in
			guard let pattern = try? NSRegularExpression(pattern: rule.pattern) else { return held }
			let made = NSMutableString(string: held)
			for match in pattern.matches(in: held, range: NSRange(held.startIndex..., in: held)).reversed() {
				let assigned = rule.template.hasPrefix("$1")
				let from = assigned ? NSMaxRange(match.range(at: 1)) : match.range.location
				guard !spare((held as NSString).substring(with: NSRange(location: from, length: NSMaxRange(match.range) - from)), assigned) else { continue }
				made.replaceCharacters(in: match.range, with: pattern.replacementString(for: match, in: held, offset: 0, template: rule.template))
			}
			return made as String
		}
	}

	static func placeholder(_ value: String, assigned: Bool) -> Bool {
		var word = value.trimmingCharacters(in: .whitespaces)
		if assigned, let quote = word.first, "\"'`".contains(quote), let end = word.dropFirst().firstIndex(of: quote) {
			word = String(word[word.index(after: word.startIndex)..<end])
		} else if assigned {
			word = word.replacing(#/\s+(#|//).*$/#, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " \t;,"))
			if word.contains(" ") || word.contains("(") || word.hasPrefix("=") || word.hasPrefix("$") || word.wholeMatch(of: #/[A-Za-z_]+([.\[][A-Za-z_"'\]]*)+/#) != nil { return true }
		}
		let lower = word.lowercased()
		return empties.contains(lower) || lower.hasPrefix("$") || lower.allSatisfy(\.isNumber) || stands.contains { lower.contains($0) }
	}

	static func held(_ line: String) -> Bool {
		redact(line) { placeholder($0, assigned: $1) } != line
	}

	static func scan(_ diff: String) -> [String] {
		var found: [String] = []
		var path = ""
		var at = 0
		var inside = false
		for line in diff.components(separatedBy: "\n") {
			if line.hasPrefix("diff --git ") {
				inside = false
			} else if !inside, line.hasPrefix("+++ ") {
				path = String(line.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: "\t\r"))
				if path.hasPrefix("b/") { path.removeFirst(2) }
			} else if let hunk = line.firstMatch(of: #/^@@ -\S+ \+(\d+)/#) {
				inside = true
				at = Int(hunk.1) ?? 0
			} else if inside, line.hasPrefix("+") {
				if held(String(line.dropFirst())) { found.append("\(path):\(at)") }
				at += 1
			}
		}
		return found
	}

	static func environment(_ path: String) -> Bool {
		let name = (path as NSString).lastPathComponent
		guard name == ".env" || name.hasPrefix(".env.") || name.hasSuffix(".env") else { return false }
		return !samples.contains((name as NSString).pathExtension)
	}
}

extension Tasks {
	static func leaks(_ range: String) -> [String] {
		let added = git(["-c", "core.quotePath=false", "diff", "--name-only", "--no-renames", "--diff-filter=A", range])
		let lines = git(["-c", "core.quotePath=false", "diff", "--no-color", "--no-ext-diff", "--no-textconv", "--unified=0", "--src-prefix=a/", "--dst-prefix=b/", range])
		guard added.code == 0, lines.code == 0 else { return ["the diff \(range) did not read"] }
		return added.out.components(separatedBy: "\n").filter(Secrets.environment).map { $0 + ", a tracked env file" } + Secrets.scan(lines.out)
	}

	static func sealed(_ file: String, _ range: String) -> Bool {
		guard Tools.number("gate.secrets") > 0 else { return true }
		let found = leaks(range)
		guard !found.isEmpty, let store = store() else { return found.isEmpty }
		let id = get(file, "id")
		Base.say("task \(id): adds what reads as a secret, not landed")
		found.forEach { Base.say("  " + $0) }
		let text = "Task \(id), \(get(file, "title")), adds what reads as a secret and is not landed: \(found.joined(separator: "; ")). What is to be done with it?"
		guard store.rows("SELECT 1 FROM questions WHERE project_id = ? AND task_id = ? AND text = ?", [project, row(file), text]).isEmpty else { return false }
		let label = question(file, text, "a secret that reaches \(dev) stays in its history", "text", [], options: ["I took it out of the branch, carry on", "It is not a secret, I set gate.secrets to 0", "Send it back to the worker to take it out"], summary: "task \(id) adds a secret at \(found[0])")
		Base.say("task \(id): blocked, \(label) is asked of the user")
		return false
	}
}
