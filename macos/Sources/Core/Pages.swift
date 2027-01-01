import CoreGraphics
import CryptoKit
import Foundation
import Kit
import Store

extension Design {
	static let flows = "wireframes"
	static let tools = ["box", "marker"]

	static func stem(_ link: String) -> String {
		let url = URL(string: link)
		return url?.isFileURL == true ? url?.deletingPathExtension().lastPathComponent ?? "" : ((url?.host ?? "") + (url?.path ?? "")).replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: CharacterSet(charactersIn: "-"))
	}

	static func page(_ store: Store, _ targets: [String], _ name: String, _ note: String, _ named: [String: String], project: Int = Tasks.project, numbered: Bool = true) -> [(said: String, image: Int?)] {
		let held = board(store, name, project: project)
		defer { if numbered { numbers(store, held.id) } }
		return targets.map { target in
			guard let link = address(target) else { return ("design: could not read \(target)", nil) }
			let size = (Int(named["width"] ?? "") ?? 1280, Int(named["height"] ?? "") ?? 800)
			let title = named["name"].flatMap { $0.isEmpty ? nil : $0 } ?? stem(link)
			let hash = Insecure.SHA1.hash(data: Data(link.utf8)).map { String(format: "%02x", $0) }.joined()
			store.exec("INSERT INTO design_images (board_id, name, source, hash, width, height, image, thumb, tab, small, palette, note, round, at, page) VALUES (?, ?, ?, ?, ?, ?, '', '', '', '', '', ?, ?, ?, ?) ON CONFLICT (board_id, hash) DO UPDATE SET name = excluded.name, width = excluded.width, height = excluded.height",
				[held.id, title, link, hash, size.0, size.1, note, held.round, Tasks.stamp(), link])
			guard let id = store.rows("SELECT id FROM design_images WHERE board_id = ? AND hash = ?", [held.id, hash]).first?.int(0) else { return ("design: \(target) could not be stored", nil) }
			record(store, "image", String(id), id, link, named.filter { ["source", "licence", "author"].contains($0.key) }, project: project)
			return ("design: page \(id) \(title) on \(name), \(size.0)x\(size.1), \(link)", id)
		}
	}

	static func link(_ store: Store, _ from: Int, _ to: Int, _ label: String, _ drop: Bool) -> Int32 {
		let boards = [from, to].compactMap { store.rows("SELECT i.board_id FROM design_images i JOIN design_boards b ON b.id = i.board_id WHERE i.id = ? AND b.project_id = ?", [$0, Tasks.project]).first?.int(0) }
		guard boards.count == 2, boards[0] == boards[1], from != to else { return Base.fail("design: a link joins two different pages or images of one board") }
		if drop {
			store.exec("DELETE FROM design_links WHERE from_id = ? AND to_id = ?", [from, to])
		} else {
			store.exec("INSERT INTO design_links (from_id, to_id, label, at) VALUES (?, ?, ?, ?) ON CONFLICT (from_id, to_id) DO UPDATE SET label = excluded.label", [from, to, label, Tasks.stamp()])
		}
		Base.say("design: link \(from) to \(to)" + (drop ? " dropped" : label.isEmpty ? "" : ", " + label))
		return 0
	}

	static func links(_ store: Store, _ project: Int = Tasks.project) -> [Json] {
		store.rows("SELECT l.from_id, l.to_id, l.label FROM design_links l JOIN design_images i ON i.id = l.from_id JOIN design_boards b ON b.id = i.board_id WHERE b.project_id = ? ORDER BY l.id", [project]).map { ["from": $0.int(0), "to": $0.int(1), "label": $0.text(2)] as Json }
	}

	static func export(_ store: Store, _ name: String, _ folder: String) -> Int32 {
		guard let held = store.rows("SELECT id FROM design_boards WHERE project_id = ? AND name = ?", [Tasks.project, name]).first?.int(0) else { return Base.fail("design: no board \(name)") }
		let root = Base.absolute(folder)
		var images: [Json] = []
		var pages: [Json] = []
		var headed: [Json] = []
		var keys: Set<Int> = []
		func put(_ path: String, _ data: Data) -> Bool {
			let file = root + "/" + path
			try? FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
			return FileManager.default.createFile(atPath: file, contents: data)
		}
		for row in store.rows("SELECT id, name, note, width, height, page, tags, heading, heading_tags FROM design_images WHERE board_id = ? ORDER BY id", [held]) {
			keys.insert(row.int(0))
			if !row.text(7).isEmpty || !row.text(8).isEmpty { headed.append(["on": String(row.int(0)), "name": row.text(7), "tags": listed(row.text(8))]) }
			var one: Json = ["key": String(row.int(0)), "name": row.text(1), "note": row.text(2)]
			if !row.text(6).isEmpty { one["tags"] = listed(row.text(6)) }
			let link = row.text(5)
			if link.isEmpty {
				let path = "images/\(row.int(0))-" + row.text(1).replacingOccurrences(of: "/", with: "-")
				guard put(path, store.rows("SELECT image FROM design_images WHERE id = ?", [row.int(0)]).first?.data(0) ?? Data()) else { return Base.fail("design: could not write \(root)/\(path)") }
				one["file"] = path
				images.append(one)
				continue
			}
			one["width"] = row.int(3)
			one["height"] = row.int(4)
			if let url = URL(string: link), url.isFileURL {
				let path = "pages/\(row.int(0))/" + url.lastPathComponent
				guard let data = FileManager.default.contents(atPath: url.path), put(path, data) else { return Base.fail("design: page \(row.int(0)) could not be copied from \(url.path)") }
				one["file"] = path
			} else {
				one["url"] = link
			}
			pages.append(one)
		}
		let joined = links(store).compactMap { link -> Json? in
			guard let from = link["from"] as? Int, let to = link["to"] as? Int, !store.rows("SELECT 1 FROM design_images WHERE id = ? AND board_id = ?", [from, held]).isEmpty else { return nil }
			return ["from": String(from), "to": String(to), "label": link["label"] ?? ""]
		}
		let pins = store.rows("SELECT p.image_id, p.n, p.x, p.y, p.w, p.h, p.text, p.status, p.tool, p.task FROM design_pins p JOIN design_images i ON i.id = p.image_id WHERE i.board_id = ? ORDER BY p.n", [held]).map {
			["on": String($0.int(0)), "n": $0.int(1), "x": $0.real(2), "y": $0.real(3), "w": $0.real(4), "h": $0.real(5), "text": $0.text(6), "status": $0.text(7), "tool": $0.text(8), "task": $0.int(9)] as Json
		}
		let routes = store.rows("SELECT name, screens, tags FROM design_flows WHERE board_id = ? ORDER BY id", [held]).map {
			["name": $0.text(0), "steps": ids($0.text(1)).filter(keys.contains).map(String.init), "tags": listed($0.text(2))] as Json
		}
		let made: Json = ["board": name, "images": images, "pages": pages, "links": joined, "pins": pins, "groups": headed, "flows": routes]
		guard put("board.json", Data(Base.text(made, pretty: true).utf8)) else { return Base.fail("design: could not write \(root)/board.json") }
		Base.say("design: board \(name) exported to \(root), \(images.count) images, \(pages.count) pages, \(joined.count) links, \(pins.count) pins")
		return 0
	}

	static func load(_ store: Store, _ given: String, _ named: [String: String]) -> Int32 {
		var isFolder: ObjCBool = false
		let path = Base.absolute(given)
		let manifest = FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue ? path + "/board.json" : path
		let folder = (manifest as NSString).deletingLastPathComponent
		guard let made = Base.parse(Base.read(manifest)) else { return Base.fail("design: \(manifest) is not a board as one JSON object") }
		let name = named["board"].flatMap { $0.isEmpty ? nil : $0 } ?? (made["board"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? flows
		let images = made["images"] as? [Json] ?? []
		let pages = made["pages"] as? [Json] ?? []
		let joined = made["links"] as? [Json] ?? []
		let pins = made["pins"] as? [Json] ?? []
		let headed = made["groups"] as? [Json] ?? []
		let routes = made["flows"] as? [Json] ?? []
		func key(_ one: Json) -> String { one["key"] as? String ?? one["name"] as? String ?? "" }
		let keys = (images + pages).map(key)
		var refused: [String] = []
		if keys.isEmpty { refused.append("it holds no images and no pages") }
		if keys.contains("") || Set(keys).count != keys.count { refused.append("each image and page takes a key or name of its own") }
		var held: [(data: Data, name: String, source: String)] = []
		for one in images {
			let file = folder + "/" + (one["file"] as? String ?? "")
			guard let data = FileManager.default.contents(atPath: file), picture(data) != nil else {
				refused.append("image \(key(one)) names no image file")
				continue
			}
			held.append((data, one["name"] as? String ?? (file as NSString).lastPathComponent, file))
		}
		for one in pages {
			if let file = one["file"] as? String {
				if !file.hasPrefix("pages/") || file.contains("..") || !FileManager.default.fileExists(atPath: folder + "/" + file) { refused.append("page \(key(one)) names no file under pages/") }
			} else if !["http://", "https://"].contains(where: (one["url"] as? String ?? "").hasPrefix) {
				refused.append("page \(key(one)) takes a url or a file")
			}
		}
		for one in joined where !keys.contains(one["from"] as? String ?? "") || !keys.contains(one["to"] as? String ?? "") {
			refused.append("a link from \(one["from"] ?? "") to \(one["to"] ?? "") names no key")
		}
		for one in pins where !keys.contains(one["on"] as? String ?? "") || (one["text"] as? String ?? "").isEmpty {
			refused.append("a pin takes text and a key in on")
		}
		for one in headed where !keys.contains(one["on"] as? String ?? "") {
			refused.append("a group takes a key in on")
		}
		for one in routes where (one["name"] as? String ?? "").isEmpty || !(one["steps"] as? [String] ?? [""]).allSatisfy(keys.contains) {
			refused.append("a flow takes a name and keys in steps")
		}
		guard refused.isEmpty else { return Base.fail("design: \(manifest) refused, " + refused.joined(separator: "; ")) }
		let home = (store.path as NSString).deletingLastPathComponent + "/design/" + Memory.sha(folder + "#" + name, 16)
		for file in FileManager.default.enumerator(atPath: folder + "/pages")?.compactMap({ $0 as? String }) ?? [] {
			guard let data = FileManager.default.contents(atPath: folder + "/pages/" + file) else { continue }
			let target = home + "/pages/" + file
			try? FileManager.default.createDirectory(atPath: (target as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
			guard FileManager.default.createFile(atPath: target, contents: data) else { return Base.fail("design: could not write \(target)") }
		}
		let fresh = store.rows("SELECT 1 FROM design_boards WHERE project_id = ? AND name = ?", [Tasks.project, name]).isEmpty
		let onto = board(store, name)
		if fresh, !joined.isEmpty || !pages.isEmpty || !headed.isEmpty || !routes.isEmpty { store.exec("UPDATE design_boards SET kind = ? WHERE id = ?", [screens, onto.id]) }
		let before = fresh || routes.isEmpty ? nil : chart(store, onto.id)
		var ids: [String: Int] = [:]
		var seen: Set<Data> = []
		for (one, found) in zip(images, held) {
			let twin = !seen.insert(found.data).inserted
			guard let kept = hold(store, onto, found, name, one["note"] as? String ?? "", [:], apart: twin ? ":" + Memory.sha(key(one), 8) : "") else { return Base.fail("design: image \(key(one)) could not be stored") }
			ids[key(one)] = kept.image
		}
		for one in pages {
			let size = ["width", "height"].reduce(into: [String: String]()) { out, side in out[side] = (one[side] as? Int).map(String.init) }
			let target = (one["file"] as? String).map { home + "/" + $0 } ?? one["url"] as? String ?? ""
			let kept = page(store, [target], name, one["note"] as? String ?? "", size.merging(["name": one["name"] as? String ?? ""]) { $1 }, numbered: false)
			guard let image = kept.first?.image else { return Base.fail(kept.first?.said ?? "design: page \(key(one)) could not be stored") }
			ids[key(one)] = image
		}
		for one in images + pages {
			guard let image = ids[key(one)], let tags = one["tags"] as? [String], !tags.isEmpty else { continue }
			store.exec("UPDATE design_images SET tags = ? WHERE id = ?", [tags.joined(separator: ","), image])
		}
		for one in joined {
			guard let from = ids[one["from"] as? String ?? ""], let to = ids[one["to"] as? String ?? ""], link(store, from, to, one["label"] as? String ?? "", false) == 0 else { return 1 }
		}
		for one in headed {
			guard let image = ids[one["on"] as? String ?? ""] else { continue }
			store.exec("UPDATE design_images SET heading = ?, heading_tags = ? WHERE id = ?", [one["name"] as? String ?? "", (one["tags"] as? [String] ?? []).joined(separator: ","), image])
		}
		if !routes.isEmpty {
			store.transaction {
				if let before { settle(store, onto.id, before) }
				let had = Set(store.rows("SELECT name, screens FROM design_flows WHERE board_id = ?", [onto.id]).map { $0.text(0) + "\t" + $0.text(1) })
				for one in routes {
					let title = one["name"] as? String ?? ""
					let steps = (one["steps"] as? [String] ?? []).compactMap { ids[$0] }
					let screens = steps.map(String.init).joined(separator: ",")
					if !had.contains(title + "\t" + screens) { put(store, onto.id, title, steps) }
					store.exec("UPDATE design_flows SET tags = ? WHERE board_id = ? AND name = ? AND screens = ?", [(one["tags"] as? [String] ?? []).joined(separator: ","), onto.id, title, screens])
				}
			}
		}
		for one in pins {
			guard let image = ids[one["on"] as? String ?? ""] else { continue }
			let text = one["text"] as? String ?? ""
			let box = ["x", "y", "w", "h"].map { min(1, max(0, one[$0] as? Double ?? 0)) }
			guard store.rows("SELECT 1 FROM design_pins WHERE image_id = ? AND text = ? AND x = ? AND y = ? AND w = ? AND h = ?", [image, text] + box.map { $0 as Any? }).isEmpty else { continue }
			let n = pinned(store, image, text, (one["status"] as? String).flatMap { statuses.contains($0) ? $0 : nil } ?? "present", box)
			store.exec("UPDATE design_pins SET tool = ? WHERE image_id = ? AND n = ?", [(one["tool"] as? String).flatMap { tools.contains($0) ? $0 : nil } ?? "box", image, n])
		}
		numbers(store, onto.id)
		Base.say("design: board \(name) imported, \(images.count) images, \(pages.count) pages, \(joined.count) links, \(pins.count) pins")
		return 0
	}

	static func comment(_ store: Store, _ graph: GraphStore?, _ image: Int, _ text: String, _ tool: String, _ box: [Double], who: String) -> Int32 {
		guard let shot = store.rows("SELECT i.name, i.source, i.page, b.name, i.width, i.height FROM design_images i JOIN design_boards b ON b.id = i.board_id WHERE i.id = ? AND b.project_id = ?", [image, Tasks.project]).first else { return Base.fail("design: no image \(image) in this project") }
		let same = { store.rows("SELECT id, n, task FROM design_pins WHERE image_id = ? AND text = ? AND x = ? AND y = ? AND w = ? AND h = ?", [image, text] + box.map { $0 as Any? }).first }
		if same() == nil {
			let n = pinned(store, image, text, "present", box)
			store.exec("UPDATE design_pins SET tool = ? WHERE image_id = ? AND n = ?", [tool, image, n])
		}
		guard let pin = same() else { return Base.fail("design: the comment could not be stored") }
		if pin.int(2) > 0 {
			Base.say("design: finding \(pin.int(1)) on image \(image) is task \(pin.int(2)) already")
			return 0
		}
		portray(store, image, pin.int(1))
		let page = shot.text(2)
		let screen = graph.flatMap { shows($0, Tasks.project).last { $0.image == image }?.screen }
		let pixels = [box[0] * Double(shot.int(4)), box[1] * Double(shot.int(5)), box[2] * Double(shot.int(4)), box[3] * Double(shot.int(5))].map { String(Int($0.rounded())) }
		let body = [
			"Comment: " + text,
			(page.isEmpty ? "Image" : "Page") + ": \(shot.text(0)) (image \(image), board \(shot.text(3))), " + (page.isEmpty ? shot.text(1) : page),
			"Region (\(tool)): x \(number(box[0])) y \(number(box[1])) w \(number(box[2])) h \(number(box[3])) of \(shot.int(4))x\(shot.int(5)), in pixels " + pixels.joined(separator: " "),
			"Screen: " + (screen ?? "none"),
			"Finding: \(pin.int(1)) on \(shot.text(3)), slyed design export \(shot.text(3)) <folder> writes the board with it"
		].joined(separator: "\n")
		let title = String(text.split(separator: "\n").first?.prefix(80) ?? "")
		guard let made = Tasks.create(store, title, "design-pin-\(pin.int(0))-" + Memory.sha(body + Tasks.stamp(), 6), "feature", "frontend", "", text, anyway: true) else { return 1 }
		Tasks.sectioned(made.id, "Design comment", body, by: who)
		store.exec("UPDATE design_pins SET task = ? WHERE id = ?", [made.id, pin.int(0)])
		Base.say("design: finding \(pin.int(1)) on image \(image) is task \(made.id)")
		return 0
	}
}
