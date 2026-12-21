import Foundation
import Kit
import Store

enum Install {
	static let products = ["slyed", "slyedapp"]

	static func build() -> Bool {
		products.allSatisfy { Base.run("/usr/bin/swift", ["build", "-c", "release", "--product", $0], dir: Base.here, quiet: false).code == 0 }
	}

	static func packages() -> String? {
		let build = Base.cache + "/editor/build"
		try? FileManager.default.createDirectory(atPath: build, withIntermediateDirectories: true)
		for name in ["package.json", "pnpm-lock.yaml", "pnpm-workspace.yaml", "marblocks.js", "marblocks.css", "slides.js", "slides.css", "node.js", "art.js"] {
			Base.write(build + "/" + name, Base.read(Base.here + "/editor/" + name))
		}
		return Base.run("pnpm", ["install", "--frozen-lockfile"], dir: build).code == 0 ? build : nil
	}

	/// The version this checkout releases, the one `just deploy` bumps in editor/package.json.
	static var version: String {
		Base.json(Base.here + "/editor/package.json")["version"] as? String ?? "0.0.0"
	}

	/// Writes Slyed.app at `app` from the products under .build/release and the editor bundled from node_modules by pnpm. `cli` is the path the app runs the cli at; nil puts the cli in Contents/Helpers with the skills and version.json in Contents/Resources. Returns what failed, or nil.
	static func assemble(_ app: String, cli: String?, given: String, sign: String) -> String? {
		let fm = FileManager.default
		guard Base.run("pnpm", ["--version"]).code == 0 else { return "pnpm is missing, the editor and warp are built from it" }
		let schemes = { (names: [String]) in "<array>" + names.map { "<dict><key>CFBundleURLName</key><string>\($0)</string><key>CFBundleURLSchemes</key><array><string>\($0)</string></array></dict>" }.joined() + "</array>" }
		try? fm.removeItem(atPath: app)
		guard Bundler.place("slyedapp", app + "/Contents/MacOS/slyed") else { return "a built product is missing under .build/release" }
		let types = "<array>\n    <dict><key>CFBundleTypeName</key><string>Text</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Default</string>\n      <key>LSItemContentTypes</key><array><string>public.text</string><string>public.source-code</string><string>public.script</string><string>public.json</string><string>public.xml</string><string>public.yaml</string></array></dict>\n    <dict><key>CFBundleTypeName</key><string>File</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Alternate</string>\n      <key>LSItemContentTypes</key><array><string>public.data</string><string>public.folder</string></array></dict>\n  </array>"
		Base.write(app + "/Contents/Info.plist", Bundler.info(Bundler.common("slycbar.slyed", "Slyed", "slyed", "APPL") + (cli.map { [("SlyedCli", $0)] } ?? []) + [("LSUIElement", "<true/>"), ("LSEnvironment", "<dict>" + given + "</dict>"), ("CFBundleURLTypes", schemes(["slyed"])),
			("NSHighResolutionCapable", "<true/>"), ("CFBundleIconFile", "icon"), ("CFBundleDocumentTypes", types),
			("NSMicrophoneUsageDescription", "<string>Slyed records your voice for the desktop inspector, and the note is written out as text on this machine.</string>")]))

		let resources = app + "/Contents/Resources"
		try? fm.createDirectory(atPath: resources, withIntermediateDirectories: true)
		for name in ["warp.html", "editor/icon.png", "editor/tray.svg"] {
			try? fm.copyItem(atPath: Base.here + "/" + name, toPath: resources + "/" + (name as NSString).lastPathComponent)
		}

		guard let build = packages() else { return "the editor packages did not install" }
		try? fm.createDirectory(atPath: resources + "/editor", withIntermediateDirectories: true)
		guard Base.run(build + "/node_modules/.bin/esbuild", ["marblocks.js", "--bundle", "--minify", "--format=iife", "--define:process.env.NODE_ENV=\"production\"", "--define:__VUE_OPTIONS_API__=true", "--define:__VUE_PROD_DEVTOOLS__=false",
			"--define:__VUE_PROD_HYDRATION_MISMATCH_DETAILS__=false", "--outfile=" + resources + "/editor/marblocks.js"], dir: build).code == 0 else { return "the marblocks reader did not bundle" }
		guard Base.run(build + "/node_modules/.bin/esbuild", ["slides.js", "--bundle", "--minify", "--format=esm", "--alias:node:path=./node.js", "--alias:node:process=./node.js", "--alias:node:url=./node.js", "--external:node:*", "--external:module", "--define:process.env.NODE_ENV=\"production\"", "--define:__VUE_OPTIONS_API__=true", "--define:__VUE_PROD_DEVTOOLS__=false",
			"--define:__VUE_PROD_HYDRATION_MISMATCH_DETAILS__=false", "--outfile=" + resources + "/editor/slides.js"], dir: build).code == 0 else { return "the slides editor did not bundle" }
		try? fm.copyItem(atPath: Base.here + "/editor/fonts", toPath: resources + "/editor/fonts")
		try? fm.createDirectory(atPath: resources + "/editor/queries", withIntermediateDirectories: true)
		for name in ["bash", "css", "go", "html", "javascript", "json", "python", "rust", "svelte", "swift", "typescript"] {
			try? fm.copyItem(atPath: Base.here + "/.build/checkouts/tree-sitter-" + name + "/queries/highlights.scm", toPath: resources + "/editor/queries/" + name + ".scm")
			try? fm.copyItem(atPath: Base.here + "/.build/checkouts/tree-sitter-" + name + "/queries/injections.scm", toPath: resources + "/editor/queries/" + name + ".injections.scm")
		}
		try? fm.copyItem(atPath: build + "/node_modules/three/build/three.min.js", toPath: resources + "/three.min.js")
		try? fm.copyItem(atPath: build + "/node_modules/@open-pencil/canvaskit/dist/canvaskit.wasm", toPath: resources + "/editor/canvaskit.wasm")
		try? fm.copyItem(atPath: Base.here + "/editor/servers.json", toPath: resources + "/editor/servers.json")
		Bundler.icon(Base.here + "/editor/icon.png", resources + "/icon.icns")

		if cli == nil {
			guard Bundler.place("slyed", app + "/Contents/Helpers/slyed") else { return "a built product is missing under .build/release" }
			try? fm.copyItem(atPath: Base.here + "/skills", toPath: resources + "/skills")
			Base.write(resources + "/version.json", Base.text(["version": version] as Json, pretty: true) + "\n")
			Base.run("/usr/bin/codesign", ["-f", "-s", sign, app + "/Contents/Helpers/slyed"])
		}
		return Base.run("/usr/bin/codesign", ["-f", "-s", sign, app]).code == 0 ? nil : "codesign did not sign \(app)"
	}

	/// `slyed pack <dir>`: builds Slyed.app into <dir> with the cli, the skills, the version and the built editor inside, signed ad hoc, for a release.
	static func pack(_ dir: String) -> Int32 {
		guard build() else { return Base.fail("the build failed") }
		try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
		let app = (Base.absolute(dir) as NSString).standardizingPath + "/Slyed.app"
		if let failed = assemble(app, cli: nil, given: "", sign: "-") { return Base.fail(failed) }
		Base.say("packed \(app) \(version)")
		return 0
	}

	/// The plugin for Claude Code, installed by the cli that is installed now; what failed, or nil.
	static func plugin() -> String? {
		let ran = Base.run("/bin/sh", ["-c", "\"$0\" plugin install --claude 2>&1", Base.bin])
		guard ran.code == 0 else { return ran.out.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").last.map(String.init) ?? "slyed plugin install --claude exited \(ran.code)" }
		for line in ran.out.split(separator: "\n") { Base.say(String(line)) }
		return nil
	}

	/// `slyed install`: from a packed Slyed.app it links ~/.local/bin/slyed to the helper inside and sets up the launch agent, the plugin and the one-time move; from a checkout it builds and writes ~/Applications/Slyed.app and the cli first.
	static func install() -> Int32 {
		let fm = FileManager.default
		if let refused = Bundler.refused() { return refused }
		let app = Base.editApp
		try? fm.createDirectory(atPath: (Base.bin as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
		if Base.packed {
			try? fm.removeItem(atPath: Base.bin)
			guard (try? fm.createSymbolicLink(atPath: Base.bin, withDestinationPath: app + "/Contents/Helpers/slyed")) != nil else { return Base.fail("install: \(Base.bin) could not be linked to \(app)/Contents/Helpers/slyed") }
		} else {
			guard Base.run("/usr/bin/security", ["find-identity", "-p", "codesigning"]).out.contains("\"" + Bundler.sign + "\"") else { return Base.fail("no code signing identity named " + Bundler.sign + " in the keychain") }
			guard build() else { return Base.fail("the build failed") }
			if let failed = assemble(app, cli: Base.bin, given: Bundler.given(), sign: Bundler.sign) { return Base.fail(failed) }
			try? fm.removeItem(atPath: Base.bin)
			try? fm.copyItem(atPath: Base.here + "/.build/release/slyed", toPath: Base.bin)
			try? fm.createDirectory(atPath: Base.data, withIntermediateDirectories: true)
			Base.write(Base.data + "/home", Base.here + "\n")
		}
		Base.run(Bundler.register, ["-f", app])
		Base.run(app + "/Contents/MacOS/slyed", ["default"], quiet: false)

		try? fm.createDirectory(atPath: (Base.edPlist as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
		try? fm.createDirectory(atPath: Base.tray, withIntermediateDirectories: true)
		Base.write(Base.edPlist, Bundler.info([("Label", Base.edAgent),
			("ProgramArguments", "<array><string>\(app)/Contents/MacOS/slyed</string><string>background</string></array>"),
			("EnvironmentVariables", "<dict><key>PATH</key><string>\(Base.tools()["PATH"] ?? "")</string>" + (Base.packed ? "" : Bundler.given()) + "</dict>"), ("RunAtLoad", "<true/>"),
			("KeepAlive", "<dict><key>SuccessfulExit</key><false/></dict>"), ("LimitLoadToSessionType", "Aqua"), ("ProcessType", "Interactive"),
			("StandardOutPath", Base.tray + "/tray.log"), ("StandardErrorPath", Base.tray + "/tray.log")]))
		let domain = "gui/\(getuid())"
		Base.run("/bin/launchctl", ["bootout", domain + "/" + Base.edAgent])
		Base.run("/usr/bin/pkill", ["-f", app + "/Contents/MacOS/slyed"])
		for _ in 0..<50 where Base.run("/bin/launchctl", ["print", domain + "/" + Base.edAgent]).code == 0 {
			Thread.sleep(forTimeInterval: 0.2)
		}

		var registered = false
		if Move.owed {
			guard Move.run(Move.live, claude: Tools.claude, register: { registered = true; return plugin() }, say: Base.say) else { return Base.fail("install: the move into \(Base.data) failed, nothing of \(Base.home)/.slycbar was changed") }
		}
		let moved = Base.run(Base.bin, ["store", "migrate"], quiet: false)
		guard moved.code == 0 else { return Base.fail("install: \(Base.bin) did not migrate \(Index.database)") }
		Base.say(moved.out.trimmingCharacters(in: .whitespacesAndNewlines))
		if Store.cluster(Index.database) == nil {
			let cut = Base.run(Base.bin, ["store", "cutover"], quiet: false)
			guard cut.code == 0 else { return Base.fail("install: \(Base.bin) did not move \(Index.database) to PostgreSQL, the store stays as it was") }
			Base.say(cut.out.trimmingCharacters(in: .whitespacesAndNewlines))
		}
		if !registered, let failed = plugin() {
			Base.say("install: the plugin is not installed, \(failed); slyed plugin install --claude installs it")
		}
		Base.run("/bin/launchctl", ["bootstrap", domain, Base.edPlist])
		Base.say("installed \(app), \(Base.bin) and \(Base.edPlist); screen recording is allowed once more for Slyed when warp asks")
		return 0
	}

	/// `slyed uninstall`: stops Slyed and removes its launch agent and the cli link a packed install made; the store and ~/.slyed stay.
	static func uninstall() -> Int32 {
		Base.run("/bin/launchctl", ["bootout", "gui/\(getuid())/" + Base.edAgent])
		try? FileManager.default.removeItem(atPath: Base.edPlist)
		if (try? FileManager.default.destinationOfSymbolicLink(atPath: Base.bin))?.hasSuffix("/Contents/Helpers/slyed") == true {
			try? FileManager.default.removeItem(atPath: Base.bin)
		}
		Base.say("removed \(Base.edPlist)")
		return 0
	}
}
