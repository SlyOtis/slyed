import Foundation
import Kit

enum Trees {
	struct Change {
		let path: String
		let before: Bool
		let after: Bool
	}

	static func git(_ dir: String, _ args: [String], index: String? = nil, input: String? = nil) -> (code: Int32, out: String) {
		Base.run("/usr/bin/git", ["-C", dir] + args, input: input, env: Base.tools().merging(index.map { ["GIT_INDEX_FILE": $0] } ?? [:]) { _, set in set })
	}

	static func top(_ root: String) -> String? {
		let found = git(root, ["rev-parse", "--show-toplevel"])
		return found.code == 0 ? found.out.trimmingCharacters(in: .newlines) : nil
	}

	static func take(_ root: String, _ index: String) -> String? {
		guard git(root, ["add", "-A", "--", "."], index: index).code == 0 else { return nil }
		let made = git(root, ["write-tree"], index: index)
		return made.code == 0 ? made.out.trimmingCharacters(in: .newlines) : nil
	}

	static func before(_ root: String, _ index: String) -> String? {
		let real = git(root, ["rev-parse", "--path-format=absolute", "--git-path", "index"])
		guard real.code == 0 else { return nil }
		try? FileManager.default.removeItem(atPath: index)
		try? FileManager.default.copyItem(atPath: real.out.trimmingCharacters(in: .newlines), toPath: index)
		return take(root, index)
	}

	static func changes(_ root: String, _ before: String, _ after: String) -> [Change]? {
		let found = git(root, ["diff-tree", "-r", "-z", "--no-renames", before, after])
		guard found.code == 0 else { return nil }
		let parts = found.out.split(separator: "\0").map(String.init)
		return stride(from: 0, to: parts.count - 1, by: 2).compactMap { at in
			let modes = parts[at].dropFirst().split(separator: " ").prefix(2)
			guard !modes.contains("160000") else { return nil }
			return Change(path: parts[at + 1], before: modes.first != "000000", after: modes.last != "000000")
		}
	}

	static func later(_ top: String, _ changes: [Change], _ moved: Set<String>) -> String? {
		let fm = FileManager.default
		let turned = Set(changes.map(\.path))
		func kind(_ path: String) -> FileAttributeType? {
			(try? fm.attributesOfItem(atPath: top + "/" + path))?[.type] as? FileAttributeType
		}
		return changes.first { change in
			if moved.contains(change.path) { return true }
			var parent = (change.path as NSString).deletingLastPathComponent
			while !parent.isEmpty {
				if kind(parent) == .typeSymbolicLink { return true }
				parent = (parent as NSString).deletingLastPathComponent
			}
			guard !change.after, let found = kind(change.path) else { return false }
			guard found == .typeDirectory else { return true }
			return (fm.enumerator(atPath: top + "/" + change.path)?.compactMap { $0 as? String } ?? []).contains { name in
				let path = change.path + "/" + name
				return kind(path) != .typeDirectory && !turned.contains(path)
			}
		}?.path
	}

	static func undo(_ root: String, _ before: String, _ after: String, _ index: String) -> (files: Int, reason: String?) {
		let fm = FileManager.default
		defer { try? fm.removeItem(atPath: index) }
		guard let top = top(root), let changes = changes(top, before, after) else { return (0, "the trees of that turn are gone from the repository") }
		try? fm.removeItem(atPath: index)
		guard git(top, ["read-tree", after], index: index).code == 0, let now = take(root, index), let moved = self.changes(top, after, now) else { return (0, "the project could not be read") }
		if let path = later(top, changes, Set(moved.map(\.path))) { return (0, path + " changed after the turn") }
		for change in changes where !change.before {
			try? fm.removeItem(atPath: top + "/" + change.path)
			var parent = (change.path as NSString).deletingLastPathComponent
			while !parent.isEmpty, rmdir(top + "/" + parent) == 0 {
				parent = (parent as NSString).deletingLastPathComponent
			}
		}
		let restored = changes.filter(\.before).map { $0.path + "\0" }.joined()
		guard git(top, ["read-tree", before], index: index).code == 0, git(top, ["checkout-index", "-f", "-z", "--stdin"], index: index, input: restored).code == 0 else { return (0, "git could not put the files back") }
		return (changes.count, nil)
	}
}
