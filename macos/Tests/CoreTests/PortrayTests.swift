import Foundation
import Store
import Testing
@testable import Core

@Test func aCommentOnAPageKeepsAPictureOfIt() throws {
	let dir = NSTemporaryDirectory() + "slycbar-portray-\(getpid())-\(UInt32.random(in: 0..<1000000))"
	try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
	let browsers = Design.browsers
	defer {
		Design.browsers = browsers
		try? FileManager.default.removeItem(atPath: dir)
	}
	let store = try #require(Store(dir + "/x.db"))
	#expect(store.exec("INSERT INTO projects (id, root, state, at) VALUES (0, '/design', '', '2026-01-01T00:00:00Z')"))
	let stub = dir + "/chrome.sh"
	try "#!/bin/sh\nfor a in \"$@\"; do case \"$a\" in --screenshot=*) out=\"${a#--screenshot=}\";; esac; done\nprintf picture > \"$out\"\n".write(toFile: stub, atomically: true, encoding: .utf8)
	try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub)
	Design.browsers = [stub]
	let image = try #require(Design.page(store, ["https://app.test/a"], "w", "", [:], project: 0).first?.image)
	let n = Design.pinned(store, image, "x", "present", [0, 0, 1, 1])
	Design.portray(store, image, n)
	#expect(store.rows("SELECT picture, CASE WHEN picture IS NULL THEN 0 ELSE 1 END FROM design_pins").map { "\(String(decoding: $0.data(0), as: UTF8.self)) \($0.int(1))" } == ["picture 1"])
}
