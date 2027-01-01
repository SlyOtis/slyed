import CoreGraphics
import Foundation
import ImageIO
import Store
import Testing
import UniformTypeIdentifiers
@testable import Core
@testable import Kit

private func fresh() throws -> (store: Store, dir: String) {
	let dir = NSTemporaryDirectory() + "slycbar-pages-\(getpid())-\(UInt32.random(in: 0..<1000000))"
	try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
	let store = try #require(Store(dir + "/x.db"))
	#expect(store.exec("INSERT INTO projects (id, root, state, at) VALUES (0, '/design', '', '2026-01-01T00:00:00Z')"))
	return (store, dir)
}

private func png() throws -> Data {
	let context = try #require(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
	context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
	context.fill(CGRect(x: 0, y: 0, width: 32, height: 64))
	let out = NSMutableData()
	let target = try #require(CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil))
	CGImageDestinationAddImage(target, try #require(context.makeImage()), nil)
	#expect(CGImageDestinationFinalize(target))
	return out as Data
}

@Test func pagesAreStoredOnceAndLinkedOnOneBoard() throws {
	let (store, dir) = try fresh()
	defer { try? FileManager.default.removeItem(atPath: dir) }
	try "<p>home</p>".write(toFile: dir + "/home.html", atomically: true, encoding: .utf8)
	let home = try #require(Design.page(store, [dir + "/home.html"], Design.flows, "", [:]).first?.image)
	#expect(Design.page(store, [dir + "/home.html"], Design.flows, "", [:]).first?.image == home)
	let web = try #require(Design.page(store, ["https://example.com/settings"], Design.flows, "", ["name": "settings", "height": "1600"]).first?.image)
	#expect(Design.page(store, [dir + "/gone.html"], Design.flows, "", [:]).first?.image == nil)
	#expect(store.rows("SELECT name, width, height, page FROM design_images ORDER BY id").map { "\($0.text(0)) \($0.int(1))x\($0.int(2)) \($0.text(3).hasPrefix("file://"))" } == ["home 1280x800 true", "settings 1280x1600 false"])
	#expect(Design.link(store, home, web, "Settings button", false) == 0)
	#expect(Design.link(store, home, web, "Gear", false) == 0)
	#expect(Design.links(store).map { $0["label"] as? String } == ["Gear"])
	let other = try #require(Design.page(store, ["https://example.com/other"], "elsewhere", "", [:]).first?.image)
	#expect(Design.link(store, home, other, "", false) == 1)
	#expect(Design.link(store, home, home, "", false) == 1)
	#expect(Design.link(store, home, web, "", true) == 0)
	#expect(Design.links(store).isEmpty)
}

@Test func aBoardTravelsThroughExportAndImport() throws {
	let (store, dir) = try fresh()
	let (other, apart) = try fresh()
	defer { [dir, apart].forEach { try? FileManager.default.removeItem(atPath: $0) } }
	try "<p>home</p>".write(toFile: dir + "/home.html", atomically: true, encoding: .utf8)
	let held = Design.board(store, "wire")
	let image = try #require(Design.hold(store, held, (try png(), "logo.png", "logo.png"), "wire", "the mark", [:])?.image)
	let home = try #require(Design.page(store, [dir + "/home.html"], "wire", "", [:]).first?.image)
	let web = try #require(Design.page(store, ["https://example.com/a"], "wire", "", ["name": "a"]).first?.image)
	#expect(Design.link(store, home, web, "Next", false) == 0)
	#expect(Design.link(store, image, home, "", false) == 0)
	#expect(Design.pinned(store, home, "bigger title", "present", [0.1, 0.2, 0.3, 0.4]) == 1)
	#expect(Design.export(store, "wire", dir + "/out") == 0)
	#expect(Design.export(store, "none", dir + "/out") == 1)
	try FileManager.default.removeItem(atPath: dir + "/home.html")

	#expect(Design.load(other, dir + "/out", [:]) == 0)
	#expect(Design.load(other, dir + "/out/board.json", [:]) == 0)
	#expect(other.rows("SELECT count(*) FROM design_images").first?.int(0) == 3)
	#expect(Design.links(other).map { $0["label"] as? String ?? "" }.sorted() == ["", "Next"])
	#expect(other.rows("SELECT text, x, y, w, h, task FROM design_pins").map { "\($0.text(0)) \($0.real(1)) \($0.real(4)) \($0.int(5))" } == ["bigger title 0.1 0.4 0"])
	let page = try #require(other.rows("SELECT page FROM design_images WHERE name = 'home'").first?.text(0))
	#expect(page.hasPrefix(URL(fileURLWithPath: apart).absoluteString) && URL(string: page).flatMap { try? String(contentsOf: $0, encoding: .utf8) } == "<p>home</p>")
}

@Test func aBoardThatNamesWhatItDoesNotHoldIsRefusedWhole() throws {
	let (store, dir) = try fresh()
	defer { try? FileManager.default.removeItem(atPath: dir) }
	try """
	{"board": "wire", "pages": [{"key": "a", "url": "https://example.com/a"}, {"key": "b", "file": "../b.html"}], "links": [{"from": "a", "to": "c"}]}
	""".write(toFile: dir + "/board.json", atomically: true, encoding: .utf8)
	#expect(Design.load(store, dir, [:]) == 1)
	#expect(store.rows("SELECT count(*) FROM design_images").first?.int(0) == 0)
}

@Test func importKeepsTwoScreensWithTheSamePixelsApart() throws {
	let (store, dir) = try fresh()
	defer { try? FileManager.default.removeItem(atPath: dir) }
	try png().write(to: URL(fileURLWithPath: dir + "/list.png"))
	try """
	{"board": "wire", "images": [{"key": "list-default", "file": "list.png", "name": "list-default"}, {"key": "list-scrolled", "file": "list.png", "name": "list-scrolled"}], "links": [{"from": "list-default", "to": "list-scrolled", "label": "scrolled"}]}
	""".write(toFile: dir + "/board.json", atomically: true, encoding: .utf8)
	#expect(Design.load(store, dir, [:]) == 0)
	#expect(Design.load(store, dir, [:]) == 0)
	#expect(store.rows("SELECT name FROM design_images ORDER BY id").map { $0.text(0) } == ["list-default", "list-scrolled"])
	#expect(Design.links(store).map { "\($0["from"] ?? 0) \($0["to"] ?? 0)" } == ["1 2"])
}

@Test func moveStoresAPlaceAndNameRenamesAScreen() throws {
	let pg = clusterHome()
	let x = Served(pg: pg)
	defer {
		clusterDiscard(pg)
		try? FileManager.default.removeItem(atPath: x.root)
	}
	try #require(x.prepare("{}"))
	try #require(x.must(["project", "on"]) != nil)
	try "<p>home</p>".write(toFile: x.root + "/home.html", atomically: true, encoding: .utf8)
	try #require(x.must(["design", "page", x.root + "/home.html"]) != nil)
	func shown() -> [String: Any]? {
		(Base.parse(x.slybar(["design", "--json"]).out)?["images"] as? [[String: Any]])?.first
	}
	let moved = x.slybar(["design", "move", "1", "--x", "-0.5", "--y", "2.25"])
	#expect(moved.code == 0 && moved.out.contains("design: image 1 at -0.5 2.25"), "\(moved)")
	#expect(shown()?["x"] as? Double == -0.5 && shown()?["y"] as? Double == 2.25)
	#expect(x.slybar(["design", "move", "9", "--x", "1", "--y", "1"]).code == 1)
	let named = x.slybar(["design", "name", "1", "Front", "page"])
	#expect(named.code == 0 && named.out.contains("design: image 1 is named Front page"), "\(named)")
	#expect(shown()?["name"] as? String == "Front page")
	#expect(x.slybar(["design", "name", "9", "other"]).code == 1 && x.slybar(["design", "name", "1"]).code == 2)
}

@Test func aCommentBecomesOneTaskWithTheRegionInIt() throws {
	let pg = clusterHome()
	let x = Served(pg: pg)
	defer {
		clusterDiscard(pg)
		try? FileManager.default.removeItem(atPath: x.root)
	}
	try #require(x.prepare("{}"))
	try #require(x.must(["project", "on"]) != nil)
	try "<p>home</p>".write(toFile: x.root + "/home.html", atomically: true, encoding: .utf8)
	let added = x.slybar(["design", "page", x.root + "/home.html"])
	#expect(added.code == 0 && !added.out.contains("did not take"), "\(added)")
	let comment = ["design", "comment", "1", "--x", "0.5", "--y", "0.25", "--w", "0.25", "--h", "0.5", "--tool", "marker", "--text", "the title is too small"]
	let first = x.slybar(comment, from: "slyed")
	#expect(first.code == 0 && first.out.contains("design: finding 1 on image 1 is task 1"), "\(first)")
	let again = x.slybar(comment, from: "slyed")
	#expect(again.code == 0 && again.out.contains("is task 1 already"), "\(again)")

	let store = try #require(Store(x.root + "/store/slycbar.db"))
	#expect(store.rows("SELECT type, domain, title FROM tasks").map { "\($0.text(0)) \($0.text(1)) \($0.text(2))" } == ["feature frontend the title is too small"])
	#expect(store.rows("SELECT task, tool FROM design_pins").map { "\($0.int(0)) \($0.text(1))" } == ["1 marker"])
	let body = try #require(store.rows("SELECT body FROM task_sections WHERE heading = 'Design comment'").first?.text(0))
	#expect(body.contains("Comment: the title is too small") && body.contains("Page: home (image 1, board wireframes)") && body.contains("Region (marker): x 0.5 y 0.25 w 0.25 h 0.5 of 1280x800, in pixels 640 200 320 400") && body.contains("Screen: none"), "\(body)")
	let shown = x.slybar(["design", "--json"])
	#expect(shown.out.contains("\"task\":1") && shown.out.contains("\"links\":[]"), "\(shown)")
}

@Test func aFrameworkRuleFindsWhatDrawsAScreenAndWhatItIsBuiltFrom() throws {
	let root = NSTemporaryDirectory() + "slyed-frameworks-\(getpid())-\(UInt32.random(in: 0..<100000))"
	defer { try? FileManager.default.removeItem(atPath: root) }
	try FileManager.default.createDirectory(atPath: root + "/ui", withIntermediateDirectories: true)
	try "package ui\n\n@Composable\nfun AbsenceScreen(model: Model) {\n\tAbsenceRow(model.first)\n}\n\n@Composable\nprivate fun AbsenceRow(item: Item) {\n\tText(item.name)\n}\n\n@Preview\n@Composable\nfun AbsencePreview() {\n\tAbsenceScreen(Model())\n}\n".write(toFile: root + "/ui/AbsenceScreen.kt", atomically: true, encoding: .utf8)
	_ = Base.run("/usr/bin/git", ["init", "-q"], dir: root)
	_ = Base.run("/usr/bin/git", ["add", "."], dir: root)
	let found = Design.framed(root, Design.frameworks(Design.frameworksBuiltin, #"[{"name": "own", "files": ["kt"], "draws": "fun (Nothing)\\("}]"#))
	#expect(found.parts.map(\.id) == ["ui/AbsenceScreen.kt#AbsenceScreen", "ui/AbsenceScreen.kt#AbsenceRow"])
	#expect(found.parts.first?.line == 4)
	#expect(found.ties.map { $0.from + ">" + $0.to } == ["r:ui/AbsenceScreen.kt#AbsenceScreen>r:ui/AbsenceScreen.kt#AbsenceRow"])
	#expect(Design.match(found.parts, "absence-dark", "")?.name == "AbsenceScreen")
	let short = [Design.Part(key: "a", name: "CvScreen", path: "Cv.kt", line: 1, symbol: false), Design.Part(key: "b", name: "MoreScreen", path: "More.kt", line: 1, symbol: false)]
	#expect(Design.match(short, "cv-default", "")?.name == "CvScreen")
	#expect(Design.match(short, "hours-week", "") == nil)
}

@Test func aSealedScreenTypeWiresTheScreensThatOpenEachOther() throws {
	let root = NSTemporaryDirectory() + "slyed-destinations-\(getpid())-\(UInt32.random(in: 0..<100000))"
	defer { try? FileManager.default.removeItem(atPath: root) }
	try FileManager.default.createDirectory(atPath: root + "/ui", withIntermediateDirectories: true)
	let kept = """
	package ui

	sealed interface OverlayScreen {
		data object Team : OverlayScreen
		data class Web(val path: String) : OverlayScreen
	}

	fun restore(word: String): OverlayScreen? = when (word) {
		"team" -> OverlayScreen.Team
		else -> null
	}

	@Composable
	fun Root(open: OverlayScreen?) {
		var overlay by remember { mutableStateOf(open) }
		when (val o = overlay) {
			OverlayScreen.Team -> TeamScreen(onOpenWeb = { p -> overlay = OverlayScreen.Web(p) })
			is OverlayScreen.Web -> WebScreen(o.path)
			null -> Home(onTeam = { overlay = OverlayScreen.Team })
		}
	}

	@Composable
	fun Home(onTeam: () -> Unit) {
		Button(onClick = onTeam) { Text("Team") }
	}

	@Composable
	fun TeamScreen(onOpenWeb: (String) -> Unit) {
		Text("team")
	}

	@Composable
	fun WebScreen(path: String) {
		Text(path)
	}
	"""
	try kept.write(toFile: root + "/ui/Root.kt", atomically: true, encoding: .utf8)
	_ = Base.run("/usr/bin/git", ["init", "-q"], dir: root)
	_ = Base.run("/usr/bin/git", ["add", "."], dir: root)
	let found = Design.framed(root, Design.known)
	let names = Dictionary(uniqueKeysWithValues: found.parts.map { ($0.key, $0.name) })
	#expect(Set(found.links.map { "\(names[$0.from] ?? $0.from) \($0.label) \(names[$0.to] ?? $0.to)" }) == ["TeamScreen Web WebScreen", "Root Team TeamScreen"])
}

@Test func aWebRouterWiresTheLinksThatLeadToItsPages() throws {
	let root = NSTemporaryDirectory() + "slyed-routes-\(getpid())-\(UInt32.random(in: 0..<100000))"
	defer { try? FileManager.default.removeItem(atPath: root) }
	try FileManager.default.createDirectory(atPath: root + "/web/src/pages", withIntermediateDirectories: true)
	try FileManager.default.createDirectory(atPath: root + "/web/src/comp", withIntermediateDirectories: true)
	let files = [
		"web/src/App.svelte": "<script>\n  const routes = {\n    \"/\": {\n      component: () => import(\"@pages/HomePage.svelte\")\n    },\n    \"/news/:slug\": {\n      component: () => import(\"@pages/ArticlePage.svelte\"),\n    },\n    \"/about\": {\n      component: () => import(\"@pages/AboutPage.svelte\"),\n    }\n  }\n</script>\n",
		"web/src/pages/HomePage.svelte": "<script>import Card from \"@comp/Card.svelte\"</script>\n<Card/>\n<a href=\"/about\">About</a>\n",
		"web/src/pages/ArticlePage.svelte": "<h1>Article</h1>\n",
		"web/src/pages/AboutPage.svelte": "<a href=\"/\">Home</a>\n",
		"web/src/comp/Card.svelte": "<a href=\"/news/{article.slug}\">Read</a>\n<a href=\"https://example.com/about\">out</a>\n",
	]
	for (path, text) in files { try text.write(toFile: root + "/" + path, atomically: true, encoding: .utf8) }
	_ = Base.run("/usr/bin/git", ["init", "-q"], dir: root)
	_ = Base.run("/usr/bin/git", ["add", "."], dir: root)
	let parts = ["HomePage": "web/src/pages/HomePage.svelte", "ArticlePage": "web/src/pages/ArticlePage.svelte", "AboutPage": "web/src/pages/AboutPage.svelte", "Card": "web/src/comp/Card.svelte"].map { Design.Part(key: "f:" + $0.key, name: $0.key, path: $0.value, line: 1, symbol: false) }
	let sources = Dictionary(uniqueKeysWithValues: parts.map { ($0.key, files[$0.path] ?? "") })
	#expect(Set(Design.routed(root, parts, sources).map { "\($0.from) \($0.label) \($0.to)" }) == ["f:HomePage /about f:AboutPage", "f:AboutPage / f:HomePage", "f:Card /news/:slug f:ArticlePage"])
}

@Test func aComponentIsUsedWhereItsTagOpensUnderItsNameOrItsImportedName() {
	let hero = "<script>\n  import Canvas from \"@comp/canvas/Constellation.svelte\";\n  const {theme} = getContext<AppThemeContext>('app-theme')\n</script>\n<Canvas/>\n<Footer>\n"
	#expect(Design.opens(hero, ["Constellation"]))
	#expect(Design.opens(hero, ["Footer"]))
	#expect(!Design.opens(hero, ["App"]))
}

@Test func anEnumOfTabsWiresTheTabsAndTheStepsTakenInsideThem() throws {
	let root = NSTemporaryDirectory() + "slyed-tabs-\(getpid())-\(UInt32.random(in: 0..<100000))"
	defer { try? FileManager.default.removeItem(atPath: root) }
	try FileManager.default.createDirectory(atPath: root + "/ui", withIntermediateDirectories: true)
	let kept = """
	package ui

	enum class PrimaryTab { HOME, OFFICE }
	enum class OfficeSub { ORDERS, EXPENSES, PARKING }

	@Composable
	fun Root() {
		var tab by remember { mutableStateOf(PrimaryTab.HOME) }
		var sub by remember { mutableStateOf(OfficeSub.ORDERS) }
		when (tab) {
			PrimaryTab.HOME -> HomeScreen(onParking = { tab = PrimaryTab.OFFICE; sub = OfficeSub.PARKING })
			PrimaryTab.OFFICE -> when (sub) {
				OfficeSub.ORDERS, OfficeSub.EXPENSES -> ui.office.ExpensesScreen(
					onBack = { tab = PrimaryTab.HOME },
				)
				OfficeSub.PARKING -> ParkingScreen()
			}
		}
	}

	@Composable
	fun HomeScreen(onParking: () -> Unit) {
		Text("home")
	}

	@Composable
	fun ExpensesScreen(onBack: () -> Unit) {
		Text("expenses")
	}

	@Composable
	fun ParkingScreen() {
		Text("parking")
	}
	"""
	try kept.write(toFile: root + "/ui/Root.kt", atomically: true, encoding: .utf8)
	_ = Base.run("/usr/bin/git", ["init", "-q"], dir: root)
	_ = Base.run("/usr/bin/git", ["add", "."], dir: root)
	let found = Design.framed(root, Design.known)
	let names = Dictionary(uniqueKeysWithValues: found.parts.map { ($0.key, $0.name) })
	#expect(Set(found.links.map { "\(names[$0.from] ?? $0.from) \($0.label) \(names[$0.to] ?? $0.to)" }) == ["HomeScreen PARKING ParkingScreen", "ExpensesScreen HOME HomeScreen", "Root HOME HomeScreen", "Root ORDERS ExpensesScreen"])
}
