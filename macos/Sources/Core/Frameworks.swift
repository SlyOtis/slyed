import Foundation
import Kit
import Store

extension Design {
	static let frameworksFile = Base.data + "/frameworks.json"
	static let frameworksBuiltin = #"""
[
	{"name": "compose", "files": ["kt"], "draws": "@Composable\\b(?:\\s*@\\w+(?:\\([^)]*\\))?)*\\s+(?:(?:public|internal|private|protected|inline|override|actual|expect)\\s+)*fun\\s+(?:<[^>]*>\\s*)?(?:\\w+\\.)?([A-Z]\\w*)\\s*\\(", "skip": "Preview$"},
	{"name": "flutter", "files": ["dart"], "draws": "\\bclass\\s+([A-Z]\\w*)\\s+extends\\s+(?:Stateless|Stateful|Consumer|ConsumerStateful|Hook|HookConsumer)Widget\\b"}
]
"""#

	struct Framework {
		let name: String
		let files: Set<String>
		let draws: NSRegularExpression
		let skip: NSRegularExpression?
	}

	static func frameworks(_ builtin: String, _ own: String) -> [Framework] {
		func read(_ text: String) -> [Framework] {
			let rows = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [Json] ?? []
			return rows.compactMap { row in
				guard let name = row["name"] as? String, !name.isEmpty, let files = row["files"] as? [String], !files.isEmpty, let draws = (row["draws"] as? String).flatMap({ try? NSRegularExpression(pattern: $0) }), draws.numberOfCaptureGroups >= 1 else { return nil }
				return Framework(name: name, files: Set(files.map { $0.lowercased() }), draws: draws, skip: (row["skip"] as? String).flatMap { try? NSRegularExpression(pattern: $0) })
			}
		}
		let mine = read(own)
		return mine + read(builtin).filter { base in !mine.contains { $0.name == base.name } }
	}

	static let known = frameworks(frameworksBuiltin, Base.read(frameworksFile))
	static let called = try? NSRegularExpression(pattern: "\\b([A-Z]\\w*)\\s*[(<{]")

	static func framed(_ root: String, _ rules: [Framework]) -> (parts: [Part], ties: [(from: String, to: String)], links: [Link]) {
		guard !root.isEmpty, !rules.isEmpty else { return ([], [], []) }
		let wanted = rules.reduce(into: Set<String>()) { $0.formUnion($1.files) }
		let paths = Base.run("/usr/bin/git", ["ls-files", "-z"], dir: root).out.split(separator: "\0").map(String.init).filter { wanted.contains(($0 as NSString).pathExtension.lowercased()) }.sorted()
		var parts: [Part] = []
		var bodies: [String: String] = [:]
		var texts: [String: String] = [:]
		var spans: [String: [(key: String, range: NSRange)]] = [:]
		for path in paths.prefix(5000) {
			let text = Base.read(root + "/" + path)
			guard !text.isEmpty else { continue }
			texts[path] = text
			let whole = text as NSString
			var found: [(name: String, at: Int, named: Int, kept: Bool)] = []
			for rule in rules where rule.files.contains((path as NSString).pathExtension.lowercased()) {
				for match in rule.draws.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
					let name = whole.substring(with: match.range(at: 1))
					found.append((name, match.range.location, match.range(at: 1).location, rule.skip?.firstMatch(in: name, range: NSRange(location: 0, length: (name as NSString).length)) == nil))
				}
			}
			found.sort { $0.at < $1.at }
			for (n, one) in found.enumerated() where one.kept {
				let key = "r:" + path + "#" + one.name
				guard bodies[key] == nil else { continue }
				let end = n + 1 < found.count ? found[n + 1].at : whole.length
				bodies[key] = whole.substring(with: NSRange(location: one.at, length: end - one.at))
				spans[path, default: []].append((key, NSRange(location: one.at, length: end - one.at)))
				parts.append(Part(key: key, name: one.name, path: path, line: whole.substring(to: one.named).reduce(1) { $1 == "\n" ? $0 + 1 : $0 }, symbol: false))
			}
		}
		let named = Dictionary(grouping: parts, by: \.name)
		var ties: [(from: String, to: String)] = []
		for part in parts {
			let body = (bodies[part.key] ?? "") as NSString
			var seen: Set<String> = []
			for match in called?.matches(in: body as String, range: NSRange(location: 0, length: body.length)) ?? [] {
				let name = body.substring(with: match.range(at: 1))
				guard name != part.name, seen.insert(name).inserted, let owners = named[name] else { continue }
				if let to = owners.count == 1 ? owners.first : owners.first(where: { $0.path == part.path }) { ties.append((part.key, to.key)) }
			}
		}
		return (parts, ties, destinations(texts, parts, spans))
	}
}
