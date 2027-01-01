import Foundation
import Kit

// How the screens of an app are wired to each other, read from the code: the routes a web router maps to its pages and the
// links that lead to those routes, and in Compose the destinations of a sealed screen type or a NavHost and the places that
// open them. Each link runs from the part the user is on to the part that opens, labelled with the route or the destination.
extension Design {
	struct Link {
		let from: String
		let to: String
		let label: String
	}

	static let routeTable = try? NSRegularExpression(pattern: "[\"'`](/[^\"'`\\s]*)[\"'`]\\s*:\\s*\\{[^{}]*?import\\(\\s*[\"'`]([^\"'`]+)[\"'`]\\s*\\)")
	static let routeList = try? NSRegularExpression(pattern: "path\\s*:\\s*[\"'`](/[^\"'`]*)[\"'`][^{}]*?(?:component|element|Component)\\s*:\\s*(?:\\(\\)\\s*=>\\s*import\\(\\s*[\"'`]([^\"'`]+)[\"'`]\\s*\\)|<?\\s*([A-Z]\\w*))")
	static let leads = try? NSRegularExpression(pattern: "(?:\\bhref|\\bto)\\s*=\\s*[\"'{`]*(/[^\"'`\\s>]*)|(?:navigate|goto|push)\\(\\s*[\"'`](/[^\"'`]*)")

	static func groups(_ match: NSTextCheckingResult, _ text: NSString, _ at: Int) -> String? {
		let range = match.range(at: at)
		return range.location == NSNotFound ? nil : text.substring(with: range)
	}

	// The part an import path names: the aliases and relative steps in front are dropped and the rest must end the part's path.
	static func imported(_ path: String, _ parts: [Part]) -> Part? {
		let kept = path.split(separator: "/").drop { $0.hasPrefix("@") || $0.hasPrefix(".") || $0.hasPrefix("~") || $0.hasPrefix("$") }.joined(separator: "/")
		guard !kept.isEmpty else { return nil }
		return parts.first { $0.path == kept || $0.path.hasSuffix("/" + kept) }
	}

	static func segments(_ path: String) -> [String] {
		String(path.split(separator: "?").first ?? "").split(separator: "#").first.map { $0.split(separator: "/").map(String.init) } ?? []
	}

	// The route a link leads to: every segment equal, or a parameter on either side; an exact route wins over one with parameters.
	static func route(_ link: String, _ routes: [(path: String, part: Part)]) -> (path: String, part: Part)? {
		let wanted = segments(link).map { $0.contains("{") || $0.hasPrefix("$") ? "*" : $0 }
		let fits = routes.filter { route in
			let have = segments(route.path)
			return have.count == wanted.count && zip(have, wanted).allSatisfy { $0 == $1 || $0.hasPrefix(":") || $0.hasPrefix("[") || $1 == "*" }
		}
		return fits.first { segments($0.path) == wanted } ?? fits.first
	}

	static func routed(_ root: String, _ parts: [Part], _ sources: [String: String]) -> [Link] {
		guard !root.isEmpty, !parts.isEmpty else { return [] }
		let wanted: Set<String> = ["ts", "js", "mjs", "svelte", "vue", "tsx", "jsx"]
		let paths = Base.run("/usr/bin/git", ["ls-files", "-z"], dir: root).out.split(separator: "\0").map(String.init).filter { wanted.contains(($0 as NSString).pathExtension.lowercased()) }
		let held = Dictionary(parts.compactMap { part in sources[part.key].map { (part.path, $0) } }, uniquingKeysWith: { first, _ in first })
		var routes: [(path: String, part: Part)] = []
		for path in paths.prefix(5000) {
			let text = held[path] ?? Base.read(root + "/" + path)
			guard text.contains("import(") || text.contains("path") else { continue }
			let whole = text as NSString
			let range = NSRange(location: 0, length: whole.length)
			for match in routeTable?.matches(in: text, range: range) ?? [] {
				if let at = groups(match, whole, 1), let file = groups(match, whole, 2), let part = imported(file, parts) { routes.append((at, part)) }
			}
			for match in routeList?.matches(in: text, range: range) ?? [] {
				guard let at = groups(match, whole, 1) else { continue }
				if let file = groups(match, whole, 2), let part = imported(file, parts) {
					routes.append((at, part))
				} else if let name = groups(match, whole, 3), let part = parts.first(where: { $0.name == name }) {
					routes.append((at, part))
				}
			}
		}
		guard !routes.isEmpty else { return [] }
		var links: [Link] = []
		for part in parts {
			guard let text = sources[part.key], !text.isEmpty else { continue }
			let whole = text as NSString
			for match in leads?.matches(in: text, range: NSRange(location: 0, length: whole.length)) ?? [] {
				guard let lead = groups(match, whole, 1) ?? groups(match, whole, 2), let found = route(lead, routes) else { continue }
				links.append(Link(from: part.key, to: found.part.key, label: found.path))
			}
		}
		return links
	}

	// Compose: a case of a sealed screen type renders its screen in a `Case -> Screen(` branch, or a NavHost renders it in
	// `composable("route") { Screen() }`. A case built, or a route navigated to, inside a branch leads from that branch's
	// screen; anywhere else it leads from the composable it is written in.
	static func destinations(_ texts: [String: String], _ parts: [Part], _ spans: [String: [(key: String, range: NSRange)]]) -> [Link] {
		let named = Dictionary(parts.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
		// A destination is a case of a sealed type or an enum named for what it picks, a screen, a route, a tab or a sub tab.
		let sealed = try? NSRegularExpression(pattern: "(?:sealed\\s+(?:interface|class)|enum\\s+class)\\s+(\\w*(?:Screen|Route|Destination|Tab|Sub|Page)\\w*)")
		var types: Set<String> = []
		for text in texts.values where text.contains("sealed") || text.contains("enum class") {
			let whole = text as NSString
			for match in sealed?.matches(in: text, range: NSRange(location: 0, length: whole.length)) ?? [] {
				if let name = groups(match, whole, 1) { types.insert(name) }
			}
		}
		let arm = try? NSRegularExpression(pattern: "\\n[ \\t]*(?:is\\s+)?[\\w.\"]+(?:\\([^)\\n]*\\))?(?:\\s*,\\s*(?:is\\s+)?[\\w.\"]+)*\\s*->")
		var links: [Link] = []
		func owner(_ path: String, _ at: Int) -> String? {
			spans[path]?.filter { NSLocationInRange(at, $0.range) }.min { $0.range.length < $1.range.length }?.key
		}
		// First every branch that draws a screen, a call named for one such as `Screen` or `Page` and not a strip of tabs or an empty state, `Tab.Home -> HomeScreen(` or `is Overlay.Web, Overlay.Page -> pages.WebScreen(`, over every type, so a step taken inside a branch of one type leads from the screen a branch of another draws.
		var shown: [String: [String: Part]] = [:]
		var branches: [(path: String, range: NSRange, screen: Part, own: Set<String>)] = []
		for type in types.sorted() {
			guard let render = try? NSRegularExpression(pattern: "(?:is\\s+)?" + type + "\\.(\\w+)\\b([^\\n]*?)->\\s*\\{?\\s*(?:[a-z]\\w*\\.)*([A-Z]\\w*)\\s*\\("),
				let more = try? NSRegularExpression(pattern: "\\b" + type + "\\.(\\w+)\\b") else { continue }
			for (path, text) in texts where text.contains(type + ".") {
				let whole = text as NSString
				for match in render.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
					guard let first = groups(match, whole, 1), let name = groups(match, whole, 3), ["Screen", "Page", "View", "Sheet", "Dialog"].contains(where: name.hasSuffix), let screen = named[name] else { continue }
					let head = match.range(at: 2)
					let cases = [first] + more.matches(in: text, range: head).compactMap { groups($0, whole, 1) }
					cases.forEach { shown[type, default: [:]][$0] = screen }
					// A branch runs to the next line that opens another branch of the same `when`.
					let start = match.range.location
					let rest = NSRange(location: NSMaxRange(match.range), length: min(whole.length, start + 4000) - NSMaxRange(match.range))
					let end = rest.length > 0 ? (arm?.firstMatch(in: text, range: rest)?.range.location ?? NSMaxRange(rest)) : NSMaxRange(match.range)
					branches.append((path, NSRange(location: start, length: end - start), screen, Set(cases.map { type + "." + $0 })))
				}
			}
		}
		for type in types.sorted() {
			guard let drawn = shown[type],
				let built = try? NSRegularExpression(pattern: "(?<!is\\s)\\b" + type + "\\.([A-Z]\\w*)\\b(?!\\s*(?:->|,\\s*(?:is\\s+)?" + type + "))") else { continue }
			for (path, text) in texts where text.contains(type + ".") {
				let whole = text as NSString
				for match in built.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
					guard let goal = groups(match, whole, 1), let to = drawn[goal] else { continue }
					let at = match.range.location
					if let branch = branches.filter({ $0.path == path && NSLocationInRange(at, $0.range) }).min(by: { $0.range.length < $1.range.length }) {
						if !branch.own.contains(type + "." + goal) { links.append(Link(from: branch.screen.key, to: to.key, label: goal)) }
					} else if let from = owner(path, at) {
						links.append(Link(from: from, to: to.key, label: goal))
					}
				}
			}
		}
		let host = try? NSRegularExpression(pattern: "composable\\(\\s*(?:route\\s*=\\s*)?[\"']([^\"']+)[\"'][^)]*\\)\\s*\\{[^}]*?\\b([A-Z]\\w*)\\s*\\(")
		let go = try? NSRegularExpression(pattern: "navigate\\(\\s*[\"']([^\"'?]+)")
		var places: [String: Part] = [:]
		for text in texts.values where text.contains("composable(") {
			let whole = text as NSString
			for match in host?.matches(in: text, range: NSRange(location: 0, length: whole.length)) ?? [] {
				if let route = groups(match, whole, 1), let name = groups(match, whole, 2), let screen = named[name] {
					places[String(route.split(separator: "/").first ?? "")] = screen
				}
			}
		}
		if !places.isEmpty {
			for (path, text) in texts where text.contains("navigate(") {
				let whole = text as NSString
				for match in go?.matches(in: text, range: NSRange(location: 0, length: whole.length)) ?? [] {
					guard let route = groups(match, whole, 1), let to = places[String(route.split(separator: "/").first ?? "")], let from = owner(path, match.range.location) else { continue }
					links.append(Link(from: from, to: to.key, label: route))
				}
			}
		}
		return links
	}
}
