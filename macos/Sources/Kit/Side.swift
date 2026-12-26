import Foundation

public enum Side: String {
	case slyed

	public var plugin: String { "slyed@slyed" }
	public var bin: String { Base.home + "/.local/bin/" + rawValue }

	static func off(_ side: Side, _ sid: String) -> String {
		Base.cache + "/off/" + side.rawValue + "/" + sid
	}

	public static func silent(_ side: Side, _ sid: String) -> Bool {
		!sid.isEmpty && FileManager.default.fileExists(atPath: off(side, sid))
	}

	public static func session(_ side: Side, _ sid: String, on: Bool) -> Int32 {
		guard !sid.isEmpty else { return Base.fail("--session takes a session id", 2) }
		let file = off(side, sid)
		if on {
			try? FileManager.default.removeItem(atPath: file)
		} else {
			try? FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
			Base.write(file, "")
		}
		Base.say("\(side.rawValue) is \(on ? "on" : "off") for session \(sid); its hooks \(on ? "run again" : "return at once") from the next event")
		return 0
	}

	public static func folder(_ side: Side, _ root: String, on: Bool) -> Int32 {
		let path = root + "/.claude/settings.local.json"
		let merged = Tools.merge(path) { all in
			var plugins = all["enabledPlugins"] as? Json ?? [:]
			plugins[side.plugin] = on
			all["enabledPlugins"] = plugins
		}
		guard merged else { return Base.fail("\(path) is not json and is left as it is") }
		Base.say("\(side.plugin) is \(on ? "on" : "off") in \(root); /reload-plugins applies it to a running session")
		return 0
	}
}
